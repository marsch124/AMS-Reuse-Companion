import SwiftUI
import ReuseCore

struct SettingsScreen: View {
    var isSheet = false
    @EnvironmentObject private var store: Store
    @EnvironmentObject private var market: Market
    @EnvironmentObject private var paragon: ParagonDoor
    @Environment(\.dismiss) private var dismiss
    @State private var showKey = false
    @State private var showWrong = false
    enum Page: Hashable { case copies, removed, guide, news }
    @State private var path: [Page] = {
        switch LaunchArg.value("-page") { case "copies": [.copies]; case "removed": [.removed]; case "guide": [.guide]; case "news": [.news]; default: [] }
    }()

    var body: some View {
        NavigationStack(path: $path) {
            Form {
                Section {
                    Button { showKey = true } label: { row("key.fill", Theme.site("tradera"), "Tradera", !market.hasKey ? "Not connected" : market.keyWorks ? "Connected" : "Key saved, not checked yet", opens: true) }
                        .buttonStyle(.plain).accessibilityIdentifier("settings-tradera")
                    row("folder.fill", Theme.paragon, "PARAGON", paragon.state == .ready ? "Projects and tasks" : paragon.state == .inboxOnly ? "Tasks go to the Inbox" : "Not on this \(Device.word)")
                } header: { PartHeading(text: "Connections", symbol: "point.3.connected.trianglepath.dotted", colour: Theme.item) }
                Section {
                    row("icloud.fill", Color(hex: Paint.sky), store.cloudLine, store.lastSynced.map { "Last read \($0.formatted(date: .omitted, time: .shortened))" })
                    if store.isCloudOff { CloudSettingsButton().tightRow() }
                    if store.inCloud {
                        Button { store.syncNow() } label: { row("arrow.triangle.2.circlepath", Theme.item, store.syncing ? "Syncing…" : "Sync now", nil) }.buttonStyle(.plain).disabled(store.syncing).accessibilityIdentifier("settings-sync")
                    }
                    NavigationLink(value: Page.copies) { row("lifepreserver.fill", Color(hex: Paint.navy), "Safety copies", "One a day") }.accessibilityIdentifier("settings-copies")
                    NavigationLink(value: Page.removed) { row("trash.fill", Theme.new, "Removed", "Put one thing back") }.accessibilityIdentifier("settings-removed")
                } header: { PartHeading(text: "iCloud", symbol: "icloud.fill", colour: Color(hex: Paint.sky)) }
                Section {
                    NavigationLink(value: Page.guide) { row("book.fill", Color(hex: Paint.rose), "How it works", "With Signs in this app") }.accessibilityIdentifier("settings-guide")
                    NavigationLink(value: Page.news) { row("gift.fill", Color(hex: Paint.pink), "What's new", nil) }.accessibilityIdentifier("settings-whatsnew")
                    Button { showWrong = true } label: { row("phone.arrow.up.right.fill", Color(hex: Paint.steel), "If it went wrong", "Bank, site, police", opens: true) }.buttonStyle(.plain).accessibilityIdentifier("settings-wrong")
                } header: { PartHeading(text: "About", symbol: "info.circle.fill", colour: Color(hex: Paint.rose)) } footer: { Text("Version \(AppVersion.text)").accessibilityIdentifier("settings-version") }
            }
            .formStyle(.grouped).navigationTitle("Settings").inlineTitle()
            .navigationDestination(for: Page.self) { p in
                switch p { case .copies: SafetyCopiesScreen(); case .removed: RemovedScreen(); case .guide: GuideView(); case .news: WhatsNewView() }
            }
            .toolbar { if isSheet { ToolbarItem(placement: .confirmationAction) { Button { dismiss() } label: { Text("Done").foregroundStyle(.white) }.mainButton().accessibilityIdentifier("settings-done") } } }
        }
        .sheet(isPresented: $showKey) { KeySheet().modifier(TestLook()) }
        .sheet(isPresented: $showWrong) { WrongSheet(hit: nil).modifier(TestLook()) }
        .onAppear { paragon.look() }
        .screenID("settings-screen")
    }
    private func row(_ symbol: String, _ colour: Color, _ title: String, _ sub: String?, opens: Bool = false) -> some View {
        HStack(spacing: 10) {
            IconBadge(symbol: symbol, colour: colour, size: 34)
            VStack(alignment: .leading, spacing: 0) {
                Text(title).fixedSize(horizontal: false, vertical: true)
                if let sub { Text(sub).font(.subheadline).foregroundStyle(.secondary) }
            }
            Spacer(minLength: 0)
            if opens { Image(systemName: "chevron.right").font(.footnote.weight(.semibold)).foregroundStyle(.tertiary) }
        }
        .contentShape(Rectangle()).accessibilityElement(children: .combine)
    }
}

