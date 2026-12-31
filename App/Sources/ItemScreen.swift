import SwiftUI
import ReuseCore

/// What he wants to buy. Everything typed is kept at once; Search is the one main button.
struct ItemScreen: View {
    #if os(macOS)
    private static var cursorFreed = false
    #endif
    var withServices: Bool
    /// The iPad shows the item's name over the results next to it.
    var besideResults = false
    @EnvironmentObject private var store: Store
    @EnvironmentObject private var desk: Desk
    @EnvironmentObject private var market: Market
    @EnvironmentObject private var paragon: ParagonDoor
    @Environment(\.openURL) private var openURL
    /// In the order they stand on the page.
    enum Spot: Int, CaseIterable { case describe, from, to, model, year, wishes, new }
    @FocusState private var spot: Spot?
    @State private var filling = false
    @State private var fillNote: String?
    @State private var more = LaunchArg.has("-more")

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
                Group {
                Field(name: "Describe it", symbol: "text.quote", colour: Theme.item) {
                    TextField("Describe it", text: text(\.describe), prompt: Text("What are you looking for?"), axis: .vertical)
                        .lineLimit(1...6).focused($spot, equals: .describe).accessibilityIdentifier("item-describe")
                    if canFill {
                        Button { fill() } label: { Label(filling ? "Reading…" : "Fill in the rest", systemImage: "text.badge.checkmark") }
                            .buttonStyle(SoftButton(colour: Theme.item)).disabled(filling).padding(.top, 2).accessibilityIdentifier("item-fill")
                    }
                    if let fillNote { Text(fillNote).font(.footnote).foregroundStyle(.secondary) }
                }
                Field(name: "Price from – to", symbol: "banknote.fill", colour: Theme.results) {
                    HStack(spacing: 8) {
                        NumberField(name: "Price from", prompt: "Any", value: number(\.priceFrom)).id("priceFrom-\(thing.id)").focused($spot, equals: .from).accessibilityIdentifier("item-from")
                        Text("–").foregroundStyle(.secondary)
                        NumberField(name: "Price to", prompt: "Any", value: number(\.priceTo)).id("priceTo-\(thing.id)").focused($spot, equals: .to).accessibilityIdentifier("item-to")
                        Text("kr").foregroundStyle(.secondary)
                    }
                }
                if !Search.words(thing).isEmpty { searchWords }
                }
                .listRowBackground(Theme.card)
            } footer: {
                #if os(macOS)
                // A Mac form puts a box around every part of its own: the button stands in this part's footer instead.
                searchButton
                #endif
            }
            #if os(iOS)
            // Right under the item: always in the same place, and nothing floats over what he typed.
            Section {
                searchButton.listRowInsets(EdgeInsets()).listRowBackground(Color.clear)
            }
            #endif
            Section {
                Group {
                Button { withAnimation { more.toggle() } } label: {
                    HStack(spacing: 10) {
                        IconBadge(symbol: "slider.horizontal.3", colour: Theme.item, size: 34)
                        VStack(alignment: .leading, spacing: 0) {
                            Text("More details")
                            Text(more ? "Model, year, wishes" : summary).font(.subheadline).foregroundStyle(.secondary).lineLimit(2)
                        }
                        Spacer(minLength: 0)
                        Image(systemName: "chevron.right").font(.footnote.weight(.semibold)).foregroundStyle(.secondary).rotationEffect(.degrees(more ? 90 : 0))
                    }.contentShape(Rectangle())
                }
                .buttonStyle(.plain).tightRow().accessibilityElement(children: .combine).accessibilityValue(more ? "Open" : "Closed").accessibilityIdentifier("item-more")
                if more {
                Field(name: "Model", symbol: "barcode", colour: Theme.services) {
                    TextField("Model", text: text(\.model), prompt: Text("For example MacBook Air M3")).submitLabel(.search).onSubmit { desk.search(store, market) }.focused($spot, equals: .model).accessibilityIdentifier("item-model")
                }
                Field(name: "Year, this or newer", symbol: "calendar", colour: Color(hex: Paint.rose)) {
                    NumberField(name: "Year, this or newer", prompt: "Any", value: number(\.yearFrom), isYear: true).id("yearFrom-\(thing.id)").focused($spot, equals: .year).accessibilityIdentifier("item-year")
                }
                Field(name: "Wishes", symbol: "star.fill", colour: Color(hex: Paint.pink)) {
                    TextField("Wishes", text: text(\.other), prompt: Text("For example 16 GB, Swedish keyboard"), axis: .vertical).lineLimit(1...4).focused($spot, equals: .wishes).accessibilityIdentifier("item-other")
                }
                Field(name: "Price when new", symbol: "shippingbox.fill", colour: Theme.new) {
                    ViewThatFits(in: .horizontal) {
                        HStack(spacing: 8) { newPrice; lookUpButton }
                        VStack(alignment: .leading, spacing: 6) { newPrice; lookUpButton }
                    }
                }
                if paragon.state == .ready {
                    Field(name: "PARAGON project", symbol: "folder.fill", colour: Theme.paragon) { ProjectPicker(projectID: thing.projectID, title: thing.projectTitle) { id, title in
                        desk.edit(store) { $0.projectID = id; $0.projectTitle = title }
                    }.accessibilityIdentifier("item-project") }
                }
                }
                }
                .listRowBackground(Theme.card)
            }
            if withServices { ServiceRows() }
        }
        .formStyle(.grouped)
        .scrollContentBackground(.hidden).background(Theme.page)
        .contentMargins(.top, 8, for: .scrollContent)
        #if os(iOS)
        .navigationTitle(besideResults ? "Looking for" : thing.title)
        #else
        .navigationTitle(thing.title)
        // The Mac puts the cursor into the first field and selects it all: one key would wipe the description.
        .onAppear {
            guard !ItemScreen.cursorFreed else { return }       // once per start: never while he types
            ItemScreen.cursorFreed = true
            DispatchQueue.main.async { NSApp.windows.forEach { $0.makeFirstResponder(nil) } }
        }
        #endif
        .inlineTitle()
        #if os(iOS)
        .listSectionSpacing(12)
        .scrollDismissesKeyboard(.interactively)
        #endif
        .toolbar {
            #if os(iOS)
            ToolbarItem(placement: .topBarLeading) { ItemsMenu() }
            #else
            ToolbarItem { ItemsMenu() }
            #endif
            ToolbarItem { Button { desk.newThing(store) } label: { HStack(spacing: 4) { Image(systemName: "plus"); Text("New") }.accessibilityElement(children: .combine) }.accessibilityIdentifier("item-add") }
            #if os(iOS)
            // The number keys have no key of their own for going on.
            ToolbarItemGroup(placement: .keyboard) {
                Button("Back") { move(-1) }.disabled(spot == Spot.allCases.first).accessibilityIdentifier("keys-back")
                Button("Next") { move(1) }.disabled(spot == Spot.allCases.last).accessibilityIdentifier("keys-next")
                Spacer()
                Button { spot = nil; desk.search(store, market) } label: { HStack(spacing: 5) { Image(systemName: "magnifyingglass"); Text("Search") }.fontWeight(.semibold) }.accessibilityIdentifier("keys-search")
            }
            #endif
        }
        .onChange(of: desk.askWords) { spot = .describe }
        .onChange(of: thing.id) { fillNote = nil }
        .screenID("item-screen")
    }

    private func move(_ step: Int) {
        guard let s = spot, let to = Spot(rawValue: s.rawValue + step) else { return }
        // The next field lies under "More details": it opens first.
        if to.rawValue >= Spot.model.rawValue, !more { more = true; Task { try? await Task.sleep(for: .milliseconds(150)); spot = to } } else { spot = to }
    }
    /// What stands under "More details", in one line.
    private var summary: String {
        let t = thing
        let parts = [t.model.trimmed, t.yearFrom.map { "from \($0)" } ?? "", t.other.trimmed, t.newPrice.map { "new \(Money.text($0))" } ?? "", paragon.state == .ready ? paragon.title(of: t) ?? "" : ""].filter { !$0.isEmpty }
        return parts.isEmpty ? "Model, year, wishes, price when new" : parts.joined(separator: ", ")
    }
    /// The words that are searched, each a tile he can take away; a Swedish word is offered.
    private var searchWords: some View {
        let words = Search.words(thing).split(separator: " ").map(String.init), plain = Search.plainWords(thing), lower = Set(words.map { $0.lowercased() })
        return Field(name: "Searches for", symbol: "magnifyingglass", colour: Theme.services) {
            Flow(spacing: 6) {
                ForEach(Array(words.enumerated()), id: \.offset) { i, w in
                    if words.count > 1 {
                        Button { own(words.enumerated().filter { $0.offset != i }.map(\.element), for: plain) } label: { HStack(spacing: 5) { Text(w); Image(systemName: "xmark").font(.caption.weight(.bold)) } }
                            .buttonStyle(SoftButton(colour: Theme.services)).accessibilityLabel("Leave out \(w)").accessibilityIdentifier("word-\(w)")
                    } else { Text(w).font(.body.weight(.medium)).padding(.vertical, 5).accessibilityIdentifier("word-\(w)") }
                }
                ForEach(Array(words.enumerated()), id: \.offset) { i, w in
                    if let sv = Search.swedishWord(for: w), !lower.contains(sv) {
                        Button { var out = words; out[i] = sv; own(out, for: plain) } label: { HStack(spacing: 5) { Image(systemName: "character.bubble.fill"); Text("\(w) → \(sv)") } }
                            .buttonStyle(SoftButton(colour: Color(hex: Paint.pink))).accessibilityLabel("Search in Swedish: \(sv)").accessibilityIdentifier("swedish-\(w)")
                    }
                }
                if Search.isOwn(thing) {
                    Button { desk.edit(store) { $0.ownWords = ""; $0.ownWordsFor = "" } } label: { Label("As you typed it", systemImage: "arrow.uturn.backward") }.buttonStyle(SoftButton(colour: Theme.new)).accessibilityIdentifier("words-reset")
                }
            }.padding(.top, 2)
        }
        .accessibilityElement(children: .contain).accessibilityIdentifier("item-words")
    }
    private func own(_ words: [String], for plain: String) { let w = words.joined(separator: " "); desk.edit(store) { $0.ownWords = w; $0.ownWordsFor = plain } }
    private var searchButton: some View {
        Button { spot = nil; desk.search(store, market) } label: {
            HStack(spacing: 8) { Image(systemName: "magnifyingglass"); Text("Search") }.foregroundStyle(.white).font(.headline).frame(maxWidth: .infinity).padding(.vertical, 5)
        }
        .mainButton().buttonBorderShape(.capsule).controlSize(.large).accessibilityIdentifier("item-search")
    }
    private var newPrice: some View {
        HStack(spacing: 8) {
            NumberField(name: "Price when new", prompt: "Not known", value: number(\.newPrice)).id("newPrice-\(thing.id)").focused($spot, equals: .new).accessibilityIdentifier("item-new")
            if thing.newPrice != nil { Text("kr").foregroundStyle(.secondary) }
        }
    }
    @ViewBuilder private var lookUpButton: some View {
        if let url = lookUp {
            Button { openURL(url) } label: { Label("Look up", systemImage: "arrow.up.right.square") }
                .buttonStyle(SoftButton(colour: Theme.new)).fixedSize().accessibilityHint("Opens Prisjakt").accessibilityIdentifier("item-lookup")
        }
    }
    private var lookUp: URL? { Site(name: "Prisjakt", address: "https://www.prisjakt.nu/search?query={words}").search(Search.words(thing)) }

    /// The price and the year are read by plain rules on every device; model and wishes need Apple Intelligence.
    private var canFill: Bool {
        let t = thing
        guard t.describe.trimmed.count >= 6 else { return false }
        let told = Told.read(t.describe)
        if t.priceFrom == nil, t.priceTo == nil, told.from != nil || told.to != nil { return true }
        if t.yearFrom == nil, told.year != nil { return true }
        return Describer.isAvailable && t.describe.trimmed.count >= 12 && (t.model.trimmed.isEmpty || t.other.trimmed.isEmpty)
    }
    /// Fills only fields that are still empty, and only for the item it was asked for.
    private func fill() {
        let id = thing.id, words = thing.describe, before = thing, told = Told.read(words)
        fillNote = nil
        desk.edit(store) { t in
            if t.priceFrom == nil, t.priceTo == nil { t.priceFrom = told.from; t.priceTo = told.to }
            if t.yearFrom == nil { t.yearFrom = told.year }
        }
        guard Describer.isAvailable else { return }
        filling = true
        Task {
            let r = await Describer.read(words)
            filling = false
            guard thing.id == id else { return }
            if let r { desk.edit(store) { t in
                if t.model.trimmed.isEmpty { t.model = r.model }
                if t.yearFrom == nil { t.yearFrom = r.year }
                if t.other.trimmed.isEmpty { t.other = r.wishes }
            } }
            fillNote = r == nil ? "The model and wishes could not be read just now. Try again." : thing == before ? "Nothing more was found in your words." : nil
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
        TextField(name, text: $typed, prompt: Text(typed.isEmpty ? prompt : "")).textFieldStyle(.seen).numberPad().focused($focused).monospacedDigit().fixedSize().frame(minWidth: 40, alignment: .leading)
            .onAppear { typed = shown(value) }
            .onChange(of: typed) { _, new in if focused, read(new) != value { value = read(new) } }
            // While he types, only the field decides: field and store would correct each other for ever ("9", "90", "9").
            .onChange(of: value) { _, new in if !focused { typed = shown(new) } }
            // A value from elsewhere (Paste, another device) shows once both stand still.
            .task(id: value) {
                let before = typed
                guard focused, (try? await Task.sleep(for: .milliseconds(500))) != nil, focused, typed == before, read(typed) != value else { return }
                typed = shown(value)
            }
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
        #else
        .padding(.leading, -12)
        #endif
    }
}

