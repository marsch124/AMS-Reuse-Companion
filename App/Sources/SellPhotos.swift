import SwiftUI
import PhotosUI
import UniformTypeIdentifiers
import ReuseCore

/// One picture; until it has come from iCloud, a cloud.
struct PhotoView: View {
    var photo: Photo
    var pixels: Int
    var fits = false
    @EnvironmentObject private var store: Store
    @EnvironmentObject private var photos: PhotoBox
    @State private var image: CGImage?
    @State private var gaveUp = false
    var body: some View {
        // One fixed container: in a form, a Group would start the loading anew each time the picture took the placeholder's place.
        ZStack {
            if let image { if fits { Image(decorative: image, scale: 1).resizable().scaledToFit() } else { Color.clear.overlay { Image(decorative: image, scale: 1).resizable().scaledToFill() }.clipped() } }
            else { ZStack { Rectangle().fill(.quaternary); if gaveUp { Image(systemName: "icloud.slash").foregroundStyle(.secondary) } else { ProgressView().controlSize(.small) } } }
        }
        .task(id: photo.id) {
            image = nil; gaveUp = false
            // It may still be on its way from another device: looked for again, ever more slowly.
            for wait in [0.0, 2, 4, 8, 15, 30, 60, 120] {
                if wait > 0 { guard (try? await Task.sleep(for: .seconds(wait))) != nil else { return } }
                if let i = await photos.image(photo, size: pixels, store: store) { image = i; return }
                if wait >= 8 { gaveUp = true }
            }
        }
    }
}

/// The photos a buyer wants to see, as tiles: the empty ones say what to take.
struct PhotosPart: View {
    var sale: Sale
    @EnvironmentObject private var store: Store
    @EnvironmentObject private var photos: PhotoBox
    @EnvironmentObject private var desk: Desk
    @Environment(\.colorScheme) private var scheme
    var body: some View {
        let mine = store.data.photos(of: sale.id).filter { !$0.kind.isProof }, wanted = sale.kinds.shots.filter { !$0.isProof }, have = wanted.filter { w in mine.contains { $0.kind == w } }.count
        // A photo of another kind stays when he changes the kind of thing.
        let others = Shot.allCases.filter { s in !s.isProof && !wanted.contains(s) && s != .extra && mine.contains { $0.kind == s } }
        Section {
            Group {
                PhotoGrid(sale: sale, shots: wanted + others + [.extra], many: true).tightRow()
                ForEach(mine.filter { !$0.warnings.isEmpty || $0.reads == nil }) { p in
                    Button { desk.sheet = .photo(p.id) } label: {
                        Label { Text(p.reads == nil ? "\(p.kind.title): not looked at yet" : "\(p.kind.title): \(p.warnings.map(\.title).formatted(.list(type: .and))) can be read. " + (p.goesInAd ? "You put it into the ad." : "It stays out of the ad.")).fixedSize(horizontal: false, vertical: true) } icon: { Image(systemName: "eye.trianglebadge.exclamationmark.fill").foregroundStyle(Theme.ink(Theme.new, scheme)).accessibilityHidden(true) }.font(.subheadline).contentShape(Rectangle())
                    }.buttonStyle(.plain).tightRow().accessibilityIdentifier("photo-warning-\(p.id)")
                }
            }.listRowBackground(Theme.card)
        } header: { HStack { PartHeading(text: "Photos", symbol: "photo.fill", colour: Theme.services); Spacer(); Text("\(have) of \(wanted.count)").font(.subheadline).foregroundStyle(.secondary).textCase(nil).accessibilityIdentifier("photo-count") } }
        .alert(photos.problem == .notKept ? "The photo could not be kept" : "This file is not a photo", isPresented: Binding(get: { photos.problem != nil && desk.sheet == nil }, set: { if !$0 { photos.problem = nil } })) { Button("OK", role: .cancel) {} } message: { Text(photos.problem == .notKept ? "This \(Device.word) may be full. Nothing was added." : "Choose another one.") }
    }
}

