import SwiftUI
import ReuseCore

@main
struct ReuseApp: App {
    @StateObject private var store = Store()
    @StateObject private var desk = Desk()
    @StateObject private var market = Market()
    @StateObject private var paragon = ParagonDoor()

    var body: some Scene {
        #if os(macOS)
        // One window: the app keeps one place (which item, which page with Save is open) for itself.
        Window("AMS Reuse Companion", id: "main") { root.frame(minWidth: 900, minHeight: 560) }
            .defaultSize(width: 1240, height: 800)
            .commands { ItemCommands(desk: desk, store: store, market: market) }
        Window("How it works", id: "guide") { NavigationStack { GuideView() }.modifier(TestLook()) }.defaultSize(width: 520, height: 700)
        Window("What's new", id: "news") { NavigationStack { WhatsNewView() }.modifier(TestLook()) }.defaultSize(width: 520, height: 700)
        Settings {
            SettingsScreen().environmentObject(store).environmentObject(market).environmentObject(paragon).environmentObject(desk)
                .frame(width: 520, height: 620).modifier(TestLook())
        }
        #else
        WindowGroup { root }.commands { ItemCommands(desk: desk, store: store, market: market) }
        #endif
    }
    private var root: some View {
        RootView().environmentObject(store).environmentObject(desk).environmentObject(market).environmentObject(paragon).modifier(TestLook())
    }
}

/// Every button of the main window is in the menu bar too, with its keys.
private struct ItemCommands: Commands {
    @ObservedObject var desk: Desk
    @ObservedObject var store: Store
    @ObservedObject var market: Market
    @AppStorage("sortOrder") private var order = HitOrder.risk
    #if os(macOS)
    @Environment(\.openWindow) private var openWindow
    #endif
    var body: some Commands {
        #if os(macOS)
        CommandGroup(replacing: .help) {
            Button("How it works") { openWindow(id: "guide") }
            Button("What's new") { openWindow(id: "news") }
        }
        #endif
        CommandGroup(after: .toolbar) { Picker("Sort Results", selection: $order) { ForEach(HitOrder.allCases) { Text($0.title).tag($0) } } }
        CommandGroup(replacing: .newItem) {
            // Never while a page with Save is open: it would be swapped away with what was typed.
            Button("New") { desk.newThing(store) }.keyboardShortcut("n").disabled(desk.sheet != nil)
            Button("Add an Ad…") { desk.addFind(store) }.keyboardShortcut("n", modifiers: [.command, .shift]).disabled(desk.sheet != nil)
        }
        CommandMenu("Looking For") {
            Button("Search") { desk.search(store, market) }.keyboardShortcut(.return, modifiers: .command).disabled(desk.sheet != nil)
            Button("Add a Site…") { desk.sheet = .site(nil) }.disabled(desk.sheet != nil)
            Divider()
            Button("Remove…") { desk.askRemove = true }.disabled(desk.sheet != nil || !desk.isKept(store))
        }
    }
}

/// `-look dark` / `-look light` force the look for pictures.
struct TestLook: ViewModifier {
    private static let forced: ColorScheme? = {
        let v = LaunchArg.value("-look")
        return v == "dark" ? .dark : v == "light" ? .light : nil
    }()
    func body(content: Content) -> some View { content.preferredColorScheme(TestLook.forced) }
}

/// "Not saved": a change that could not be kept. On the main window and on every page with Save, because an alert
/// on the window behind never shows over an open sheet.
private struct NotSavedAlert: ViewModifier {
    let onSheet: Bool
    @EnvironmentObject private var store: Store
    func body(content: Content) -> some View {
        content.alert("Not saved", isPresented: Binding(get: { store.notSaved != nil && store.sheetsOpen == (onSheet ? 1 : 0) },
                                                         set: { if !$0 { store.notSaved = nil } })) {
            Button("OK", role: .cancel) {}
        } message: { Text(store.notSaved ?? "") }
        .onAppear { if onSheet { store.sheetsOpen += 1 } }
        .onDisappear { if onSheet { store.sheetsOpen = max(0, store.sheetsOpen - 1) } }
    }
}
extension View {
    func notSavedAlert(onSheet: Bool = true) -> some View { modifier(NotSavedAlert(onSheet: onSheet)) }
}

enum Sheet: Identifiable, Equatable {
    case find(String?), site(String?), task(Hit), risk(Hit), about, sold, key, settings
    var id: String {
        switch self {
        case .find(let i): "find-\(i ?? "new")"
        case .site(let i): "site-\(i ?? "new")"
        case .task(let h): "task-\(h.id)"
        case .risk(let h): "risk-\(h.id)"
        case .about: "about"
        case .sold: "sold"
        case .key: "key"
        case .settings: "settings"
        }
    }
}

