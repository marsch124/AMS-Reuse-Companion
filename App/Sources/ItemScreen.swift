import SwiftUI
import ReuseCore

/// What he wants to buy. Everything typed is kept at once; Search is the one main button.
struct ItemScreen: View {
    var withServices: Bool
    @EnvironmentObject private var store: Store
    @EnvironmentObject private var desk: Desk
    @EnvironmentObject private var market: Market
    @EnvironmentObject private var paragon: ParagonDoor
    @Environment(\.openURL) private var openURL
    @FocusState private var wordsFocused: Bool
    @State private var filling = false
    @State private var fillNote: String?

    private var thing: Thing { desk.thing(store) }
    private func text(_ path: WritableKeyPath<Thing, String>) -> Binding<String> {
        Binding(get: { thing[keyPath: path] }, set: { v in desk.edit(store) { $0[keyPath: path] = v } })
    }
    private func number(_ path: WritableKeyPath<Thing, Int?>) -> Binding<Int?> {
        Binding(get: { thing[keyPath: path] }, set: { v in desk.edit(store) { $0[keyPath: path] = v } })
    }

    var body: some View {
        Form {
            StorageNotices()
            Section {
                Field(name: "Describe it", symbol: "text.quote", colour: Theme.item) {
                    TextField("Describe it", text: text(\.describe), prompt: Text("What are you looking for?"), axis: .vertical)
                        .lineLimit(2...6).focused($wordsFocused).accessibilityIdentifier("item-describe")
                    if canFill {
                        Button { fill() } label: { Label(filling ? "Reading…" : "Fill in the rest", systemImage: "text.badge.checkmark") }
                            .buttonStyle(SoftButton(colour: Theme.item)).disabled(filling).padding(.top, 2).accessibilityIdentifier("item-fill")
                    }
                    if let fillNote { Text(fillNote).font(.footnote).foregroundStyle(.secondary) }
                }
                Field(name: "Model", symbol: "barcode", colour: Color(hex: Paint.blue)) {
                    TextField("Model", text: text(\.model), prompt: Text("For example MacBook Air M3")).accessibilityIdentifier("item-model")
                }
                Field(name: "Price from – to", symbol: "banknote.fill", colour: Theme.results) {
                    HStack(spacing: 8) {
                        NumberField(name: "Price from", prompt: "Any", value: number(\.priceFrom)).accessibilityIdentifier("item-from")
                        Text("–").foregroundStyle(.secondary)
                        NumberField(name: "Price to", prompt: "Any", value: number(\.priceTo)).accessibilityIdentifier("item-to")
                        Text("kr").foregroundStyle(.secondary)
                    }
                }
                Field(name: "Year, this or newer", symbol: "calendar", colour: Color(hex: Paint.orange)) {
                    NumberField(name: "Year, this or newer", prompt: "Any", value: number(\.yearFrom), isYear: true).accessibilityIdentifier("item-year")
                }
                Field(name: "Wishes", symbol: "star.fill", colour: Color(hex: Paint.pink)) {
                    TextField("Wishes", text: text(\.other), prompt: Text("16 GB, Swedish keyboard"), axis: .vertical).lineLimit(1...4).accessibilityIdentifier("item-other")
                }
                Field(name: "Price when new", symbol: "sparkles", colour: Theme.new) {
                    HStack(spacing: 8) {
                        NumberField(name: "Price when new", prompt: "Not known", value: number(\.newPrice)).accessibilityIdentifier("item-new")
                        if thing.newPrice != nil { Text("kr").foregroundStyle(.secondary) }
                        if let url = lookUp {
                            Button { openURL(url) } label: { Label("Look up", systemImage: "arrow.up.right.square") }
                                .buttonStyle(SoftButton(colour: Theme.new)).accessibilityHint("Opens Prisjakt").accessibilityIdentifier("item-lookup")
                        }
                    }
                }
                if paragon.state == .ready {
                    Field(name: "PARAGON project", symbol: "folder.fill", colour: Theme.paragon) { ProjectPicker(projectID: thing.projectID, title: thing.projectTitle) { id, title in
                        desk.edit(store) { $0.projectID = id; $0.projectTitle = title }
                    }.accessibilityIdentifier("item-project") }
                }
            } footer: {
                let words = Search.words(thing)
                if !words.isEmpty { Text("Searches for “\(words)”").accessibilityIdentifier("item-words") }
            }
            if withServices { ServiceRows() }
        }
        .formStyle(.grouped)
        .contentMargins(.top, 8, for: .scrollContent)
        .safeAreaInset(edge: .bottom) {
            Button { wordsFocused = false; desk.search(store, market) } label: {
                Label("Search", systemImage: "magnifyingglass").font(.headline).frame(maxWidth: .infinity).padding(.vertical, 4)
            }
            .buttonStyle(.glassProminent).controlSize(.large)
            .padding(.horizontal, 16).padding(.bottom, 8)
            .accessibilityIdentifier("item-search")
        }
        .navigationTitle(thing.title)
        .inlineTitle()
        #if os(iOS)
        .scrollDismissesKeyboard(.interactively)
        #endif
        .toolbar {
            #if os(iOS)
            ToolbarItem(placement: .topBarLeading) { ItemsMenu() }
            #else
            ToolbarItem { ItemsMenu() }
            #endif
            ToolbarItem { Button { desk.newThing() } label: { Label("New item", systemImage: "plus") }.accessibilityIdentifier("item-add") }
        }
        .onChange(of: desk.askWords) { wordsFocused = true }
        .onChange(of: thing.id) { fillNote = nil }
        .screenID("item-screen")
    }