// MARK: - Where to look

#if os(macOS)
struct ServicesList: View {
    var body: some View { List { ServiceRows() }.listStyle(.sidebar).contentMargins(.top, 10, for: .scrollContent).safeAreaInset(edge: .top, spacing: 0) { SideSwitch() } }
}
#endif

struct ServiceRows: View {
    @EnvironmentObject private var store: Store
    @EnvironmentObject private var desk: Desk
    @EnvironmentObject private var market: Market
    /// The Mac's side column keeps its own look.
    private var card: Color? {
        #if os(macOS)
        nil
        #else
        Theme.card
        #endif
    }

    #if os(iOS)
    @Environment(\.horizontalSizeClass) private var width
    @Environment(\.dynamicTypeSize) private var textSize
    var body: some View { if width == .compact { tiles } else { rows } }
    /// The iPhone: every site a small tile. A tap switches it on or off.
    private var tiles: some View {
        let sites = store.data.allSites, own = sites.filter { !$0.isBuiltIn }, on = Set(desk.thing(store).sites)
        return Section {
            VStack(alignment: .leading, spacing: 8) {
                LazyVGrid(columns: textSize.isAccessibilitySize ? [GridItem(.flexible())] : [GridItem(.adaptive(minimum: 165), spacing: 8)], spacing: 8) {
                    ForEach(sites) { site in
                        Button { desk.edit(store) { t in if on.contains(site.id) { t.sites.removeAll { $0 == site.id } } else { t.sites.append(site.id) } } } label: { SiteSwitch(site: site, on: on.contains(site.id)) }
                            .buttonStyle(.plain).accessibilityLabel(site.name).accessibilityValue(on.contains(site.id) ? "Searched" : "Not searched").accessibilityAddTraits(on.contains(site.id) ? .isSelected : []).accessibilityIdentifier("site-\(site.id)")
                    }
                }
                Flow(spacing: 8) {
                    if !market.hasKey {
                        Button { desk.sheet = .key } label: { Label("Connect Tradera", systemImage: "key.fill") }.buttonStyle(SoftButton(colour: Theme.site("tradera"))).accessibilityIdentifier("site-connect")
                    }
                    Button { desk.sheet = .site(nil) } label: { Label("Add a site", systemImage: "plus") }.buttonStyle(SoftButton(colour: Theme.services)).accessibilityIdentifier("site-add")
                    ForEach(own) { site in
                        Button { desk.sheet = .site(site.id) } label: { Label("Edit \(site.name)", systemImage: "pencil") }.buttonStyle(SoftButton(colour: Theme.site(site.id)))
                    }
                }
            }
            .listRowInsets(EdgeInsets()).listRowBackground(Color.clear)
        } header: { PartHeading(text: "Where to look", symbol: "globe", colour: Theme.services) }
    }
    #else
    var body: some View { rows }
    #endif