/// Where he is: which item is on the desk, which tab, which page is open.
@MainActor
final class Desk: ObservableObject {
    enum Tab: Hashable { case item, results, settings }
    @Published var tab = Tab.item
    @Published var sheet: Sheet?
    @Published var askRemove = false
    /// Raised when he presses Search with nothing typed: the first field gets the cursor.
    @Published var askWords = 0
    @Published private var current: String? { didSet { if !Store.isDemo && !Store.isUITesting { UserDefaults.standard.set(current, forKey: "currentThing") } } }
    /// A new item lives here until the first letter is typed; an empty one is never saved.
    @Published private var draft = Thing()
    @Published private var isNew = false
    private var touched = false
    /// At the start: the item from last time may be gone.
    func settle(_ store: Store) { if let c = current, store.data.thing(c) == nil { current = nil } }

    init() { if !Store.isDemo && !Store.isUITesting { current = UserDefaults.standard.string(forKey: "currentThing") } }

    func thing(_ store: Store) -> Thing {
        if isNew { return draft }
        // Removed on another device while it stood here: an empty page, never another item under his cursor.
        if let current { return store.data.thing(current) ?? draft }
        // Something chosen or typed in the new item already: it stays, also when iCloud's items arrive now.
        return touched ? draft : store.data.liveThings.first ?? draft
    }
    func isKept(_ store: Store) -> Bool { store.data.thing(thing(store).id) != nil }
    func pick(_ id: String) { isNew = false; current = id }
    /// A new item starts with the sites used last.
    func newThing(_ store: Store) { draft = Thing(sites: store.data.lastSites); touched = false; isNew = true; tab = .item; askWords += 1 }
    func edit(_ store: Store, _ body: (inout Thing) -> Void) {
        let now = thing(store)
        if store.data.thing(now.id) != nil { store.edit(now.id, body); return }
        var t = now
        body(&t)
        guard t != now else { return }
        touched = true
        draft = t
        // Ticking a site or a project alone does not make an item yet.
        guard !t.isBlank else { return }
        guard store.addThing(t) else { return }
        current = t.id; isNew = false; draft = Thing(); touched = false
    }
    func remove(_ store: Store, _ market: Market) {
        let id = thing(store).id
        guard store.removeThing(id) else { return }
        market.forget(id); isNew = false; current = nil; draft = Thing(); touched = false
    }
    func search(_ store: Store, _ market: Market) {
        let t = thing(store)
        guard !Search.words(t).isEmpty else { tab = .item; askWords += 1; return }
        tab = .results
        if t.sites.contains(Site.tradera.id) { market.search(t) }
    }
    /// He opens the item (or its results): what Tradera has now is fetched by itself.
    func arrive(_ store: Store, _ market: Market, byItself: Bool = false) { if isKept(store) { market.arrive(thing(store), byItself: byItself) } }

    /// When he last opened a site for an item, on this device.
    @Published private var visits: [String: Date] = Store.isDemo || Store.isUITesting ? [:] : (UserDefaults.standard.dictionary(forKey: "visits") as? [String: Date] ?? [:])
    func visited(_ site: String, for thing: String) -> Date? { visits[thing + "|" + site] }
    func visit(_ site: String, for thing: String) {
        visits[thing + "|" + site] = Date()
        if visits.count > 300 { visits = Dictionary(uniqueKeysWithValues: visits.sorted { $0.value > $1.value }.prefix(200).map { ($0.key, $0.value) }) }
        if !Store.isDemo && !Store.isUITesting { UserDefaults.standard.set(visits, forKey: "visits") }
    }
    /// A find belongs to an item, so there must be one.
    func addFind(_ store: Store) {
        guard isKept(store) else { tab = .item; askWords += 1; return }
        sheet = .find(nil)
    }
}

struct RootView: View {
    @EnvironmentObject private var store: Store
    @EnvironmentObject private var desk: Desk
    @EnvironmentObject private var market: Market
    @EnvironmentObject private var paragon: ParagonDoor
    @Environment(\.scenePhase) private var phase
    #if os(iOS)
    @Environment(\.horizontalSizeClass) private var width
    #endif
    @State private var opened = false
    /// The iPhone shows the item without its results next to it.
    private var showsItemAlone: Bool {
        #if os(iOS)
        width == .compact
        #else
        false
        #endif
    }

