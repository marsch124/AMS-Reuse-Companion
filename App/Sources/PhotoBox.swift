import SwiftUI
import Vision
import ImageIO
import UniformTypeIdentifiers
import ReuseCore

/// The pictures of his sales. Each is a file of its own, named by its record's id: first on this device, then in the app's
/// iCloud folder beside the shared file. Made smaller, and without the place and camera data a phone writes into it.
@MainActor
final class PhotoBox: ObservableObject {
    enum Problem: Equatable { case unreadable, notKept }
    @Published var problem: Problem?
    /// Photos being made smaller and read right now, by sale.
    @Published private(set) var working: [String: Int] = [:]

    private let files = PhotoFiles()
    private let cache = NSCache<NSString, CGImage>()
    private var sent: Set<String> { get { Set(UserDefaults.standard.stringArray(forKey: "photosSent") ?? []) } set { UserDefaults.standard.set(Array(newValue), forKey: "photosSent") } }

    /// True when the photo is safely on this device and its record is saved.
    func add(_ raw: Data, to saleID: String, as shot: Shot, store: Store) async -> Bool {
        guard !store.refusesChanges() else { return false }
        working[saleID, default: 0] += 1
        defer { working[saleID, default: 1] -= 1 }
        let files = self.files
        guard let small = await Task.detached(priority: .userInitiated, operation: { PhotoFiles.smaller(raw) }).value else { problem = .unreadable; return false }
        let photo = Photo(saleID: saleID, shot: shot)
        guard let name = photo.file, await files.keep(small, name) else { problem = .notKept; return false }
        guard store.data.sale(saleID) != nil, store.savePhoto(photo) else { return false }
        send(store)
        await read(photo, small, store)
        return true
    }
    /// What can be read on it. Until that is known the photo stays out of the ad.
    private func read(_ photo: Photo, _ data: Data, _ store: Store) async {
        guard let lines = await Task.detached(priority: .userInitiated, operation: { PhotoFiles.lines(data) }).value, var p = store.data.photos.first(where: { $0.id == photo.id && !$0.isRemoved }) else { return }
        p.reads = Readable.found(lines).map(\.rawValue)
        _ = store.savePhoto(p)
    }
    /// "Look again": the reading failed, or the app was closed meanwhile.
    func readAgain(_ photo: Photo, store: Store) async { if let n = photo.file, let d = await files.load(n, cloud: store.photoFolder) { await read(photo, d, store) } }

    func image(_ photo: Photo, size: Int, store: Store) async -> CGImage? {
        guard let name = photo.file else { return nil }
        let key = "\(name)-\(size)" as NSString
        if let have = cache.object(forKey: key) { return have }
        let demo = store.isTestRun
        guard let data = await files.load(name, cloud: store.photoFolder) else { return demo ? Self.drawn(photo) : nil }
        let image = await Task.detached(priority: .userInitiated, operation: { PhotoFiles.thumbnail(data, size) }).value
        if let image { cache.setObject(image, forKey: key) }
        return image
    }
    /// The files themselves, for sharing. Only what is on this device by now.
    func urls(_ photos: [Photo], store: Store) async -> [URL] {
        var out: [URL] = []
        for p in photos { if let n = p.file, await files.load(n, cloud: store.photoFolder) != nil { out.append(PhotoFiles.local.appendingPathComponent(n)) } }
        return out
    }
    /// Brings to iCloud what is only here (taken without internet, or iCloud was off), and clears away what was removed long ago.
    func send(_ store: Store) {
        guard !store.isTestRun, store.fileState == .ready, let cloud = store.photoFolder else { return }
        let have = sent, waiting = store.data.photos.filter { !$0.isRemoved && !have.contains($0.id) }.compactMap { p in p.file.map { (p.id, $0) } }
        // As long as the oldest safety copy could still bring the record back, its picture stays.
        let old = Date().addingTimeInterval(-90 * 86400), gone = store.data.photos.filter { ($0.meta.deletedAt ?? .distantFuture) < old }.compactMap(\.file)
        guard !waiting.isEmpty || !gone.isEmpty else { return }
        let files = self.files, hold = BackgroundHold("Send photos to iCloud")
        Task {
            for (id, name) in waiting where await files.send(name, to: cloud) { sent.insert(id) }
            for name in gone { await files.remove(name, cloud: cloud) }
            hold.end()
        }
    }
    /// Pictures for tests: an invented thing drawn in colour.
    private static func drawn(_ p: Photo) -> CGImage? {
        let look: (String, String) = switch p.kind { case .whole: ("bicycle", Paint.blue); case .gears: ("gearshape.2.fill", Paint.steel); case .serial: ("number", Paint.brown); case .fault: ("scribble", Paint.rose); default: ("photo.fill", Paint.sky) }
        let r = ImageRenderer(content: Image(systemName: look.0).font(.system(size: 120)).foregroundStyle(.white).frame(width: 300, height: 300).background(Color(hex: look.1).gradient))
        return r.cgImage
    }
}

