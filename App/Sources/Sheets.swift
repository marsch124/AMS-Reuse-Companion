import SwiftUI
import UniformTypeIdentifiers
import ReuseCore

/// A page with Cancel and Save, the same everywhere: Escape cancels, Save stands at the right.
struct SavePage<Content: View>: View {
    var title: String
    var save = "Save"
    var id: String
    var canSave = true
    /// True closes the page.
    var action: () -> Bool
    @ViewBuilder var content: Content
    @Environment(\.dismiss) private var dismiss
    var body: some View {
        NavigationStack {
            Form { content }.formStyle(.grouped).navigationTitle(title).inlineTitle()
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) { Button("Cancel", role: .cancel) { dismiss() }.accessibilityIdentifier("\(id)-cancel") }
                    ToolbarItem(placement: .confirmationAction) { Button(save) { if action() { dismiss() } }.disabled(!canSave).accessibilityIdentifier("\(id)-save") }
                }
        }
        .macSheet().notSavedAlert().screenID("\(id)-sheet")
    }
}

/// An ad from a site the app cannot search: paste its link, say what the ad says about the seller.
struct FindSheet: View {
    var findID: String?
    @EnvironmentObject private var store: Store
    @EnvironmentObject private var desk: Desk
    @Environment(\.dismiss) private var dismiss
    @State private var find = Find(thingID: "")
    @State private var loaded = false
    @State private var askRemove = false
    @State private var pasteNote: String?

    var body: some View {
        SavePage(title: findID == nil ? "Add a find" : "Edit the find", id: "find", canSave: !find.title.trimmed.isEmpty || !find.link.trimmed.isEmpty, action: save) {
            Section {
                Spread { Text("Copy the ad's link, then paste it here.").font(.subheadline).foregroundStyle(.secondary) }
                    second: { PasteButton(supportedContentTypes: [.url, .plainText], payloadAction: paste).buttonBorderShape(.capsule) }.tightRow()
                if let pasteNote { Text(pasteNote).font(.footnote).foregroundStyle(.secondary) }
                Field(name: "Link", symbol: "link", colour: Theme.services) {
                    TextField("Link", text: $find.link, prompt: Text("https://")).addressPad().accessibilityIdentifier("find-link")
                }
                Field(name: "Title", symbol: "text.quote", colour: Theme.item) {
                    TextField("Title", text: $find.title, prompt: Text("What the ad is called")).accessibilityIdentifier("find-title")
                }
                Field(name: "Price", symbol: "banknote.fill", colour: Theme.results) {
                    HStack { NumberField(name: "Price", prompt: "Not known", value: $find.price).accessibilityIdentifier("find-price"); Text("kr").foregroundStyle(.secondary) }
                }
                Field(name: "Site", symbol: Paint.symbol(site: find.site), colour: Theme.site(find.site)) {
                    Picker("Site", selection: $find.site) {
                        ForEach(store.data.allSites) { Text($0.name).tag($0.id) }
                        if store.data.site(find.site) == nil { Text("Another site").tag(find.site) }
                    }
                    .tint(.primary)
                    #if os(iOS)
                    .padding(.leading, -12).padding(.vertical, -7)
                    #else
                    .padding(.leading, -12)
                    #endif
                    .accessibilityIdentifier("find-site")
                }
            }
            Section {
                Picker(selection: $find.seller) { ForEach(SellerKind.allCases) { Text($0.title).tag($0.rawValue) } } label: { said("person.fill", Paint.brown, "Seller") }.tightRow().accessibilityIdentifier("find-seller")
                Toggle(isOn: $find.wantsPaymentFirst) { said("creditcard.fill", Paint.orange, "Wants payment first") }.tint(Color(hex: Paint.slate)).tightRow().accessibilityIdentifier("find-payment")
                Toggle(isOn: $find.canMeet) { said("person.2.wave.2.fill", Paint.pink, "You can meet and test it") }.tint(Color(hex: Paint.slate)).tightRow().accessibilityIdentifier("find-meet")
            } header: { PartHeading(text: "What the ad says", symbol: "text.magnifyingglass", colour: Color(hex: Paint.slate)) } footer: { Text("This decides the risk.") }
            if findID != nil {
                Section { Button("Remove this find", systemImage: "trash", role: .destructive) { askRemove = true }.tint(Theme.warn).foregroundStyle(Theme.warn).accessibilityIdentifier("find-remove") }
            }
        }
        .onAppear {
            guard !loaded else { return }
            loaded = true
            find = findID.flatMap { store.data.find($0) } ?? Find(thingID: desk.thing(store).id)
        }
        .onChange(of: find.link) { old, new in
            // A whole ad pasted into the link field is taken apart.
            if new.contains(where: \.isWhitespace) { take(AdText.read(new)) }
            else if old != new, loaded, let s = store.data.site(ofLink: new) { find.site = s.id }
        }
        .confirmationDialog("Remove this find?", isPresented: $askRemove, titleVisibility: .visible) {
            Button("Remove", role: .destructive) { if store.removeFind(find.id) { dismiss() } }
            Button("Cancel", role: .cancel) {}
        }
    }
    private func said(_ symbol: String, _ hex: String, _ text: String) -> some View {
        HStack(spacing: 10) { IconBadge(symbol: symbol, colour: Color(hex: hex), size: 34); Text(text) }
    }
    private func save() -> Bool { store.saveFind(find) }
    private func take(_ r: AdText.Read) {
        if let l = r.link { find.link = l; find.site = store.data.site(ofLink: l)?.id ?? "other" }
        if find.price == nil { find.price = r.price }
        if find.title.trimmed.isEmpty { find.title = r.title ?? "" }
        pasteNote = r == .init() ? "No link or price was found in what you copied." : nil
    }
    private func paste(_ items: [NSItemProvider]) {
        for p in items {
            if p.canLoadObject(ofClass: URL.self) { _ = p.loadObject(ofClass: URL.self) { u, _ in Task { @MainActor in if let u { take(AdText.read(u.absoluteString)) } } } }
            else if p.canLoadObject(ofClass: String.self) { _ = p.loadObject(ofClass: String.self) { s, _ in Task { @MainActor in if let s { take(AdText.read(s)) } } } }
        }
    }
}