struct PhotoGrid: View {
    var sale: Sale
    var shots: [Shot]
    /// Several photos of one kind are fine.
    var many: Bool
    @EnvironmentObject private var store: Store
    @EnvironmentObject private var photos: PhotoBox
    @EnvironmentObject private var desk: Desk
    @Environment(\.colorScheme) private var scheme
    @State private var adding = Shot.extra
    @State private var library = false
    @State private var camera = false
    @State private var files = false
    @State private var picked: [PhotosPickerItem] = []
    var body: some View {
        let mine = store.data.photos(of: sale.id), busy = (photos.working[sale.id] ?? 0) > 0
        LazyVGrid(columns: [GridItem(.adaptive(minimum: 76, maximum: 110), spacing: 8, alignment: .top)], alignment: .leading, spacing: 8) {
            ForEach(shots) { shot in
                let have = mine.filter { $0.kind == shot }
                ForEach(have) { p in
                    Button { desk.sheet = .photo(p.id) } label: { tile(shot) { PhotoView(photo: p, pixels: 320) } }.buttonStyle(.plain).accessibilityElement(children: .ignore).accessibilityLabel("Photo: \(shot.title)").accessibilityIdentifier("photo-\(p.id)")
                }
                if have.isEmpty || shot == .extra {
                    Menu {
                        #if os(iOS)
                        if UIImagePickerController.isSourceTypeAvailable(.camera) { Button { adding = shot; camera = true } label: { Label("Take a photo", systemImage: "camera") } }
                        #endif
                        Button { adding = shot; library = true } label: { Label("Choose from Photos", systemImage: "photo.on.rectangle") }
                        Button { adding = shot; files = true } label: { Label("Choose a file", systemImage: "folder") }
                    } label: {
                        tile(shot) { ZStack { Theme.wash(Theme.services, scheme); if busy, adding == shot { ProgressView().controlSize(.small) } else { Image(systemName: "plus").font(.title3.weight(.semibold)).foregroundStyle(Theme.ink(Theme.services, scheme)) } } }
                    }.menuStyle(.button).buttonStyle(.plain).menuIndicator(.hidden).accessibilityLabel("Add a photo: \(shot.title)").accessibilityIdentifier("shot-\(shot.rawValue)")
                }
            }
        }
        .photosPicker(isPresented: $library, selection: $picked, maxSelectionCount: adding == .extra ? 10 : 1, matching: .images)
        .onChange(of: picked) { _, items in
            guard !items.isEmpty else { return }
            picked = []
            let shot = adding
            Task { for i in items { if let d = try? await i.loadTransferable(type: Data.self) { await add(d, shot) } else { photos.problem = .unreadable } } }
        }
        .fileImporter(isPresented: $files, allowedContentTypes: [.image], allowsMultipleSelection: adding == .extra) { r in
            let shot = adding
            guard case .success(let urls) = r else { return }
            Task {
                for u in urls {
                    let open = u.startAccessingSecurityScopedResource()
                    let d = await Task.detached { try? Data(contentsOf: u) }.value
                    if open { u.stopAccessingSecurityScopedResource() }
                    if let d { await add(d, shot) } else { photos.problem = .unreadable }
                }
            }
        }
        #if os(iOS)
        .fullScreenCover(isPresented: $camera) { let shot = adding; CameraView { d in Task { await add(d, shot) } }.ignoresSafeArea() }
        #endif
    }
    private func add(_ d: Data, _ shot: Shot) async {
        // The first photo makes the sale, also before it has a name.
        guard desk.keepSale(sale.id, store) else { return }
        _ = await photos.add(d, to: sale.id, as: shot, store: store)
    }
    private func tile(_ shot: Shot, @ViewBuilder _ content: () -> some View) -> some View {
        VStack(spacing: 2) {
            content().aspectRatio(1, contentMode: .fit).clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
            Text(shot.title).font(.footnote).foregroundStyle(.primary).multilineTextAlignment(.center).lineLimit(2).fixedSize(horizontal: false, vertical: true)
        }.contentShape(Rectangle())
    }
}

