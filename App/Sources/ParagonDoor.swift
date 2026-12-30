import SwiftUI
import CryptoKit
import ReuseCore
#if canImport(UIKit)
import UIKit
#else
import AppKit
#endif

/// PARAGON on this device: its live projects, and its waiting list for tasks. Only ever adds a line.
@MainActor
final class ParagonDoor: ObservableObject {
    enum State: Equatable { case ready, inboxOnly, missing }
    @Published private(set) var state = State.missing
    @Published private(set) var projects: [ParagonProjects.Project] = []
    /// Ads a task was made for since the app started (they show a tick).
    @Published private(set) var sent: Set<String> = []
    private let isTest = Store.isDemo || Store.isUITesting

    nonisolated private static var folder: URL? {
        #if os(macOS)
        let group = "D24ENP83QQ.group.com.schabbauer.amspara"
        #else
        let group = "group.com.schabbauer.amspara"
        #endif
        return FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: group)
    }
    private func opens(_ scheme: String) -> Bool {
        guard let u = URL(string: scheme + "://") else { return false }
        #if os(macOS)
        return NSWorkspace.shared.urlForApplication(toOpen: u) != nil
        #else
        return UIApplication.shared.canOpenURL(u)
        #endif
    }

    func look() {
        if isTest {
            state = LaunchArg.has("-noParagon") ? .missing : .ready
            projects = state == .ready ? [.init(id: "p-0a1b2c3d4e5f", title: "New travel computer"), .init(id: "p-1a1b2c3d4e5f", title: "Summer on the balcony"), .init(id: "p-2a1b2c3d4e5f", title: "Empty the garage")] : []
            return
        }
        guard opens("amspara") else { state = .missing; projects = []; return }
        let knowsProjects = opens("amspara-pick")
        Task {
            let read = await Task.detached { () -> [ParagonProjects.Project]? in
                guard let f = ParagonDoor.folder else { return nil }
                return ParagonProjects.read(try? Data(contentsOf: f.appendingPathComponent(ParagonProjects.fileName)))
            }.value
            state = read == nil ? .missing : knowsProjects ? .ready : .inboxOnly
            projects = knowsProjects ? read ?? [] : []
        }
    }

    /// The project's name as PARAGON has it now; the name it was chosen with when this device does not list it.
    func title(of t: Thing) -> String? { t.projectID.map { id in projects.first { $0.id == id }?.title ?? t.projectTitle } }

    /// Adds the task to PARAGON's waiting list. False when it could not be written.
    func send(_ text: String, link: String, projectID: String?, for hitID: String) -> Bool {
        let mark = SHA256.hash(data: Data((hitID + "|" + text + "|" + (projectID ?? "")).utf8)).prefix(8).map { String(format: "%02x", $0) }.joined()
        guard let bytes = try? ParagonLine(text: text, link: link, projectID: state == .ready ? projectID : nil, key: "reuse-" + mark).bytes() else { return false }
        if !isTest {
            guard state != .missing, let f = ParagonDoor.folder, ParagonDoor.append(bytes, to: f.appendingPathComponent(ParagonLine.fileName)) else { return false }
        }
        sent.insert(hitID)
        return true
    }

    /// Added at the end in one write, the way PARAGON's own Share button does it: lines of other apps are never touched.
    nonisolated private static func append(_ line: Data, to url: URL) -> Bool {
        var bytes = Data()
        if let h = try? FileHandle(forReadingFrom: url) {
            defer { try? h.close() }
            if let end = try? h.seekToEnd(), end > 0, (try? h.seek(toOffset: end - 1)) != nil, let last = try? h.read(upToCount: 1), last.first != 0x0A { bytes.append(0x0A) }
        }
        bytes.append(line)
        let fd = open(url.path, O_WRONLY | O_APPEND | O_CREAT, 0o644)
        guard fd >= 0 else { return false }
        let h = FileHandle(fileDescriptor: fd, closeOnDealloc: true)
        defer { try? h.close() }
        return (try? h.write(contentsOf: bytes)) != nil
    }
}