/// A site of his own, made from a search he did there.
struct SiteSheet: View {
    var siteID: String?
    @EnvironmentObject private var store: Store
    @EnvironmentObject private var desk: Desk
    @Environment(\.dismiss) private var dismiss
    @State private var askRemove = false
    @State private var name = ""
    @State private var word = "lamp"
    @State private var address = ""
    @State private var problem: String?

    var body: some View {
        SavePage(title: siteID == nil ? "Add a site" : "Edit the site", id: "site", canSave: !name.trimmed.isEmpty && (siteID != nil || !address.trimmed.isEmpty), action: save) {
            Section {
                Field(name: "Name", symbol: "globe", colour: Theme.services) { TextField("Name", text: $name, prompt: Text("What you call it")).accessibilityIdentifier("site-name") }
            }
            if siteID == nil {
                Section {
                    Field(name: "Search the site for this word", symbol: "magnifyingglass", colour: Theme.item) { TextField("Word", text: $word).addressPad().accessibilityIdentifier("site-word") }
                    Field(name: "Address of the page you get", symbol: "link", colour: Theme.results) { TextField("Address", text: $address, prompt: Text("Paste it here"), axis: .vertical).lineLimit(1...4).addressPad().accessibilityIdentifier("site-address") }
                } footer: {
                    if let problem { Text(problem).foregroundStyle(Theme.warn).accessibilityIdentifier("site-problem") }
                    else { Text("Search the site in your browser, then copy the address of its results. The app puts your own words in place of this one.") }
                }
            } else {
                Section { Button("Remove this site", systemImage: "trash", role: .destructive) { askRemove = true }.tint(Theme.warn).foregroundStyle(Theme.warn).accessibilityIdentifier("site-remove") }
            }
        }
        .confirmationDialog("Remove “\(name)”?", isPresented: $askRemove, titleVisibility: .visible) {
            Button("Remove", role: .destructive) { if let siteID, store.removeSite(siteID) { dismiss() } }
            Button("Cancel", role: .cancel) {}
        } message: { Text("Finds you added from it stay.") }
        .onAppear { if let siteID, name.isEmpty { name = store.data.site(siteID)?.name ?? "" } }
    }
    private func save() -> Bool {
        if let siteID, var s = store.data.site(siteID) { s.name = name.trimmed; return store.saveSite(s, tickedFor: nil) }
        guard let a = Site.address(from: address, searchedFor: word) else { problem = "The word “\(word.trimmed)” is not in this address. Search the site for it and copy the address again."; return false }
        return store.saveSite(Site(name: name.trimmed, address: a), tickedFor: desk.thing(store).id)
    }
}