/// The safety copies: make one now, or put everything back as it was in one (after keeping a copy of now).
struct SafetyCopiesScreen: View {
    @EnvironmentObject private var store: Store
    @State private var restoreURL: URL?
    @State private var note = ""
    @State private var holds: [URL: String] = [:]
    @State private var again = 0

    var body: some View {
        Form {
            Section {
                Button { note = store.writeCopy(named: "Copy") ? "A copy was made and checked." : "The copy could not be made." } label: { Label("Make a copy now", systemImage: "plus") }.accessibilityIdentifier("copies-make")
                if !note.isEmpty { Text(note).font(.subheadline).foregroundStyle(.secondary).accessibilityIdentifier("copies-note") }
            }
            Section {
                ForEach(store.safetyCopies, id: \.self) { url in
                    Button { restoreURL = url } label: {
                        HStack(spacing: 10) {
                            IconBadge(symbol: "lifepreserver.fill", colour: Color(hex: Paint.navy), size: 34)
                            VStack(alignment: .leading, spacing: 0) {
                                Text(url.deletingPathExtension().lastPathComponent)
                                Text(holds[url] ?? "Reading…").font(.subheadline).foregroundStyle(.secondary)
                            }
                            Spacer(minLength: 0)
                        }
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }
            } header: { Text("Put back").textCase(nil) } footer: {
                Text(store.safetyCopies.isEmpty ? "None yet. The first is made with your first save of the day." : "Choose a copy to put everything back as it was then. A copy of how it is now is kept first.")
            }
        }
        .formStyle(.grouped).navigationTitle("Safety copies").inlineTitle().screenID("copies-screen")
        .onAppear { store.refreshCopies() }
        .task(id: "\(store.safetyCopies.count) \(store.safetyCopies.first?.lastPathComponent ?? "") \(again)") {
            for u in store.safetyCopies {
                let line = await Task.detached(priority: .userInitiated) { () -> String in
                    guard Copies.isOnDevice(u) else { try? FileManager.default.startDownloadingUbiquitousItem(at: u); return "Still coming from iCloud" }
                    guard let raw = try? Data(contentsOf: u), let d = try? JSONDecoder.app.decode(ReuseData.self, from: raw) else { return "Cannot be read" }
                    return "\(count(d.liveThings.count, "item")), \(count(d.finds.filter { !$0.isRemoved }.count, "ad"))" + (d.liveSales.isEmpty ? "" : ", \(count(d.liveSales.count, "sale"))")
                }.value
                if Task.isCancelled { return }
                holds[u] = line
            }
        }
        .confirmationDialog("Put everything back as it was in this copy?", isPresented: Binding(get: { restoreURL != nil }, set: { if !$0 { restoreURL = nil } }), titleVisibility: .visible, presenting: restoreURL) { u in
            Button("Put back") {
                if !Copies.isOnDevice(u) {
                    try? FileManager.default.startDownloadingUbiquitousItem(at: u)
                    note = "This copy is still coming from iCloud. Try again in a moment."
                    Task { try? await Task.sleep(nanoseconds: 3_000_000_000); again += 1 }
                    return
                }
                note = store.restore(from: u) ? "Put back. A copy of before was kept." : "It could not be put back."
            }
            Button("Cancel", role: .cancel) {}
        } message: { _ in Text("A copy of how it is now is kept first, so this can be undone.") }
    }
}