/// One photo large: whether it goes into the ad, and what can be read on it.
struct PhotoSheet: View {
    var photoID: String
    @EnvironmentObject private var store: Store
    @EnvironmentObject private var photos: PhotoBox
    @Environment(\.dismiss) private var dismiss
    @State private var ask = false
    @State private var looking = false
    var body: some View {
        NavigationStack {
            Form {
                if let p = store.data.photos.first(where: { $0.id == photoID && !$0.isRemoved }) {
                    Section { PhotoView(photo: p, pixels: 1600, fits: true).frame(maxWidth: .infinity, minHeight: 200, maxHeight: 420).listRowInsets(EdgeInsets()) }
                    Section {
                        Picker("What it shows", selection: Binding(get: { p.kind }, set: { k in change(p) { $0.shot = k.rawValue; $0.inAd = nil } })) { ForEach(Shot.allCases) { Text($0.title).tag($0) } }.tightRow().accessibilityIdentifier("photo-shot")
                        Toggle("Goes into the ad", isOn: Binding(get: { p.goesInAd }, set: { on in change(p) { $0.inAd = on } })).tint(Theme.sell).tightRow().accessibilityIdentifier("photo-inad")
                        if p.reads == nil { Button { looking = true; Task { await photos.readAgain(p, store: store); looking = false } } label: { Label(looking ? "Looking…" : "Look for private words", systemImage: "text.viewfinder") }.buttonStyle(SoftButton(colour: Theme.services)).disabled(looking).tightRow().accessibilityIdentifier("photo-look") }
                    } footer: {
                        if !p.warnings.isEmpty { Text("On it can be read: \(p.warnings.map(\.title).formatted(.list(type: .and))). A cropped copy is safer for the ad.").accessibilityIdentifier("photo-reads") }
                        else if p.kind.isProof { Text("Proof stays with you unless you switch it on here.") }
                        else if p.reads != nil { Text("The app found no address, number or name plate on it. Look yourself too.") }
                    }
                    Section { RemoveButton(text: "Remove this photo") { ask = true }.accessibilityIdentifier("photo-remove") }
                } else { Text("This photo was removed.").foregroundStyle(.secondary) }
            }
            .formStyle(.grouped).tightPage().navigationTitle("Photo").inlineTitle()
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button { dismiss() } label: { Text("Done").foregroundStyle(.white) }.mainButton().keyboardShortcut(.cancelAction).accessibilityIdentifier("photo-done") } }
        }
        .confirmationDialog("Remove this photo?", isPresented: $ask, titleVisibility: .visible) {
            Button("Remove", role: .destructive) { if store.removePhoto(photoID) { dismiss() } }
            Button("Cancel", role: .cancel) {}
        }
        .macSheet(width: 520, height: 620).screenID("photo-sheet")
    }
    private func change(_ p: Photo, _ body: (inout Photo) -> Void) { var x = p; body(&x); _ = store.savePhoto(x) }
}

#if os(iOS)
/// Apple's own camera page.
private struct CameraView: UIViewControllerRepresentable {
    var taken: (Data) -> Void
    @Environment(\.dismiss) private var dismiss
    func makeUIViewController(context: Context) -> UIImagePickerController { let c = UIImagePickerController(); c.sourceType = .camera; c.delegate = context.coordinator; return c }
    func updateUIViewController(_ c: UIImagePickerController, context: Context) {}
    func makeCoordinator() -> Coordinator { Coordinator(self) }
    final class Coordinator: NSObject, UIImagePickerControllerDelegate, UINavigationControllerDelegate {
        let view: CameraView
        init(_ v: CameraView) { view = v }
        func imagePickerController(_ p: UIImagePickerController, didFinishPickingMediaWithInfo info: [UIImagePickerController.InfoKey: Any]) {
            if let d = (info[.originalImage] as? UIImage)?.jpegData(compressionQuality: 0.95) { view.taken(d) }
            view.dismiss()
        }
        func imagePickerControllerDidCancel(_ p: UIImagePickerController) { view.dismiss() }
    }
}
#endif