/// A task for PARAGON about one ad.
struct TaskSheet: View {
    var hit: Hit
    @EnvironmentObject private var store: Store
    @EnvironmentObject private var desk: Desk
    @EnvironmentObject private var paragon: ParagonDoor
    @State private var text = ""
    @State private var projectID: String?
    @State private var projectTitle = ""
    @State private var problem = false
    @State private var loaded = false

    var body: some View {
        SavePage(title: "Task in PARAGON", save: "Send", id: "task", canSave: !text.trimmed.isEmpty, action: send) {
            Section {
                Field(name: "Task", symbol: "checklist", colour: Theme.paragon) { TextField("Task", text: $text, axis: .vertical).lineLimit(2...5).accessibilityIdentifier("task-text") }
                if paragon.state == .ready {
                    Field(name: "Project", symbol: "folder.fill", colour: Theme.paragon) { ProjectPicker(projectID: projectID, title: projectTitle) { projectID = $0; projectTitle = $1 }.accessibilityIdentifier("task-project") }
                }
            } footer: {
                if problem { Text("PARAGON's waiting list could not be written. Nothing was sent.").foregroundStyle(Theme.warn) }
                else { Text("The link to the ad comes with it. PARAGON files the task the next time you open it.") }
            }
        }
        .onAppear {
            guard !loaded else { return }
            loaded = true
            let t = desk.thing(store)
            text = ParagonLine.suggestion(for: hit, site: store.data.site(hit.siteID)?.name ?? "")
            projectID = t.projectID; projectTitle = t.projectTitle
        }
    }
    private func send() -> Bool {
        problem = !paragon.send(text, link: hit.link, projectID: projectID, for: hit.id)
        return !problem
    }
}

/// The sales behind the usual price. Each one leads to its item on Tradera.
struct SoldSheet: View {
    /// "16 Dec" from "2026-12-16".
    static func day(_ text: String) -> String {
        (try? Date(text, strategy: .iso8601.year().month().day()))?.formatted(Date.FormatStyle(timeZone: .gmt).day().month(.abbreviated)) ?? text
    }
    @EnvironmentObject private var store: Store
    @EnvironmentObject private var desk: Desk
    @EnvironmentObject private var market: Market
    @Environment(\.dismiss) private var dismiss
    var body: some View {
        let found = market.found[desk.thing(store).id]
        let note = "The middle of these sales on Tradera in the last \(found?.period ?? "4 months"). New and broken ones are left out."
        let sold = (found?.sold ?? []).filter(Usual.counts).sorted { ($0.day, $0.id) > ($1.day, $1.id) }
        NavigationStack {
            List {
                Section {
                    ForEach(sold) { s in
                        if let url = Web.url(s.link) {
                            Link(destination: url) {
                                HStack(spacing: 10) {
                                    VStack(alignment: .leading, spacing: 0) {
                                        Text(Money.text(s.price)).font(.body.weight(.semibold)).monospacedDigit()
                                        Text(s.title).font(.subheadline).lineLimit(2)
                                        Text(SoldSheet.day(s.day)).font(.footnote).foregroundStyle(.secondary)
                                    }
                                    Spacer(minLength: 0)
                                    Image(systemName: "arrow.up.right.square").font(.body).foregroundStyle(.secondary)
                                }
                                .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                        }
                    }
                } header: {
                    if let u = found?.usual { Text("Usually sold for \(Money.text(u.price))").font(.headline).foregroundStyle(.primary).textCase(nil) }
                } footer: {
                    #if os(iOS)
                    Text(note)
                    #endif
                }
                #if os(macOS)
                // A list's footer is cut to one line on the Mac.
                Text(note).font(.footnote).foregroundStyle(.secondary).listRowSeparator(.hidden)
                #endif
            }
            .navigationTitle("Sold for").inlineTitle()
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() }.keyboardShortcut(.cancelAction).accessibilityIdentifier("sold-done") } }
        }
        .macSheet().screenID("sold-sheet")
    }
}

