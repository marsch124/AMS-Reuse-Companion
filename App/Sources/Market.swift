import SwiftUI
import Security
import Network
import ReuseCore

/// Tradera's key, kept in the keychain (and through iCloud Keychain on his other devices). Never in the data file.
enum KeyBox {
    private static let service = "com.schabbauer.AMSReuseCompanion.tradera"
    private static var query: [CFString: Any] {
        [kSecClass: kSecClassGenericPassword, kSecAttrService: service, kSecAttrAccount: "key", kSecUseDataProtectionKeychain: true]
    }
    static func read() -> TraderaAPI.Key? {
        var q = query; q[kSecAttrSynchronizable] = kSecAttrSynchronizableAny; q[kSecReturnData] = true; q[kSecMatchLimit] = kSecMatchLimitOne
        var out: CFTypeRef?
        guard SecItemCopyMatching(q as CFDictionary, &out) == errSecSuccess, let d = out as? Data,
              let parts = try? JSONDecoder().decode([String].self, from: d), parts.count == 2 else { return nil }
        let k = TraderaAPI.Key(appID: parts[0], appKey: parts[1])
        return k.isComplete ? k : nil
    }
    static func save(_ key: TraderaAPI.Key?) -> Bool {
        var q = query; q[kSecAttrSynchronizable] = kSecAttrSynchronizableAny
        guard let key else { let s = SecItemDelete(q as CFDictionary); return s == errSecSuccess || s == errSecItemNotFound }
        guard let d = try? JSONEncoder().encode([key.appID, key.appKey]) else { return false }
        let changed = SecItemUpdate(q as CFDictionary, [kSecValueData: d] as CFDictionary)
        if changed == errSecSuccess { return true }
        guard changed == errSecItemNotFound else { return false }
        var new = query; new[kSecAttrSynchronizable] = true; new[kSecValueData] = d; new[kSecAttrAccessible] = kSecAttrAccessibleAfterFirstUnlock
        return SecItemAdd(new as CFDictionary, nil) == errSecSuccess
    }
}

/// What a search brought, for one thing.
struct Found: Codable, Equatable {
    /// How far he has read on in one order.
    struct Pages: Codable, Equatable { var page = 1, pages = 1 }
    /// What was searched on Tradera.
    var words: String
    var from: Int?
    var to: Int?
    /// What the item said then. The same as above, unless he widened the search for once.
    var askedWords: String
    var askedFrom: Int?
    var askedTo: Int?
    var at: Date
    var listings: [Listing]
    /// Per order (`HitOrder`): Tradera is asked for the cheapest and for those ending soonest as well.
    var pages: [String: Pages]
    var sold: [SoldItem]
    /// When the sales were read; older than `at` when the last try failed and the earlier ones still stand.
    var soldAt: Date?
    /// The sold prices could not be fetched (the ads could).
    var soldMissing = false
    var ratings: [Int: SellerRecord] = [:]
    /// Not every seller's record is in: the app was left meanwhile, or Tradera stopped answering.
    var ratingsMissing = false
    /// How many days back the sales go.
    var soldDays = 119
    /// The whole number of ads Tradera has for these words.
    var total: Int?
    /// What he had seen when he last looked, before this search: the ads with their fixed price (0 = none).
    var seen: [Int: Int]?
    var seenAt: Date?
    /// He has looked at THIS list.
    var looked: Date?
    /// What only the ad itself says, by the ad's number.
    var details: [Int: ItemDetail]?
    func usual(for t: Thing) -> Usual? { Usual.from(sold, for: t) }
    var before: Before? { seen.flatMap { s in seenAt.map { Before(seen: s, at: $0, whole: (total ?? .max) <= TraderaAPI.perPage) } } }
    /// How many ads are new, and how many cheaper, since he last looked; nil after a first search.
    var news: (new: Int, cheaper: Int)? {
        guard let before else { return nil }
        let live = listings.filter { ($0.ends ?? .distantFuture) > Date() && details?[$0.id]?.ended != true }
        return (live.filter { before.isNew($0, details?[$0.id]) }.count, live.filter { before.was($0) != nil }.count)
    }
    /// Takes over what the search before knew: what he has seen, and the ads' own details.
    mutating func follow(_ old: Found?) {
        guard let old, old.askedWords == askedWords else { return }
        if let when = old.looked {
            var s = old.seen ?? [:]
            if s.count > 3000 { s = [:] }
            for l in old.listings { s[l.id] = l.price ?? 0 }
            seen = s; seenAt = when
        } else { seen = old.seen; seenAt = old.seenAt }
        details = old.details
    }
    var period: String { soldDays >= 100 ? "4 months" : "\(soldDays) days" }
    /// Older than an hour: prices and auctions may have moved.
    var isOld: Bool { Date().timeIntervalSince(at) > 3600 }
    var isWidened: Bool { words != askedWords || from != askedFrom || to != askedTo }
    func isFor(_ t: Thing) -> Bool { askedWords == Search.words(t) && askedFrom == t.interval.from && askedTo == t.interval.to }
    func hasMore(_ o: HitOrder) -> Bool { pages[o.rawValue].map { $0.page < $0.pages } ?? false }
    mutating func add(_ p: TraderaAPI.Page, _ o: HitOrder, page: Int) {
        let have = Set(listings.map(\.id))
        listings += p.listings.filter { !have.contains($0.id) }
        pages[o.rawValue] = Pages(page: page, pages: p.pages)
        if o == .risk { total = p.total }
    }
}

