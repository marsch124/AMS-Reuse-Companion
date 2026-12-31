import SwiftUI
import ReuseCore

@main
struct ReuseApp: App {
    @StateObject private var store = Store()
    @StateObject private var desk = Desk()
    @StateObject private var market = Market()
    @StateObject private var paragon = ParagonDoor()
    @StateObject private var photos = PhotoBox()

    var body: some Scene {
        #if os(macOS)
        // One window: the app keeps one place (which item, which page with Save is open) for itself.
        Window("AMS Reuse Companion", id: "main") { root.handlesExternalEvents(preferring: ["*"], allowing: ["*"]).frame(minWidth: 900, minHeight: 560) }
            .defaultSize(width: 1240, height: 800)
            .commands { ItemCommands(desk: desk, store: store, market: market) }
        Window("How it works", id: "guide") { NavigationStack { GuideView() }.modifier(TestLook()) }.defaultSize(width: 520, height: 700).handlesExternalEvents(matching: [])
        Window("What's new", id: "news") { NavigationStack { WhatsNewView() }.modifier(TestLook()) }.defaultSize(width: 520, height: 700).handlesExternalEvents(matching: [])
        Settings {
            SettingsScreen().environmentObject(store).environmentObject(market).environmentObject(paragon).environmentObject(desk)
                .frame(width: 520, height: 620).modifier(TestLook())
        }
        #else
        WindowGroup { root }.commands { ItemCommands(desk: desk, store: store, market: market) }
        #endif
    }
    private var root: some View {
        RootView().environmentObject(store).environmentObject(desk).environmentObject(market).environmentObject(paragon).environmentObject(photos).modifier(TestLook())
            .onOpenURL { _ in }     // `amsreuse://` only opens the app, as it was left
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
        CommandGroup(before: .toolbar) {
            Button("Buy") { desk.tab = .item }.keyboardShortcut("1").disabled(desk.sheet != nil)
            Button("Sell") { desk.tab = .sell }.keyboardShortcut("2").disabled(desk.sheet != nil)
        }
        CommandGroup(after: .toolbar) { Picker("Sort Results", selection: $order) { ForEach(HitOrder.allCases) { Text($0.title).tag($0) } } }
        CommandGroup(replacing: .newItem) {
            // Never while a page with Save is open: it would be swapped away with what was typed.
            Button("New") { desk.newThing(store) }.keyboardShortcut("n").disabled(desk.sheet != nil)
            Button("New Sale") { desk.newSale(store) }.keyboardShortcut("n", modifiers: [.command, .option]).disabled(desk.sheet != nil)
            Button("Add an Ad…") { desk.addFind(store) }.keyboardShortcut("n", modifiers: [.command, .shift]).disabled(desk.sheet != nil)
        }
        CommandMenu("Looking For") {
            Button("Search") { desk.search(store, market) }.keyboardShortcut(.return, modifiers: .command).disabled(desk.sheet != nil)
            Button("Add a Site…") { desk.sheet = .site(nil) }.disabled(desk.sheet != nil)
            Divider()
            Button("My List…") { desk.sheet = .list }.keyboardShortcut("l").disabled(desk.sheet != nil)
            Button("Compare Ads…") { desk.sheet = .compare }.disabled(desk.sheet != nil || desk.tab == .sell || desk.hits.count < 2)
            Button("Remove…") { desk.askRemove = true }.disabled(desk.sheet != nil || desk.tab == .sell || !desk.isKept(store))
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

/// "Not saved": a change that could not be kept. On the main window and on every page that opens on top, because an alert
/// on what lies behind never shows. The page opened last says it.
private struct NotSavedAlert: ViewModifier {
    let onSheet: Bool
    @EnvironmentObject private var store: Store
    @State private var level = 0
    func body(content: Content) -> some View {
        content.alert("Not saved", isPresented: Binding(get: { store.notSaved != nil && store.sheetsOpen == level },
                                                         set: { if !$0 { store.notSaved = nil } })) {
            Button("OK", role: .cancel) {}
        } message: { Text(store.notSaved ?? "") }
        .onAppear { if onSheet, level == 0 { store.sheetsOpen += 1; level = store.sheetsOpen } }
        .onDisappear { if onSheet, level > 0 { store.sheetsOpen = level - 1; level = 0 } }
    }
}
extension View {
    func notSavedAlert(onSheet: Bool = true) -> some View { modifier(NotSavedAlert(onSheet: onSheet)) }
}

enum Sheet: Identifiable, Equatable {
    case find(String?), site(String?), task(Hit), risk(Hit), about, sold, key, settings
    case ad(Hit), stand(Hit), letter(Hit), pay(Hit), wrong(Hit?), compare, list, welcome
    /// A sale, and which buyer or photo.
    case buyer(String, String?), reply(String, String?), soldFor(String), photo(String), saleSold(String)
    var id: String {
        switch self {
        case .find(let i): "find-\(i ?? "new")"
        case .site(let i): "site-\(i ?? "new")"
        case .task(let h): "task-\(h.id)"
        case .risk(let h): "risk-\(h.id)"
        case .ad(let h): "ad-\(h.id)"
        case .stand(let h): "stand-\(h.id)"
        case .letter(let h): "letter-\(h.id)"
        case .pay(let h): "pay-\(h.id)"
        case .wrong(let h): "wrong-\(h?.id ?? "")"
        case .compare: "compare"
        case .list: "list"
        case .welcome: "welcome"
        case .buyer(let s, let b): "buyer-\(b ?? "new-" + s)"
        case .reply(let s, let b): "reply-\(b ?? s)"
        case .soldFor(let s): "soldfor-\(s)"
        case .photo(let p): "photo-\(p)"
        case .saleSold(let s): "salesold-\(s)"
        case .about: "about"
        case .sold: "sold"
        case .key: "key"
        case .settings: "settings"
        }
    }
}

/// Every page that opens on top, from the main window and from another page.
struct SheetContent: View {
    var sheet: Sheet
    var body: some View {
        Group {
            switch sheet {
            case .find(let id): FindSheet(findID: id)
            case .site(let id): SiteSheet(siteID: id)
            case .task(let hit): TaskSheet(hit: hit)
            case .risk(let hit): RiskSheet(hit: hit)
            case .ad(let hit): AdPage(first: hit)
            case .stand(let hit): StandSheet(hit: hit)
            case .letter(let hit): LetterSheet(hit: hit)
            case .pay(let hit): BeforePaySheet(hit: hit)
            case .wrong(let hit): WrongSheet(hit: hit)
            case .compare: CompareSheet()
            case .list: MyListSheet()
            case .welcome: WelcomeSheet()
            case .buyer(let s, let b): BuyerSheet(saleID: s, buyerID: b)
            case .reply(let s, let b): ReplySheet(saleID: s, buyerID: b)
            case .soldFor(let s): SoldForSheet(saleID: s)
            case .photo(let p): PhotoSheet(photoID: p)
            case .saleSold(let s): SoldSheet(saleID: s)
            case .about: AboutPriceSheet()
            case .sold: SoldSheet()
            case .key: KeySheet()
            case .settings: SettingsScreen(isSheet: true).presentationSizing(.page)
            }
        }
        .notSavedAlert().modifier(TestLook())
    }
}

/// Where he is: which item is on the desk, which tab, which page is open.
@MainActor
final class Desk: ObservableObject {
    enum Tab: Hashable { case item, results, sell, settings }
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
    /// What he sees is what he is on: an item that arrives from another device never takes its place under an open page.
    func pin(_ store: Store) { if current == nil, !isNew, !touched { let id = thing(store).id; if store.data.thing(id) != nil { current = id } } }
    func pick(_ id: String) { isNew = false; current = id; hintPaste = false }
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
    func remove(_ store: Store, _ market: Market, _ which: String? = nil) {
        let id = which ?? thing(store).id, isHere = thing(store).id == id
        guard store.removeThing(id) else { return }
        market.forget(id)
        guard isHere else { return }
        isNew = false; current = nil; draft = Thing(); touched = false
    }
    // MARK: What he sells

    @Published var saleID: String?
    /// A new sale lives here until he has said the first thing about it.
    @Published private var saleDraft: Sale?
    func sale(_ id: String, _ store: Store) -> Sale? { store.data.sale(id) ?? (saleDraft?.id == id ? saleDraft : nil) }
    func openSale(_ id: String) { tab = .sell; saleID = id }
    func newSale(_ store: Store) { let s = Sale(sites: store.data.lastSellSites); saleDraft = s; openSale(s.id) }
    func editSale(_ id: String, _ store: Store, _ body: (inout Sale) -> Void) {
        if store.data.sale(id) != nil { store.editSale(id, body); return }
        guard var s = saleDraft, s.id == id else { return }
        let old = s
        body(&s)
        guard s != old else { return }
        saleDraft = s
        // One answer is enough: nothing he tapped is lost.
        _ = keepSale(id, store)
    }
    /// True when the sale is in the file.
    func keepSale(_ id: String, _ store: Store) -> Bool {
        if store.data.sale(id) != nil { return true }
        guard let s = saleDraft, s.id == id, store.addSale(s) else { return false }
        saleDraft = nil
        return true
    }
    /// From an ad he bought: its sale, made now or opened when there is one.
    func sell(_ m: Mark, _ store: Store) {
        if let s = store.data.liveSales.first(where: { $0.fromMark == m.id }) { sheet = nil; openSale(s.id); return }
        let s = store.data.sale(from: m)
        guard store.addSale(s) else { return }
        sheet = nil; openSale(s.id)
    }
    func removeSale(_ id: String, _ store: Store, _ market: Market) { if store.removeSale(id) { market.forget(id); if saleID == id { saleID = nil } } }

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
        leftForSite = Date()
        if visits.count > 300 { visits = Dictionary(uniqueKeysWithValues: visits.sorted { $0.value > $1.value }.prefix(200).map { ($0.key, $0.value) }) }
        if !Store.isDemo && !Store.isUITesting { UserDefaults.standard.set(visits, forKey: "visits") }
    }
    /// The list as it stands on Results: the pages about an ad follow it.
    @Published var hits: [Hit] = []
    var welcomed = false

    /// "Saw a good one? Paste it here.": on his return from a site, at most once a day.
    @Published var hintPaste = false
    private var leftForSite: Date?
    func cameBack(_ store: Store) {
        guard let left = leftForSite else { return }
        leftForSite = nil
        let day = Date().formatted(.iso8601.year().month().day())
        guard Date().timeIntervalSince(left) < 3 * 3600, isKept(store), Store.isDemo || Store.isUITesting || UserDefaults.standard.string(forKey: "hintDay") != day else { return }
        if !Store.isDemo && !Store.isUITesting { UserDefaults.standard.set(day, forKey: "hintDay") }
        hintPaste = true
    }
    /// What he pasted on Results, for the page that opens.
    var pasted: String?
    /// A find belongs to an item, so there must be one.
    func addFind(_ store: Store, pasted text: String? = nil) {
        hintPaste = false
        pasted = text
        guard isKept(store) else { tab = .item; askWords += 1; return }
        sheet = .find(nil)
    }
}

struct RootView: View {
    @EnvironmentObject private var store: Store
    @EnvironmentObject private var desk: Desk
    @EnvironmentObject private var market: Market
    @EnvironmentObject private var paragon: ParagonDoor
    @EnvironmentObject private var photos: PhotoBox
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
            .overlay(alignment: .bottom) { if desk.sheet == nil { UndoBar().padding(.bottom, showsItemAlone ? 64 : 14) } }
            .sheet(item: $desk.sheet) { SheetContent(sheet: $0) }
            .confirmationDialog("Remove “\(desk.thing(store).title)”?", isPresented: $desk.askRemove, titleVisibility: .visible) {
                Button("Remove", role: .destructive) { desk.remove(store, market) }
                Button("Cancel", role: .cancel) {}
            } message: { Text("It and the ads you added to it go away on all your devices. Settings can put them back.") }
            .onAppear {
                market.followed = { [weak store] id in
                    (store?.data.marks(of: id).values.filter { $0.follows && $0.ad.hasPrefix("tradera-") } ?? []).compactMap { Int($0.ad.dropFirst(8)) }
                }
                desk.settle(store); store.firstScreenShown(); paragon.look(); openForPictures(); welcome(); takeShares()
            }
            // Shared ads wait until this device's items are read.
            .onChange(of: store.fileState) { welcome(); photos.send(store); shareItems(store.data.liveThings.map { Shared.Item(id: $0.id, title: $0.title) }); takeShares() }
            // The sales and sellers of the item he has open come after a check of all.
            .onChange(of: market.checking) { _, now in if now == nil, !showsItemAlone || desk.tab == .results { desk.arrive(store, market) } }
            .onChange(of: store.data.liveThings.map { Shared.Item(id: $0.id, title: $0.title) }, initial: true) { _, items in shareItems(items) }
            .onChange(of: desk.sheet) { _, open in if open == nil { takeShares() } }
            #if os(macOS)
            // Quitting the Mac app changes no phase: the last letters are written here.
            .onReceive(NotificationCenter.default.publisher(for: NSApplication.willTerminateNotification)) { _ in store.flush() }
            #endif
            .onChange(of: desk.thing(store).id, initial: true) { _, id in desk.pin(store); market.recall(id); if !showsItemAlone || desk.tab == .results { desk.arrive(store, market) } }
            .onChange(of: desk.tab) { _, tab in if tab == .results { desk.arrive(store, market) } }
            // A new key, or the internet is back.
            .onChange(of: market.ready) { if !showsItemAlone || desk.tab == .results { desk.arrive(store, market, byItself: true) } }
            .onChange(of: phase) { _, new in
                market.isInFront = new == .active
                if new == .active { store.cameToFront(); photos.send(store); paragon.look(); desk.cameBack(store); takeShares(); market.refreshKey(); if !showsItemAlone || desk.tab == .results { desk.arrive(store, market) } }
                else { store.flush(); if new == .background { store.wentToBack() } }
            }
    }

    @ViewBuilder private var layout: some View {
        #if os(macOS)
        if desk.tab == .sell { sellSplit } else { NavigationSplitView {
            ServicesList().navigationSplitViewColumnWidth(min: 200, ideal: 230, max: 300)
        } content: {
            ItemScreen(withServices: false).navigationSplitViewColumnWidth(min: 320, ideal: 360, max: 480)
        } detail: { ResultsScreen() } }
        #else
        if width == .compact {
            TabView(selection: $desk.tab) {
                Tab("Looking for", systemImage: "tag.fill", value: Desk.Tab.item) { NavigationStack { ItemScreen(withServices: true) } }
                Tab("Results", systemImage: "list.bullet.rectangle.portrait.fill", value: Desk.Tab.results) { NavigationStack { ResultsScreen() } }
                Tab("Sell", systemImage: "megaphone.fill", value: Desk.Tab.sell) {
                    NavigationStack(path: Binding(get: { desk.saleID.map { [$0] } ?? [] }, set: { desk.saleID = $0.last })) { SellList().navigationDestination(for: String.self) { SalePage(saleID: $0).id($0) } }
                }
                Tab("Settings", systemImage: "gearshape.fill", value: Desk.Tab.settings) { SettingsScreen() }
            }
        } else if desk.tab == .sell { sellSplit } else {
            NavigationSplitView {
                ItemScreen(withServices: true, besideResults: true).safeAreaInset(edge: .top, spacing: 0) { SideSwitch() }.navigationSplitViewColumnWidth(min: 320, ideal: 370, max: 440)
            } detail: { NavigationStack { ResultsScreen() } }
            .navigationSplitViewStyle(.balanced)
        }
        #endif
    }

    /// Mac and iPad: the list, and next to it the page.
    private var sellSplit: some View {
        NavigationSplitView {
            SellList(beside: true).safeAreaInset(edge: .top, spacing: 0) { SideSwitch() }.navigationSplitViewColumnWidth(min: 260, ideal: 310, max: 400)
        } detail: {
            NavigationStack {
                if let id = desk.saleID { SalePage(saleID: id).id(id) }
                else { ContentUnavailableView("Nothing open", systemImage: "megaphone", description: Text("Choose a sale, or tap Sell something.")).frame(maxWidth: .infinity, maxHeight: .infinity).background(Theme.page) }
            }
            #if os(iOS)
            .toolbar { ToolbarItem { Button { desk.sheet = .settings } label: { Label("Settings", systemImage: "gearshape") }.accessibilityIdentifier("open-settings") } }
            #endif
        }
        .navigationSplitViewStyle(.balanced)
        .onAppear { if desk.saleID == nil { desk.saleID = store.data.liveSales.first?.id } }
    }

    /// Three pictures at a real first start: never when there is an item already, here or in iCloud.
    private func welcome() {
        guard desk.sheet == nil, store.fileState == .ready, store.data.holdsNothing, !store.cloudSilent else { return }
        if store.isTestRun { if LaunchArg.has("-welcome"), !desk.welcomed { desk.welcomed = true; desk.sheet = .welcome }; return }
        guard !UserDefaults.standard.bool(forKey: "welcomed") else { return }
        UserDefaults.standard.set(true, forKey: "welcomed")
        desk.sheet = .welcome
    }
    /// The Share page shows his items, the one he looks at first.
    private func shareItems(_ items: [Shared.Item]) {
        #if os(iOS)
        guard !store.isTestRun, store.fileState == .ready else { return }
        let now = desk.thing(store).id
        Shared.write(items.filter { $0.id == now } + items.filter { $0.id != now })
        #endif
    }
    /// Ads he shared from another app: each becomes an ad of its item, once.
    private func takeShares() {
        #if os(iOS)
        guard store.fileState == .ready, desk.sheet == nil, !store.isTestRun else { return }
        let waiting = Shared.waiting()
        guard !waiting.isEmpty else { return }
        var last: String?, added = 0
        for s in waiting {
            let id = "find-share-" + s.id
            if !store.data.finds.contains(where: { $0.id == id }) {
                var target = store.data.thing(s.thingID)?.id
                let r = AdText.read(s.text)
                if target == nil {
                    // Its item was removed meanwhile, or there was none yet.
                    let t = Thing(describe: r.title ?? "Shared ad", sites: store.data.lastSites)
                    guard store.addThing(t) else { return }
                    target = t.id
                }
                // The same ad shared twice stays one.
                if let link = r.link, store.data.finds(of: target!).contains(where: { $0.link == link }) { last = target; Shared.remove(s.id); continue }
                var f = Find(id: id, thingID: target!)
                f.take(r, sites: store.data)
                guard store.saveFind(f) else { return }
                last = target; added += 1
            }
            Shared.remove(s.id)
        }
        if let last { desk.pick(last); desk.tab = .results; store.say(added == 0 ? "This ad is on your list already" : "\(count(added, "shared ad")) added") }
        #endif
    }

    /// `-open results|settings` and `-sheet find|newfind|task|risk|about|site|sold|key|settings`, for pictures and screen tests.
    private func openForPictures() {
        guard !opened, store.isTestRun else { return }
        opened = true
        switch LaunchArg.value("-open") {
        case "results": desk.tab = .results
        case "settings": desk.tab = .settings
        case "sell": desk.tab = .sell; desk.saleID = LaunchArg.value("-sale")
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
            if let h = Results.hits(thing: t, finds: store.data.finds(of: t.id), listings: ReuseData.sampleListings(), ratings: ReuseData.sampleRatings, usual: Usual.from(f?.sold ?? ReuseData.sampleSold(), for: t), order: .risk).last { desk.sheet = .risk(h) }
        case "key": desk.sheet = .key
        case "list": desk.sheet = .list
        case "wrong": desk.sheet = .wrong(nil)
        case "ad", "stand", "letter", "pay", "compare":
            let t = desk.thing(store), f = market.found[t.id]
            let hits = Results.hits(thing: t, finds: store.data.finds(of: t.id), listings: ReuseData.sampleListings(), ratings: ReuseData.sampleRatings, usual: Usual.from(f?.sold ?? ReuseData.sampleSold(), for: t), marks: store.data.marks(of: t.id), details: ReuseData.sampleDetails(), order: .risk)
            desk.hits = hits
            if let h = hits.first(where: { $0.id == LaunchArg.value("-hit") ?? "tradera-900001" }) { desk.sheet = switch LaunchArg.value("-sheet") { case "ad": .ad(h); case "stand": .stand(h); case "letter": .letter(h); case "pay": .pay(h); default: .compare } }
        case "settings": desk.sheet = .settings
        case "buyer": desk.sheet = .buyer("sale-bike", "buyer-1")
        case "newbuyer": desk.sheet = .buyer("sale-bike", nil)
        case "reply": desk.sheet = .reply("sale-bike", "buyer-1")
        case "soldfor": desk.sheet = .soldFor("sale-bike")
        case "photo": desk.sheet = .photo("photo-3")
        case "salesold": desk.sheet = .saleSold("sale-bike")
        case "task":
            let t = desk.thing(store)
            if let h = Results.hits(thing: t, finds: store.data.finds(of: t.id), listings: ReuseData.sampleListings(), ratings: [:], usual: nil, order: .risk).first { desk.sheet = .task(h) }
        default: break
        }
    }
}

/// Opens the list of everything he is looking for.
struct ItemsMenu: View {
    @EnvironmentObject private var desk: Desk
    var body: some View {
        Button { desk.sheet = .list } label: { HStack(spacing: 5) { Image(systemName: "tray.full"); Text("My list") }.accessibilityElement(children: .combine) }
            .accessibilityIdentifier("items-menu")
    }
}

/// What was just removed or hidden, with Undo; or a line about what happened.
struct UndoBar: View {
    @EnvironmentObject private var store: Store
    @Environment(\.colorScheme) private var scheme
    var body: some View {
        if let u = store.undo {
            HStack(spacing: 12) {
                Text(u.text).font(.subheadline).lineLimit(2)
                if !u.isNote { Button { store.takeBack() } label: { Label("Undo", systemImage: "arrow.uturn.backward") }.buttonStyle(SoftButton(colour: Theme.results)).fixedSize().accessibilityIdentifier("undo") }
            }
            .padding(.horizontal, 14).padding(.vertical, 8)
            .background(Theme.card, in: Capsule()).overlay { Capsule().stroke(.quaternary) }.shadow(color: .black.opacity(0.18), radius: 8, y: 2)
            .padding(.horizontal, 12).transition(.move(edge: .bottom).combined(with: .opacity)).accessibilityElement(children: .contain).accessibilityIdentifier("undo-bar")
        }
    }
}