    var body: some View {
        layout
            #if os(macOS)
            .tint(Theme.results)
            #else
            .tint(Color.accentColor)
            #endif
            .notSavedAlert(onSheet: false)
            .sheet(item: $desk.sheet) { sheet in
                Group {
                    switch sheet {
                    case .find(let id): FindSheet(findID: id)
                    case .site(let id): SiteSheet(siteID: id)
                    case .task(let hit): TaskSheet(hit: hit)
                    case .risk(let hit): RiskSheet(hit: hit)
                    case .about: AboutPriceSheet()
                    case .sold: SoldSheet()
                    case .key: KeySheet()
                    case .settings: SettingsScreen(isSheet: true).presentationSizing(.page)
                    }
                }
                .modifier(TestLook())
            }
            .confirmationDialog("Remove “\(desk.thing(store).title)”?", isPresented: $desk.askRemove, titleVisibility: .visible) {
                Button("Remove", role: .destructive) { desk.remove(store, market) }
                Button("Cancel", role: .cancel) {}
            } message: { Text("It and the ads you added to it go away on all your devices.") }
            .onAppear { desk.settle(store); store.firstScreenShown(); paragon.look(); openForPictures() }
            #if os(macOS)
            // Quitting the Mac app changes no phase: the last letters are written here.
            .onReceive(NotificationCenter.default.publisher(for: NSApplication.willTerminateNotification)) { _ in store.flush() }
            #endif
            .onChange(of: desk.thing(store).id, initial: true) { _, id in market.recall(id); if !showsItemAlone || desk.tab == .results { desk.arrive(store, market) } }
            .onChange(of: desk.tab) { _, tab in if tab == .results { desk.arrive(store, market) } }
            // A new key, or the internet is back.
            .onChange(of: market.ready) { if !showsItemAlone || desk.tab == .results { desk.arrive(store, market, byItself: true) } }
            .onChange(of: phase) { _, new in
                market.isInFront = new == .active
                if new == .active { store.cameToFront(); paragon.look(); market.refreshKey(); if !showsItemAlone || desk.tab == .results { desk.arrive(store, market) } }
                else { store.flush(); if new == .background { store.wentToBack() } }
            }
    }

    @ViewBuilder private var layout: some View {
        #if os(macOS)
        NavigationSplitView {
            ServicesList().navigationSplitViewColumnWidth(min: 200, ideal: 230, max: 300)
        } content: {
            ItemScreen(withServices: false).navigationSplitViewColumnWidth(min: 320, ideal: 360, max: 480)
        } detail: { ResultsScreen() }
        #else
        if width == .compact {
            TabView(selection: $desk.tab) {
                Tab("Looking for", systemImage: "tag.fill", value: Desk.Tab.item) { NavigationStack { ItemScreen(withServices: true) } }
                Tab("Results", systemImage: "list.bullet.rectangle.portrait.fill", value: Desk.Tab.results) { NavigationStack { ResultsScreen() } }
                Tab("Settings", systemImage: "gearshape.fill", value: Desk.Tab.settings) { SettingsScreen() }
            }
        } else {
            NavigationSplitView {
                ItemScreen(withServices: true, besideResults: true).navigationSplitViewColumnWidth(min: 320, ideal: 370, max: 440)
            } detail: { NavigationStack { ResultsScreen() } }
            .navigationSplitViewStyle(.balanced)
        }
        #endif
    }

    /// `-open results|settings` and `-sheet find|newfind|task|risk|about|site|sold|key|settings`, for pictures and screen tests.
    private func openForPictures() {
        guard !opened, store.isTestRun else { return }
        opened = true
        switch LaunchArg.value("-open") {
        case "results": desk.tab = .results
        case "settings": desk.tab = .settings
        default: break
        }
        switch LaunchArg.value("-sheet") {
        case "find": desk.sheet = .find("find-2")
        case "newfind": desk.sheet = .find(nil)
        case "site": desk.sheet = .site(nil)
        case "sold": desk.sheet = .sold
        case "about": desk.sheet = .about
        case "risk":
            let t = desk.thing(store), f = market.found[t.id]
            if let h = Results.hits(thing: t, finds: store.data.finds(of: t.id), listings: ReuseData.sampleListings(), ratings: ReuseData.sampleRatings, usual: f?.usual ?? Usual.from(ReuseData.sampleSold()), order: .risk).last { desk.sheet = .risk(h) }
        case "key": desk.sheet = .key
        case "settings": desk.sheet = .settings
        case "task":
            let t = desk.thing(store)
            if let h = Results.hits(thing: t, finds: store.data.finds(of: t.id), listings: ReuseData.sampleListings(), ratings: [:], usual: nil, order: .risk).first { desk.sheet = .task(h) }
        default: break
        }
    }
}

/// The items he is looking for: pick one, start a new one, remove this one.
struct ItemsMenu: View {
    @EnvironmentObject private var store: Store
    @EnvironmentObject private var desk: Desk
    var body: some View {
        let now = desk.thing(store).id
        Menu {
            if !store.data.liveThings.isEmpty {
                Picker("My list", selection: Binding(get: { now }, set: { desk.pick($0) })) {
                    ForEach(store.data.liveThings) { Text($0.title).tag($0.id) }
                }
                .pickerStyle(.inline)
            }
            Button { desk.newThing(store) } label: { Label("New", systemImage: "plus") }
            if desk.isKept(store) { Button { desk.askRemove = true } label: { Label("Remove “\(desk.thing(store).title)”…", systemImage: "trash") } }
        } label: { HStack(spacing: 5) { Image(systemName: "tray.full"); Text("My list") }.accessibilityElement(children: .combine) }
        .accessibilityIdentifier("items-menu")
    }
}