/// The picture files, off the screen's thread, one after the other.
actor PhotoFiles {
    static let local: URL = {
        let u = Store.isDemo || Store.isUITesting ? FileManager.default.temporaryDirectory.appendingPathComponent("AMSReuseCompanion-Test-Photos") : StoreFiles.localRoot().appendingPathComponent("Photos")
        try? FileManager.default.createDirectory(at: u, withIntermediateDirectories: true)
        return u
    }()
    /// At most 2000 points on the long side, about half a megabyte. Drawn anew, so nothing of the old file's data comes along.
    static func smaller(_ raw: Data) -> Data? {
        guard let image = thumbnail(raw, 2000) else { return nil }
        let out = NSMutableData()
        guard let to = CGImageDestinationCreateWithData(out, UTType.jpeg.identifier as CFString, 1, nil) else { return nil }
        CGImageDestinationAddImage(to, image, [kCGImageDestinationLossyCompressionQuality: 0.82] as CFDictionary)
        return CGImageDestinationFinalize(to) ? out as Data : nil
    }
    static func thumbnail(_ d: Data, _ size: Int) -> CGImage? {
        guard let s = CGImageSourceCreateWithData(d as CFData, [kCGImageSourceShouldCache: false] as CFDictionary) else { return nil }
        return CGImageSourceCreateThumbnailAtIndex(s, 0, [kCGImageSourceCreateThumbnailFromImageAlways: true, kCGImageSourceCreateThumbnailWithTransform: true, kCGImageSourceShouldCacheImmediately: true, kCGImageSourceThumbnailMaxPixelSize: size] as CFDictionary)
    }
    /// Apple's own reader on the device. nil = it could not look.
    static func lines(_ d: Data) -> [String]? {
        let r = VNRecognizeTextRequest()
        r.recognitionLevel = .accurate; r.usesLanguageCorrection = false
        let can = (try? r.supportedRecognitionLanguages()) ?? []
        r.recognitionLanguages = ["sv-SE", "en-US"].filter(can.contains)
        guard (try? VNImageRequestHandler(data: d).perform([r])) != nil, let found = r.results else { return nil }
        return found.compactMap { $0.topCandidates(1).first?.string }
    }

    func keep(_ d: Data, _ name: String) -> Bool {
        let u = Self.local.appendingPathComponent(name)
        // Read back before it counts.
        return (try? d.write(to: u, options: .atomic)) != nil && (try? Data(contentsOf: u)) == d
    }
    func load(_ name: String, cloud: URL?) -> Data? {
        let mine = Self.local.appendingPathComponent(name)
        if let d = try? Data(contentsOf: mine), !d.isEmpty { return d }
        guard let there = cloud?.appendingPathComponent(name) else { return nil }
        let fm = FileManager.default
        try? fm.startDownloadingUbiquitousItem(at: there)
        guard fm.fileExists(atPath: there.path) else { return nil }
        let v = try? there.resourceValues(forKeys: [.ubiquitousItemDownloadingStatusKey])
        // Still on its way: asked for, and looked at again in a moment.
        if let s = v?.ubiquitousItemDownloadingStatus, s != .current { return nil }
        var out: Data?
        coordinate { c, err in c.coordinate(readingItemAt: there, options: .withoutChanges, error: err) { out = try? Data(contentsOf: $0) } }
        guard let out, !out.isEmpty else { return nil }
        try? out.write(to: mine, options: .atomic)
        return out
    }
    func send(_ name: String, to cloud: URL) -> Bool {
        let mine = Self.local.appendingPathComponent(name), there = cloud.appendingPathComponent(name), fm = FileManager.default
        guard mine.standardizedFileURL.path != there.standardizedFileURL.path else { return false }
        // Another device made it, or it is there already: nothing is written over.
        if fm.fileExists(atPath: there.path) || fm.fileExists(atPath: cloud.appendingPathComponent("." + name + ".icloud").path) { return true }
        guard let d = try? Data(contentsOf: mine) else { return false }
        try? fm.createDirectory(at: cloud, withIntermediateDirectories: true)
        var ok = false
        coordinate { c, err in c.coordinate(writingItemAt: there, options: [], error: err) { ok = (try? d.write(to: $0, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])) != nil } }
        return ok
    }
    func remove(_ name: String, cloud: URL) {
        let fm = FileManager.default, there = cloud.appendingPathComponent(name)
        try? fm.removeItem(at: Self.local.appendingPathComponent(name))
        if fm.fileExists(atPath: there.path) { coordinate { c, err in c.coordinate(writingItemAt: there, options: .forDeleting, error: err) { try? fm.removeItem(at: $0) } } }
    }
    /// Given up after 20 seconds: iCloud not answering never holds up the pictures after it.
    private func coordinate(_ body: (NSFileCoordinator, NSErrorPointer) -> Void) {
        let c = NSFileCoordinator(), stop = DispatchWorkItem { c.cancel() }
        DispatchQueue.global(qos: .utility).asyncAfter(deadline: .now() + 20, execute: stop)
        var e: NSError?; body(c, &e); stop.cancel()
    }
}