/// Asks Tradera. One search per thing at a time; a newer one makes an older one's answer count for nothing.
@MainActor
final class Market: ObservableObject {
    /// Why a search failed, and with it what helps.
    struct Problem: Equatable {
        enum Kind { case offline, key, limit, other }
        var kind: Kind; var text: String
        /// Tried again by itself.
        var again = false
    }
    enum Wider { case noLimits, fewerWords }
    enum KeyCheck: Equatable { case works(Int), refused, notNow(String) }

    @Published private(set) var found: [String: Found] = [:]
    @Published private(set) var busy: Set<String> = []
    /// The ads stand there already; the sold prices or the sellers' records are still being read.
    @Published private(set) var readingSold: Set<String> = []
    @Published private(set) var readingRatings: [String: Int] = [:]
    @Published private(set) var problem: [String: Problem] = [:]
    @Published private(set) var hasKey = false
    /// Tradera has answered with this key. A key saved without internet is not "Connected" yet.
    @Published private(set) var keyWorks = false
    /// Goes up when a search may work now: a new key, the internet is back.
    @Published private(set) var ready = 0
    private var key: TraderaAPI.Key?
    private var turn: [String: Int] = [:]
    private let isTest = Store.isDemo || Store.isUITesting
    private let line = NWPathMonitor()
    private var wasOffline = false
    private var work: [String: Task<Void, Never>] = [:]
    private var nextTry: Task<Void, Never>?
    private var tries = 0
    /// When sales were asked for: Tradera allows 30 a minute.
    private var soldCalls: [Date] = []
    /// What failed and is tried again by itself: for these words only, never for ones being typed.
    private var failed: [String: (words: String, from: Int?, to: Int?, run: @MainActor () -> Void)] = [:]
    /// The app is in front. Nothing is tried again behind the others.
    var isInFront = true
    private enum Ask: String { case search, sold, ratings, items }
    /// The Tradera ads he follows for an item: they are looked at too, to see whether they are still for sale.
    var followed: (String) -> [Int] = { _ in [] }
    private var readingDetails: Set<String> = []
    /// The item being looked at by "Check all".
    @Published private(set) var checking: String?
    @Published private(set) var checked: Set<String> = []
    /// Tradera's limit was reached for this kind of question: it is not asked by itself for ten minutes. Kept over a restart.
    private func isQuiet(_ a: Ask) -> Bool { (UserDefaults.standard.object(forKey: "quiet-" + a.rawValue) as? Date ?? .distantPast) > Date() }
    private static func mark(_ k: TraderaAPI.Key?) -> String? { k.map { String(StoreFiles.sha256(Data(($0.appID + "|" + $0.appKey).utf8)).prefix(16)) } }
    private var keyRefused: Bool { key != nil && UserDefaults.standard.string(forKey: "keyRefused") == Market.mark(key) }
    /// Never sends the key to another address, also when Tradera's server points elsewhere.
    private final class StayHome: NSObject, URLSessionTaskDelegate {
        func urlSession(_ session: URLSession, task: URLSessionTask, willPerformHTTPRedirection response: HTTPURLResponse, newRequest request: URLRequest) async -> URLRequest? {
            request.url?.host == TraderaAPI.base.host && request.url?.scheme == "https" ? request : nil
        }
    }
    private let session = URLSession(configuration: .ephemeral, delegate: StayHome(), delegateQueue: nil)
    private var folder: URL { FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask)[0].appendingPathComponent("Results", isDirectory: true) }
    /// The order he has chosen for the list.
    private var order: HitOrder { HitOrder(rawValue: UserDefaults.standard.string(forKey: "sortOrder") ?? "") ?? .risk }

    init() {
        refreshKey()
        guard !isTest else { return }
        line.pathUpdateHandler = { [weak self] path in
            let on = path.status == .satisfied
            Task { @MainActor in
                guard let self else { return }
                if on, self.wasOffline { self.ready += 1 }
                self.wasOffline = !on
            }
        }
        line.start(queue: .global(qos: .utility))
    }

    func refreshKey() {
        if isTest { hasKey = !LaunchArg.has("-noKey"); keyWorks = !LaunchArg.has("-keyNotChecked"); return }
        let old = Market.mark(key)
        key = KeyBox.read(); hasKey = key != nil
        // Another key came through iCloud Keychain: the notice about the old one goes.
        if Market.mark(key) != old { problem = problem.filter { $0.value.kind != .key } }
        keyWorks = key != nil && UserDefaults.standard.string(forKey: "keyWorks") == Market.mark(key)
    }
    private func setWorks(_ on: Bool) {
        guard !isTest else { return }
        UserDefaults.standard.set(on ? Market.mark(key) : nil, forKey: "keyWorks")
        if on { UserDefaults.standard.removeObject(forKey: "keyRefused") }
        if keyWorks != on { keyWorks = on }
    }
    func saveKey(_ new: TraderaAPI.Key?, works: Bool = false) -> Bool {
        guard isTest || KeyBox.save(new) else { return false }
        key = new; hasKey = new != nil
        setWorks(works && new != nil)
        problem = [:]; failed = [:]
        if !isTest { UserDefaults.standard.removeObject(forKey: "keyRefused") }
        if new == nil {
            work.values.forEach { $0.cancel() }
            for id in turn.keys { turn[id, default: 0] += 1 }
            found = [:]; busy = []; readingSold = []; readingRatings = [:]
            if !isTest { try? FileManager.default.removeItem(at: folder) }
        } else { ready += 1 }
        return true
    }

    /// Tries the key with one small search. "Refused" only when Tradera itself says no.
    func check(_ key: TraderaAPI.Key) async -> KeyCheck {
        if isTest { return .works(1240) }
        do { return .works(try TraderaAPI.readSearch(await ask(TraderaAPI.search(words: "lampa", from: nil, to: nil, key: key), .search, tells: false)).total) }
        catch let a as Answer where a.code == 401 || a.code == 403 { return .refused }
        catch { return .notNow(Market.problem(error).text) }
    }

    /// What the last search brought, kept on this device so the results are there again after a restart.
    func recall(_ id: String) {
        guard found[id] == nil else { return }
        if isTest {
            if id == "thing-mac", hasKey, !LaunchArg.has("-notSearched"), !LaunchArg.has("-offline"), !LaunchArg.has("-notRecalled") { found[id] = Market.sample(words: "MacBook Air M3", from: 4000, to: 10000) }
            if LaunchArg.has("-checking"), found[id] != nil { found[id]?.ratings[1] = nil; readingRatings[id] = 1 }
            if LaunchArg.has("-soldMissing"), found[id] != nil { found[id]?.soldMissing = true; found[id]?.soldAt = Date().addingTimeInterval(-2 * 86400) }
            return
        }
        if let d = try? Data(contentsOf: folder.appendingPathComponent(id + ".json")), let f = try? JSONDecoder().decode(Found.self, from: d) { found[id] = f }
    }
    private func keep(_ id: String) {
        guard !isTest, let f = found[id], let d = try? JSONEncoder().encode(f) else { return }
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        try? d.write(to: folder.appendingPathComponent(id + ".json"), options: .atomic)
    }
    func forget(_ id: String) {
        turn[id, default: 0] += 1
        work[id]?.cancel()
        found[id] = nil; busy.remove(id); problem[id] = nil; failed[id] = nil; readingSold.remove(id); readingRatings[id] = nil
        if !isTest { try? FileManager.default.removeItem(at: folder.appendingPathComponent(id + ".json")) }
    }

    /// He opens an item: searched at once when it never was, was changed since, or was searched more than an hour ago.
    /// What is there stays until the new answer is in. A key Tradera refused, or a limit, is not tried again by itself.
    /// `byItself`: he did nothing; only what failed is tried again, or a new key is used.
    func arrive(_ thing: Thing, byItself: Bool = false) {
        let id = thing.id
        guard hasKey, thing.sites.contains(Site.tradera.id), !Search.words(thing).isEmpty, !busy.contains(id) else { return }
        if isTest, LaunchArg.has("-notSearched") { return }
        if !isTest {
            if keyRefused { problem[id] = Market.problem(Answer(code: 401)); return }
            if isQuiet(.search) { if found[id]?.isFor(thing) != true { problem[id] = Market.problem(Answer(code: 429)) }; return }
        }
        // The key is another one now, or the ten minutes are over.
        if problem[id]?.kind == .key || problem[id]?.kind == .limit { problem[id] = nil }
        if let p = problem[id] {
            guard p.again else { return }
            if let f = failed[id], f.words == Search.words(thing), f.from == thing.interval.from, f.to == thing.interval.to { failed[id] = nil; f.run(); return }
            // The words are others now: the promise to try again is no longer true, and nothing is searched while he types.
            if byItself { problem[id] = nil; return }
        }
        if let f = found[id], f.isFor(thing), !f.isOld, problem[id] == nil {
            // The app was left while sales or ratings were still coming: only those are fetched.
            guard !isTest, !readingSold.contains(id), (readingRatings[id] ?? 0) <= 0, let key else { return }
            if f.soldMissing, !isQuiet(.sold) { soldAgain(thing) }
            let mine = turn[id]
            Task {
                if f.ratingsMissing, !isQuiet(.ratings) { await fetchRatings(thing, mine: mine, key: key) }
                await fetchDetails(thing, mine: mine, key: key)
            }
            return
        }
        search(thing, byItself: true)
    }
    /// Tradera could not be reached. The line may be there and still lead nowhere, so it is tried again: after 15,
    /// 30, then every 60 seconds, for the item he looks at, while the app is in front.
    private func tryLater(_ thing: Thing, _ run: @escaping @MainActor () -> Void) {
        failed[thing.id] = (Search.words(thing), thing.interval.from, thing.interval.to, run)
        tries += 1
        nextTry?.cancel()
        let wait = tries == 1 ? 15 : tries == 2 ? 30 : 60
        nextTry = Task { try? await Task.sleep(for: .seconds(wait)); if !Task.isCancelled, isInFront { ready += 1 } }
    }

    /// `wider` searches once without the price limits or with one word less; the item itself stays as it is.
    func search(_ thing: Thing, wider: Wider? = nil, byItself: Bool = false) {
        let id = thing.id, asked = Search.words(thing), (askedFrom, askedTo) = thing.interval
        guard !asked.isEmpty, hasKey else { return }
        var words = asked, from = askedFrom, to = askedTo
        if let wider {
            if let f = found[id], f.isFor(thing) { words = f.words; from = f.from; to = f.to }
            switch wider {
            case .noLimits: from = nil; to = nil
            case .fewerWords: let w = words.split(separator: " "); if w.count > 1 { words = w.dropLast().joined(separator: " ") }
            }
        }
        turn[id, default: 0] += 1
        let mine = turn[id], order = self.order
        // A try by itself leaves the notice standing until something came.
        if !byItself { problem[id] = nil }
        failed[id] = nil
        if isTest {
            if LaunchArg.has("-offline") { problem[id] = Market.problem(URLError(.notConnectedToInternet)); return }
            if LaunchArg.has("-badKey") { problem[id] = Market.problem(Answer(code: 401)); return }
            var f = Market.sample(words: words, from: from, to: to)
            f.askedWords = asked; f.askedFrom = askedFrom; f.askedTo = askedTo
            if LaunchArg.has("-none"), wider == nil { f.listings = [] }
            found[id] = f; return
        }
        guard let key else { return }
        // The sales are read for the item's own words: "MacBook" alone would give another usual price.
        let before = found[id]
        // Searched a moment ago with the same words: sales and ratings are not read twice.
        let fresh = before != nil && before!.askedWords == asked && !before!.soldMissing && Date().timeIntervalSince(before!.soldAt ?? .distantPast) < 3600
        busy.insert(id); readingSold.remove(id); readingRatings[id] = nil
        work[id]?.cancel()
        work[id] = Task {
            async let sold = fresh ? nil : soldItems(asked, key)
            do {
                async let fitting = page(words, from, to, .risk, 1, key)
                async let ordered: TraderaAPI.Page? = order == .risk ? nil : try? page(words, from, to, order, 1, key)
                let first = try await fitting, second = await ordered
                guard turn[id] == mine else { return }
                // The ads show at once. Until the new sales are in, the ones from before stand with their date.
                let same = before?.askedWords == asked
                var f = Found(words: words, from: from, to: to, askedWords: asked, askedFrom: askedFrom, askedTo: askedTo, at: Date(), listings: [], pages: [:],
                              sold: same ? before?.sold ?? [] : [], soldAt: same ? before?.soldAt : nil, soldMissing: !fresh, ratings: before?.ratings ?? [:], ratingsMissing: true, soldDays: same ? before?.soldDays ?? 119 : 119)
                f.follow(before)
                f.add(first, .risk, page: 1)
                if let second { f.add(second, order, page: 1) }
                found[id] = f
                problem[id] = nil; tries = 0; nextTry?.cancel()
                busy.remove(id)
                if !fresh { readingSold.insert(id) }
                keep(id)
                // He chose another order meanwhile.
                sorted(thing)
                // Asked again at every search: a seller may have got bad ratings since the last one.
                async let ratings: Void = fetchRatings(thing, mine: mine, key: key, again: !fresh)
                let sales = await sold
                if !fresh { takeSold(id, sales, mine) }
                await ratings
                await fetchDetails(thing, mine: mine, key: key, again: true)
            } catch {
                // The sales still on their way are given up with this.
                guard turn[id] == mine else { return }
                busy.remove(id)
                problem[id] = Market.problem(error)
                if problem[id]?.again == true { tryLater(thing) { self.search(thing, wider: wider, byItself: true) } }
            }
        }
    }
    private func page(_ words: String, _ from: Int?, _ to: Int?, _ order: HitOrder, _ n: Int, _ key: TraderaAPI.Key) async throws -> TraderaAPI.Page {
        try TraderaAPI.readSearch(await ask(TraderaAPI.search(words: words, from: from, to: to, order: order, page: n, key: key), .search))
    }
    private func takeSold(_ id: String, _ s: (items: [SoldItem], days: Int)?, _ mine: Int?) {
        guard turn[id] == mine else { return }
        if let s { found[id]?.sold = s.items; found[id]?.soldDays = s.days; found[id]?.soldMissing = false; found[id]?.soldAt = Date() }
        readingSold.remove(id)
        keep(id)
    }
    /// Only the sales once more; the ads stay.
    func soldAgain(_ thing: Thing) {
        let id = thing.id
        guard let f = found[id], let key, !readingSold.contains(id), !busy.contains(id) else { return }
        let mine = turn[id]
        readingSold.insert(id)
        Task { takeSold(id, await soldItems(f.askedWords, key), mine) }
    }

    /// Only what like it sold for, for something he sells. Kept for a day; no ads and no sellers are read.
    func prices(_ thing: Thing, again: Bool = false) {
        let id = thing.id, words = Search.words(thing)
        // A running read for other words gives way to this one.
        guard hasKey, !words.isEmpty, !(readingSold.contains(id) && found[id]?.askedWords == words) else { return }
        recall(id)
        if let f = found[id], f.askedWords == words, !f.soldMissing, !again, Date().timeIntervalSince(f.soldAt ?? .distantPast) < 86400 { return }
        if isTest {
            var f = Market.sample(words: words, from: nil, to: nil)
            f.listings = []; f.sold = f.sold.map { var s = $0; s.price = s.price * 6 / 10; return s }
            if LaunchArg.has("-soldMissing") { f.sold = []; f.soldMissing = true }
            found[id] = f; return
        }
        guard let key, !keyRefused, again || !isQuiet(.sold) else { return }
        turn[id, default: 0] += 1
        let mine = turn[id]
        if found[id]?.askedWords != words { found[id] = Found(words: words, from: nil, to: nil, askedWords: words, askedFrom: nil, askedTo: nil, at: Date(), listings: [], pages: [:], sold: []) }
        readingSold.insert(id)
        Task {
            let s = await soldItems(words, key)
            guard turn[id] == mine else { return }
            if s == nil { found[id]?.soldMissing = true }
            takeSold(id, s, mine)
        }
    }

    /// He chose an order Tradera was not asked for yet.
    func sorted(_ thing: Thing) {
        guard let f = found[thing.id], f.pages[order.rawValue] == nil else { return }
        fetch(thing, page: 1)
    }
    func more(_ thing: Thing) {
        guard let f = found[thing.id] else { return }
        if f.isOld { search(thing); return }
        if f.hasMore(order) { fetch(thing, page: (f.pages[order.rawValue]?.page ?? 0) + 1) }
    }
    private func fetch(_ thing: Thing, page n: Int) {
        let id = thing.id, order = self.order
        guard let f = found[id], let key, !busy.contains(id) else { return }
        let mine = turn[id]
        busy.insert(id); problem[id] = nil
        Task {
            do {
                let p = try await page(f.words, f.from, f.to, order, n, key)
                guard turn[id] == mine else { return }
                found[id]?.add(p, order, page: n)
                found[id]?.ratingsMissing = true
                tries = 0; nextTry?.cancel()
                busy.remove(id)
                keep(id)
                if self.order != order { sorted(thing) }
                await fetchRatings(thing, mine: mine, key: key)
                await fetchDetails(thing, mine: mine, key: key)
            } catch {
                guard turn[id] == mine else { return }
                busy.remove(id); problem[id] = Market.problem(error)
                if problem[id]?.again == true { tryLater(thing) { if self.order == order { self.fetch(thing, page: n) } else { self.problem[id] = nil; self.sorted(thing) } } }
            }
        }
    }

    /// The sales and how many days back they go. nil = could not be fetched; half a list is never taken for the whole.
    private func soldItems(_ words: String, _ key: TraderaAPI.Key) async -> (items: [SoldItem], days: Int)? {
        guard TraderaAPI.soldWordsFit(words) else { return ([], 119) }
        for days in TraderaAPI.soldPeriods {
            var all: [SoldItem] = [], cursor: String?
            // A full first page of a longer period means too many to read: straight on to the shorter one.
            for _ in 0..<(days == TraderaAPI.soldPeriods.last ? 3 : 1) {
                await soldTurn()
                guard !Task.isCancelled, let r = TraderaAPI.sold(words: words, days: days, cursor: cursor, key: key), let d = try? await ask(r, .sold), let part = try? TraderaAPI.readSold(d) else { return nil }
                all += part.items
                cursor = part.next.flatMap { $0.isEmpty ? nil : $0 }
                if cursor == nil { return (all, days) }
            }
            if days == TraderaAPI.soldPeriods.last { return (all, days) }
        }
        return nil
    }

    /// Waits while 25 calls for sales were made within the last minute.
    private func soldTurn() async {
        while !Task.isCancelled {
            soldCalls.removeAll { Date().timeIntervalSince($0) > 60 }
            if soldCalls.count < 25 { soldCalls.append(Date()); return }
            try? await Task.sleep(for: .seconds(2))
        }
    }

    /// The sellers' ratings, five at a time, those of the ads at the top first: each group shows as soon as it is in.
    /// (The screen keeps the list still meanwhile.) A seller whose answer does not come simply has none shown.
    private func fetchRatings(_ thing: Thing, mine: Int?, key: TraderaAPI.Key, again: Bool = false) async {
        let id = thing.id
        guard let f = found[id] else { return }
        let seller = Dictionary(f.listings.map { ("tradera-\($0.id)", $0.sellerID) }, uniquingKeysWith: { a, _ in a })
        let shown = Results.hits(thing: thing, finds: [], listings: f.listings, ratings: f.ratings, usual: f.usual(for: thing), order: order)
        var seen = Set<Int>()
        var left = Array(shown.compactMap { seller[$0.id] }.filter { $0 > 0 && (again || f.ratings[$0] == nil) && seen.insert($0).inserted }.prefix(100))
        let wanted = left
        guard !left.isEmpty else { if (readingRatings[id] ?? 0) <= 0 { found[id]?.ratingsMissing = false; keep(id) }; return }
        readingRatings[id, default: 0] += 1
        while !left.isEmpty, turn[id] == mine {
            let batch = left.prefix(5); left.removeFirst(batch.count)
            var got: [Int: SellerRecord] = [:]
            await withTaskGroup(of: (Int, SellerRecord?).self) { group in
                for s in batch { group.addTask {
                    // Tradera has no record of this seller: nobody has rated them yet. Any other failure is not known.
                    do { return (s, try TraderaAPI.readRatings(await self.ask(TraderaAPI.ratings(sellerID: s, key: key), .ratings)) ?? SellerRecord(good: 0, bad: 0)) }
                    catch let a as Answer where a.code == 404 { return (s, SellerRecord(good: 0, bad: 0)) }
                    catch { return (s, nil) }
                } }
                for await (s, r) in group { if let r { got[s] = r } }
            }
            // Not one of five came: the line hangs or the limit is reached. The rest is not waited for.
            if got.isEmpty { break }
            if turn[id] == mine { found[id]?.ratings.merge(got) { $1 } }
        }
        guard turn[id] == mine else { return }
        readingRatings[id, default: 1] -= 1
        if (readingRatings[id] ?? 0) <= 0 { found[id]?.ratingsMissing = wanted.contains { found[id]?.ratings[$0] == nil } }
        keep(id)
    }

    /// Freight, pictures, whole text and start of the ads at the top, five at a time. `again`: those he follows are asked
    /// once more, to see whether they are still for sale.
    private func fetchDetails(_ thing: Thing, mine: Int?, key: TraderaAPI.Key, again: Bool = false) async {
        let id = thing.id
        guard let f = found[id], !readingDetails.contains(id), !isQuiet(.items) else { return }
        readingDetails.insert(id)
        defer { readingDetails.remove(id) }
        let have = f.details ?? [:]
        let shown = Results.hits(thing: thing, finds: [], listings: f.listings, ratings: f.ratings, usual: f.usual(for: thing), order: order).compactMap { h -> Int? in if case .tradera(let n) = h.source { n } else { nil } }
        var seen = Set<Int>()
        var left = (followed(id).filter { again || have[$0] == nil } + shown.prefix(60).filter { have[$0] == nil }).filter { seen.insert($0).inserted }
        while !left.isEmpty, turn[id] == mine, !Task.isCancelled {
            let batch = left.prefix(5); left.removeFirst(batch.count)
            let got = await details(Array(batch), key)
            if got.isEmpty { break }
            if turn[id] == mine { found[id]?.details = (found[id]?.details ?? [:]).merging(got) { $1 } }
        }
        if turn[id] == mine { keep(id) }
    }
    private func details(_ ids: [Int], _ key: TraderaAPI.Key) async -> [Int: ItemDetail] {
        var got: [Int: ItemDetail] = [:]
        await withTaskGroup(of: (Int, ItemDetail?).self) { group in
            for n in ids { group.addTask {
                do { return (n, try TraderaAPI.readItem(await self.ask(TraderaAPI.item(n, key: key), .items))) }
                catch let a as Answer where a.code == 404 || a.code == 410 { return (n, ItemDetail(ended: true)) }
                catch { return (n, nil) }
            } }
            for await (n, d) in group { if let d { got[n] = d } }
        }
        return got
    }

    /// The list has stood before him for a moment: the next search says what is new since now.
    func looked(_ id: String) {
        guard found[id] != nil, found[id]?.looked == nil else { return }
        found[id]?.looked = Date()
        keep(id)
    }

    /// Searches every item, one after the other. Only the ads and what is new: sales and sellers follow when he opens one.
    func checkAll(_ things: [Thing]) {
        guard checking == nil, hasKey else { return }
        let list = things.filter { $0.sites.contains(Site.tradera.id) && !Search.words($0).isEmpty }
        checked = []
        guard !list.isEmpty else { return }
        checking = list[0].id
        Task {
            for t in list {
                checking = t.id
                recall(t.id)
                if isTest { if found[t.id] == nil { found[t.id] = Market.sample(words: Search.words(t), from: t.interval.from, to: t.interval.to) } }
                else { guard let key, await check(t, key) else { break } }
                checked.insert(t.id)
            }
            checking = nil
        }
    }
    /// False when going on makes no sense: the key is refused, a limit is reached, there is no internet.
    private func check(_ t: Thing, _ key: TraderaAPI.Key) async -> Bool {
        let id = t.id
        guard !busy.contains(id) else { return true }
        turn[id, default: 0] += 1
        let mine = turn[id], words = Search.words(t), (from, to) = t.interval, before = found[id], same = before?.askedWords == words
        work[id]?.cancel(); busy.insert(id); readingSold.remove(id); readingRatings[id] = nil
        do {
            let p = try await page(words, from, to, .risk, 1, key)
            guard turn[id] == mine else { return true }
            var f = Found(words: words, from: from, to: to, askedWords: words, askedFrom: from, askedTo: to, at: Date(), listings: [], pages: [:],
                          sold: same ? before?.sold ?? [] : [], soldAt: same ? before?.soldAt : nil, soldMissing: true, ratings: before?.ratings ?? [:], ratingsMissing: true, soldDays: same ? before?.soldDays ?? 119 : 119)
            f.follow(before)
            f.add(p, .risk, page: 1)
            // Only an ad he has not seen can be new, and its own page says since when it is there.
            if let seen = f.seen {
                var left = f.listings.map(\.id).filter { seen[$0] == nil && f.details?[$0] == nil }
                while !left.isEmpty, turn[id] == mine {
                    let batch = Array(left.prefix(5)); left.removeFirst(batch.count)
                    let got = await details(batch, key)
                    if got.isEmpty { break }
                    f.details = (f.details ?? [:]).merging(got) { $1 }
                }
            }
            guard turn[id] == mine else { return true }
            found[id] = f; problem[id] = nil; failed[id] = nil; busy.remove(id); keep(id)
            return true
        } catch {
            guard turn[id] == mine else { return true }
            busy.remove(id); problem[id] = Market.problem(error)
            return problem[id]?.kind == .other && problem[id]?.again != true
        }
    }

    struct Answer: Error { let code: Int }
    /// `tells`: what Tradera answers says whether the SAVED key works.
    private func ask(_ r: URLRequest, _ what: Ask, tells: Bool = true) async throws -> Data {
        let (d, answer) = try await session.data(for: r)
        let code = (answer as? HTTPURLResponse)?.statusCode ?? 0
        if tells, r.value(forHTTPHeaderField: "X-App-Key") == key?.appKey {
            // Only a refused search says it: the sales or ratings may be closed to a key that is good.
            if what == .search, (200..<300).contains(code) { if !keyWorks { setWorks(true) } } else if what == .search, code == 401 || code == 403 { setWorks(false); UserDefaults.standard.set(Market.mark(key), forKey: "keyRefused") }
            if code == 429 { UserDefaults.standard.set(Date().addingTimeInterval(600), forKey: "quiet-" + what.rawValue) }
        }
        guard (200..<300).contains(code) else { throw Answer(code: code) }
        return d
    }

    static func problem(_ error: Error) -> Problem {
        if let a = error as? Answer {
            switch a.code {
            case 401, 403: return Problem(kind: .key, text: "Tradera did not accept the key.")
            case 429: return Problem(kind: .limit, text: "Tradera's limit for searches is reached. Try again in ten minutes.")
            default: return Problem(kind: .other, text: "Tradera did not answer as it should (\(a.code)). Try again in a while.")
            }
        }
        if let r = error as? TraderaAPI.Refused { return Problem(kind: .other, text: "Tradera says: " + r.message) }
        if let u = error as? URLError {
            return [.notConnectedToInternet, .dataNotAllowed, .networkConnectionLost, .cannotFindHost, .internationalRoamingOff].contains(u.code)
                ? Problem(kind: .offline, text: "There is no internet connection. The search starts by itself when it is back.", again: true)
                : u.code == .timedOut || u.code == .cannotConnectToHost ? Problem(kind: .other, text: "Tradera does not answer. It is tried again by itself.", again: true)
                : Problem(kind: .other, text: "Tradera did not answer. Try again in a while.")
        }
        return Problem(kind: .other, text: "Tradera's answer could not be read. Try again in a while.")
    }

    private static func sample(words: String, from: Int?, to: Int?) -> Found {
        Found(words: words, from: from, to: to, askedWords: words, askedFrom: from, askedTo: to, at: Date(), listings: ReuseData.sampleListings(), pages: ["risk": .init(), "price": .init(), "ending": .init()],
              sold: ReuseData.sampleSold(), soldAt: Date(), ratings: ReuseData.sampleRatings, total: 2, seen: [900002: 0], seenAt: Date().addingTimeInterval(-86400), details: ReuseData.sampleDetails())
    }
}