/// Tradera's key. He gets it from Tradera and types it here himself; it is kept in the keychain.
struct KeySheet: View {
    @EnvironmentObject private var market: Market
    @Environment(\.dismiss) private var dismiss
    @State private var appID = ""
    @State private var appKey = ""
    @State private var checking = false
    @State private var changing = false
    @State private var check: Task<Void, Never>?
    @State private var problem: String?
    @State private var askRemove = false
    var body: some View {
        let key = TraderaAPI.Key(appID: appID, appKey: appKey)
        NavigationStack {
            Form {
                if market.hasKey, !changing {
                    Section {
                        HStack(spacing: 10) { IconBadge(symbol: "checkmark", colour: Theme.site("tradera"), size: 34); Text("Connected").font(.headline) }.tightRow()
                        Button { changing = true } label: { Label("Change the key", systemImage: "pencil") }.accessibilityIdentifier("key-change")
                        Button("Remove the key", systemImage: "trash", role: .destructive) { askRemove = true }.tint(Theme.warn).foregroundStyle(Theme.warn)
                    }
                } else {
                Section {
                    step(1, "Sign up as a developer at Tradera. It is free.")
                    step(2, "Register an application there. You get an App ID and an App Key.")
                    step(3, "Type both here.")
                    Link(destination: TraderaAPI.register) { Label("Open Tradera's sign-up page", systemImage: "arrow.up.right.square") }
                }
                Section {
                    Field(name: "App ID", symbol: "number", colour: Theme.services) { TextField("App ID", text: $appID).numberPad().accessibilityIdentifier("key-id") }
                    Field(name: "App Key", symbol: "key.fill", colour: Theme.site("tradera")) { SecureField("App Key", text: $appKey).accessibilityIdentifier("key-key") }
                } footer: {
                    if let problem { Text(problem).foregroundStyle(Theme.warn).accessibilityIdentifier("key-problem") }
                    else { Text("Kept in your keychain, never in the app's file.") }
                }
                }
            }
            .formStyle(.grouped).navigationTitle(market.hasKey && !changing ? "Tradera" : "Connect Tradera").inlineTitle()
            .toolbar {
                if !market.hasKey || changing { ToolbarItem(placement: .cancellationAction) { Button("Cancel", role: .cancel) { dismiss() }.accessibilityIdentifier("key-cancel") } }
                ToolbarItem(placement: .confirmationAction) {
                    if market.hasKey, !changing { Button("Done") { dismiss() }.keyboardShortcut(.cancelAction).accessibilityIdentifier("key-done") }
                    else if checking { ProgressView().controlSize(.small) }
                    else { Button("Save") { save(key) }.disabled(!key.isComplete).accessibilityIdentifier("key-save") }
                }
            }
        }
        .macSheet().screenID("key-sheet").onDisappear { check?.cancel() }
        .confirmationDialog("Remove the key?", isPresented: $askRemove, titleVisibility: .visible) {
            Button("Remove", role: .destructive) { if market.saveKey(nil) { dismiss() } else { problem = "The key could not be removed from the keychain." } }
            Button("Cancel", role: .cancel) {}
        } message: { Text("Tradera's ads stop showing on all your devices until you type it again.") }
    }
    private func step(_ n: Int, _ text: String) -> some View {
        HStack(spacing: 10) { IconBadge(symbol: "\(n).circle", colour: Theme.services, size: 30); Text(text).fixedSize(horizontal: false, vertical: true) }.tightRow().accessibilityElement(children: .combine)
    }
    private func save(_ key: TraderaAPI.Key) {
        checking = true; problem = nil
        check = Task {
            let refused = await market.refuses(key)
            // Cancel means nothing is kept, also while Tradera is still being asked.
            guard !Task.isCancelled else { return }
            checking = false
            if refused { problem = "Tradera did not accept this App ID and App Key. Check them and try again."; return }
            if market.saveKey(key) { dismiss() } else { problem = "The key could not be saved in the keychain." }
        }
    }
}