    private var lookUp: URL? { Site(name: "Prisjakt", address: "https://www.prisjakt.nu/search?query={words}").search(Search.words(thing)) }

    private var canFill: Bool {
        Describer.isAvailable && thing.describe.trimmed.count >= 12 && (thing.model.trimmed.isEmpty || thing.yearFrom == nil || thing.other.trimmed.isEmpty)
    }
    /// Fills only fields that are still empty, and only for the item it was asked for.
    private func fill() {
        let id = thing.id, words = thing.describe
        filling = true; fillNote = nil
        Task {
            let r = await Describer.read(words)
            filling = false
            guard thing.id == id else { return }
            let before = thing
            if let r { desk.edit(store) { t in
                if t.model.trimmed.isEmpty { t.model = r.model }
                if t.yearFrom == nil { t.yearFrom = r.year }
                if t.other.trimmed.isEmpty { t.other = r.wishes }
            } }
            fillNote = thing == before ? "Nothing more was found in your words." : nil
        }
    }
}

/// A whole number: "7 900" while it stands, his own digits while he types.
struct NumberField: View {
    var name: String
    var prompt: String
    @Binding var value: Int?
    var isYear = false
    @State private var typed = ""
    @FocusState private var focused: Bool

    private func shown(_ v: Int?) -> String { v.map { isYear ? String($0) : Money.text($0).replacingOccurrences(of: "\u{00A0}kr", with: "") } ?? "" }
    private func read(_ s: String) -> Int? {
        guard let v = Money.read(s), v > 0 else { return nil }
        return isYear && !(1900...2100).contains(v) ? nil : v
    }
    var body: some View {
        TextField(name, text: $typed, prompt: Text(typed.isEmpty ? prompt : "")).numberPad().focused($focused).monospacedDigit().fixedSize().frame(minWidth: 40, alignment: .leading)
            .onAppear { typed = shown(value) }
            .onChange(of: typed) { _, new in if focused, read(new) != value { value = read(new) } }
            .onChange(of: value) { _, new in if !focused || read(typed) != new { typed = shown(new) } }
            .onChange(of: focused) { _, on in if !on { typed = shown(value) } }
    }
}