    private var rows: some View {
        Section {
            ForEach(store.data.allSites) { site in
                HStack(spacing: 8) {
                Toggle(isOn: Binding(get: { desk.thing(store).sites.contains(site.id) }, set: { on in
                    desk.edit(store) { t in t.sites.removeAll { $0 == site.id }; if on { t.sites.append(site.id) } }
                })) {
                    HStack(spacing: 10) {
                        IconBadge(symbol: Paint.symbol(site: site.id), colour: Theme.site(site.id), size: 32)
                        VStack(alignment: .leading, spacing: 0) {
                            Text(site.name)
                            if !(site.isInApp && !market.hasKey) { Text(site.isInApp ? "Results in the app" : "Opens the site").font(.caption).foregroundStyle(.secondary) }
                        }
                    }
                }
                .tint(Theme.site(site.id)).accessibilityIdentifier("site-\(site.id)")
                if site.isInApp, !market.hasKey {
                    Button { desk.sheet = .key } label: { Label("Connect", systemImage: "key.fill") }.buttonStyle(SoftButton(colour: Theme.site(site.id))).fixedSize().accessibilityLabel("Connect Tradera").accessibilityIdentifier("site-connect")
                }
                if !site.isBuiltIn {
                    Button { desk.sheet = .site(site.id) } label: { Label("Edit", systemImage: "pencil") }.buttonStyle(SoftButton(colour: Theme.site(site.id))).fixedSize().accessibilityLabel("Edit \(site.name)")
                }
                }
                .tightRow().listRowBackground(card)
            }
            Button { desk.sheet = .site(nil) } label: { Label("Add a site", systemImage: "plus.circle.fill") }.tightRow().listRowBackground(card).accessibilityIdentifier("site-add")
        } header: { PartHeading(text: "Where to look", symbol: "globe", colour: Theme.services) }
    }
}

/// A site that is searched or not: full colour with a tick, or grey.
private struct SiteSwitch: View {
    var site: Site
    var on: Bool
    @Environment(\.colorScheme) private var scheme
    var body: some View {
        HStack(spacing: 8) {
            IconBadge(symbol: Paint.symbol(site: site.id), colour: on ? Theme.site(site.id) : .gray, size: 30)
            VStack(alignment: .leading, spacing: 0) {
                Text(site.name).font(.subheadline.weight(.medium)).lineLimit(1).minimumScaleFactor(0.75)
                Text(!on ? "Off" : site.isInApp ? "In the app" : "Opens the site").font(.caption).foregroundStyle(.secondary).lineLimit(1).minimumScaleFactor(0.8)
            }
            Spacer(minLength: 0)
            Image(systemName: on ? "checkmark.square.fill" : "square").foregroundStyle(on ? Theme.ink(Theme.site(site.id), scheme) : .secondary)
        }
        .padding(8).background(on ? AnyShapeStyle(Theme.wash(Theme.site(site.id), scheme)) : AnyShapeStyle(Theme.card), in: RoundedRectangle(cornerRadius: 12, style: .continuous)).contentShape(Rectangle())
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
                Label { Text(line) } icon: { Image(systemName: store.isCloudOff ? "icloud.slash.fill" : "icloud.fill").foregroundStyle(store.fileState == .damaged ? Theme.warn : Theme.services) }.font(.subheadline).foregroundStyle(store.fileState == .damaged ? Theme.warn : .primary).accessibilityIdentifier("notice-storage")
                if store.isCloudOff { CloudSettingsButton() }
                if store.fileState == .looking { Button("Start without waiting") { store.startWithoutWaiting() } }
                if store.fileState == .damaged { Button("Go on with what this \(Device.word) has") { store.keepThisDevice() } }
            }
        }
    }
}

/// Leads to the place where iCloud Drive is switched on.
struct CloudSettingsButton: View {
    @Environment(\.openURL) private var openURL
    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            #if os(iOS)
            Text("In the Settings app: tap your name, iCloud, then switch on iCloud Drive.").font(.subheadline).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            Button { if let u = URL(string: UIApplication.openSettingsURLString) { openURL(u) } } label: { Label("Open the Settings app", systemImage: "gearshape.fill") }.buttonStyle(SoftButton(colour: Theme.services)).accessibilityIdentifier("cloud-settings")
            #else
            Text("In System Settings: click your name, iCloud, Drive, then switch it on.").font(.subheadline).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            Button { if let u = URL(string: "x-apple.systempreferences:com.apple.systempreferences.AppleIDSettings") { openURL(u) } } label: { Label("Open System Settings", systemImage: "gearshape.fill") }.buttonStyle(SoftButton(colour: Theme.services)).accessibilityIdentifier("cloud-settings")
            #endif
        }
    }
}