struct ProjectPicker: View {
    var projectID: String?
    var title: String
    var choose: (String?, String) -> Void
    @EnvironmentObject private var paragon: ParagonDoor
    @Environment(\.colorScheme) private var scheme
    var body: some View {
        Picker("PARAGON project", selection: Binding(get: { projectID ?? "" }, set: { id in
            choose(id.isEmpty ? nil : id, paragon.projects.first { $0.id == id }?.title ?? (id.isEmpty ? "" : title))
        })) {
            Text("None, tasks go to the Inbox").tag("")
            // Chosen on another device, or finished in PARAGON since: still shown, never lost.
            if let projectID, !paragon.projects.contains(where: { $0.id == projectID }) { Text(title.isEmpty ? "Chosen earlier" : title).tag(projectID) }
            ForEach(paragon.projects) { Text($0.title).tag($0.id) }
        }
        .pickerStyle(.menu).tint(Theme.ink(Theme.paragon, scheme))
        #if os(iOS)
        // The menu brings its own margin; without this it stands to the right of every other field.
        .padding(.leading, -12).padding(.vertical, -7)
        #endif
    }
}

// MARK: - Where to look

#if os(macOS)
struct ServicesList: View {
    var body: some View { List { ServiceRows() }.listStyle(.sidebar) }
}
#endif

struct ServiceRows: View {
    @EnvironmentObject private var store: Store
    @EnvironmentObject private var desk: Desk
    @EnvironmentObject private var market: Market
    @State private var removing: Site?

    var body: some View {
        Section {
            ForEach(store.data.allSites) { site in
                Toggle(isOn: Binding(get: { desk.thing(store).sites.contains(site.id) }, set: { on in
                    desk.edit(store) { t in t.sites.removeAll { $0 == site.id }; if on { t.sites.append(site.id) } }
                })) {
                    HStack(spacing: 10) {
                        IconBadge(symbol: Paint.symbol(site: site.id), colour: Theme.site(site.id), size: 32)
                        VStack(alignment: .leading, spacing: 0) {
                            Text(site.name)
                            Text(site.isInApp ? (market.hasKey ? "Results in the app" : "Needs your key") : "Opens the site").font(.caption).foregroundStyle(.secondary)
                        }
                    }
                }
                .tint(Theme.site(site.id)).tightRow().accessibilityIdentifier("site-\(site.id)")
                .contextMenu { if !site.isBuiltIn { edits(site) } }
                #if os(iOS)
                .swipeActions { if !site.isBuiltIn { edits(site) } }
                #endif
            }
            Button { desk.sheet = .site(nil) } label: { Label("Add a site", systemImage: "plus.circle.fill") }.tightRow().accessibilityIdentifier("site-add")
        } header: { PartHeading(text: "Where to look", symbol: "globe", colour: Theme.services) }
        .confirmationDialog("Remove “\(removing?.name ?? "")”?", isPresented: Binding(get: { removing != nil }, set: { if !$0 { removing = nil } }), titleVisibility: .visible, presenting: removing) { site in
            Button("Remove", role: .destructive) { _ = store.removeSite(site.id) }
            Button("Cancel", role: .cancel) {}
        } message: { _ in Text("Finds you added from it stay.") }
    }
    @ViewBuilder private func edits(_ site: Site) -> some View {
        Button { removing = site } label: { Label("Remove", systemImage: "trash") }.tint(.red)
        Button { desk.sheet = .site(site.id) } label: { Label("Rename", systemImage: "pencil") }.tint(Theme.site(site.id))
    }
}

/// Said on the first page when something about saving needs saying.
struct StorageNotices: View {
    @EnvironmentObject private var store: Store
    var body: some View {
        let lines = [store.localProblem, store.saveProblem.map { "Not sent to iCloud yet: \($0) It is saved on this \(Device.word)." },
                     store.ownCopyUnreadable ? "What this \(Device.word) kept for itself could not be read and was set aside. What was typed without iCloud may be missing." : nil].compactMap { $0 }
        ForEach(lines, id: \.self) { Label($0, systemImage: "exclamationmark.triangle.fill").foregroundStyle(Theme.warn).font(.subheadline) }
        if let line = store.storageNotice {
            Section {
                Label(line, systemImage: "icloud.fill").font(.subheadline).foregroundStyle(store.fileState == .damaged ? Theme.warn : .primary).accessibilityIdentifier("notice-storage")
                if store.fileState == .looking { Button("Start without waiting") { store.startWithoutWaiting() } }
                if store.fileState == .damaged { Button("Go on with what this \(Device.word) has") { store.keepThisDevice() } }
            }
        }
    }
}
