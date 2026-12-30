import SwiftUI
import Security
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
    var words: String
    var from: Int?
    var to: Int?
    var at: Date
    var listings: [Listing]
    var total: Int
    var pages: Int
    var page = 1
    var sold: [SoldItem]
    /// The sold prices could not be fetched (the ads could).
    var soldMissing = false
    var ratings: [Int: SellerRecord] = [:]
    /// How many days back the sales go.
    var soldDays = 119
    var usual: Usual? { Usual.from(sold) }
    var period: String { soldDays >= 100 ? "4 months" : "\(soldDays) days" }
    /// Older than an hour: prices and auctions may have moved.
    var isOld: Bool { Date().timeIntervalSince(at) > 3600 }
    func isFor(_ t: Thing) -> Bool { words == Search.words(t) && from == t.interval.from && to == t.interval.to }
}

/// Asks Tradera. One search per thing at a time; a newer one makes an older one's answer count for nothing.
@MainActor
final class Market: ObservableObject {
    @Published private(set) var found: [String: Found] = [:]
    @Published private(set) var busy: Set<String> = []
    /// The ads stand there already; the sold prices or the sellers' records are still being read.
    @Published private(set) var readingSold: Set<String> = []
    @Published private(set) var readingRatings: [String: Int] = [:]
    @Published private(set) var problem: [String: String] = [:]
    @Published private(set) var hasKey = false
    private var key: TraderaAPI.Key?
    private var turn: [String: Int] = [:]
    private let isTest = Store.isDemo || Store.isUITesting
    /// Never sends the key to another address, also when Tradera's server points elsewhere.
    private final class StayHome: NSObject, URLSessionTaskDelegate {
        func urlSession(_ session: URLSession, task: URLSessionTask, willPerformHTTPRedirection response: HTTPURLResponse, newRequest request: URLRequest) async -> URLRequest? {
            request.url?.host == TraderaAPI.base.host && request.url?.scheme == "https" ? request : nil
        }
    }
    private let session = URLSession(configuration: .ephemeral, delegate: StayHome(), delegateQueue: nil)
    private var folder: URL { FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask)[0].appendingPathComponent("Results", isDirectory: true) }

    init() { refreshKey() }

    func refreshKey() {
        if isTest { hasKey = !LaunchArg.has("-noKey"); return }
        key = KeyBox.read(); hasKey = key != nil
    }
    func saveKey(_ new: TraderaAPI.Key?) -> Bool {
        guard isTest || KeyBox.save(new) else { return false }
        key = new; hasKey = new != nil
        problem = [:]
        if new == nil {
            for id in turn.keys { turn[id, default: 0] += 1 }
            found = [:]; busy = []; readingSold = []; readingRatings = [:]
            if !isTest { try? FileManager.default.removeItem(at: folder) }
        }
        return true
    }

    /// True only when Tradera itself says no: without internet the key is kept and tried at the next search.
    func refuses(_ key: TraderaAPI.Key) async -> Bool {
        if isTest { return false }
        do { _ = try await ask(TraderaAPI.search(words: "lampa", from: nil, to: nil, key: key)); return false }
        catch let a as Answer { return a.code == 401 || a.code == 403 }
        catch { return false }
    }

    /// What the last search brought, kept on this device so the results are there again after a restart.
    func recall(_ id: String) {
        guard found[id] == nil else { return }
        if isTest {
            if id == "thing-mac", hasKey, !LaunchArg.has("-notSearched") { found[id] = Market.sample(words: "MacBook Air M3", from: 4000, to: 10000) }
            if LaunchArg.has("-checking"), found[id] != nil { found[id]?.sold = []; found[id]?.ratings = [:]; readingSold.insert(id); readingRatings[id] = 1 }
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
        found[id] = nil; busy.remove(id); problem[id] = nil; readingSold.remove(id); readingRatings[id] = nil
        if !isTest { try? FileManager.default.removeItem(at: folder.appendingPathComponent(id + ".json")) }
    }

    func search(_ thing: Thing) {
        let id = thing.id, words = Search.words(thing), (from, to) = thing.interval
        guard !words.isEmpty, hasKey else { return }
        turn[id, default: 0] += 1
        let mine = turn[id]
        problem[id] = nil
        if isTest {
            if LaunchArg.has("-offline") { problem[id] = Market.words(URLError(.notConnectedToInternet)); return }
            found[id] = Market.sample(words: words, from: from, to: to); return
        }
        guard let key else { return }
        busy.insert(id); readingSold.remove(id); readingRatings[id] = nil
        Task {
            async let sold = soldItems(words, key)
            do {
                let page = try TraderaAPI.readSearch(await ask(TraderaAPI.search(words: words, from: from, to: to, key: key)))
                guard turn[id] == mine else { return }
                // The ads show at once. Until the sold prices are in they count as missing, also after a restart.
                found[id] = Found(words: words, from: from, to: to, at: Date(), listings: page.listings, total: page.total, pages: page.pages,
                                  sold: [], soldMissing: true, ratings: found[id]?.ratings ?? [:])
                busy.remove(id); readingSold.insert(id)
                keep(id)
                // Asked again at every search: a seller may have got bad ratings since the last one.
                async let ratings: Void = fetchRatings(id, mine: mine, key: key, again: true)
                let s = await sold
                if turn[id] == mine {
                    if let s { found[id]?.sold = s.items; found[id]?.soldDays = s.days; found[id]?.soldMissing = false }
                    readingSold.remove(id)
                    keep(id)
                }
                await ratings
            } catch {
                _ = await sold
                guard turn[id] == mine else { return }
                busy.remove(id)
                problem[id] = Market.words(error)
            }
        }
    }

    func more(_ thing: Thing) {
        let id = thing.id
        if found[id]?.isOld == true { search(thing); return }
        guard let f = found[id], f.page < f.pages, let key, !busy.contains(id) else { return }
        let mine = turn[id]
        busy.insert(id); problem[id] = nil
        Task {
            do {
                let page = try TraderaAPI.readSearch(await ask(TraderaAPI.search(words: f.words, from: f.from, to: f.to, page: f.page + 1, key: key)))
                guard turn[id] == mine, var now = found[id] else { return }
                let have = Set(now.listings.map(\.id))
                now.listings += page.listings.filter { !have.contains($0.id) }
                now.page += 1
                found[id] = now
                busy.remove(id)
                keep(id)
                await fetchRatings(id, mine: mine, key: key)
            } catch {
                guard turn[id] == mine else { return }
                busy.remove(id); problem[id] = Market.words(error)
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
                guard let r = TraderaAPI.sold(words: words, days: days, cursor: cursor, key: key), let d = try? await ask(r), let part = try? TraderaAPI.readSold(d) else { return nil }
                all += part.items
                cursor = part.next.flatMap { $0.isEmpty ? nil : $0 }
                if cursor == nil { return (all, days) }
            }
            if days == TraderaAPI.soldPeriods.last { return (all, days) }
        }
        return nil
    }

    /// The sellers' ratings, five at a time. A seller whose answer does not come simply has none shown.
    private func fetchRatings(_ id: String, mine: Int?, key: TraderaAPI.Key, again: Bool = false) async {
        guard let f = found[id] else { return }
        var left = Array(Set(f.listings.map(\.sellerID)).filter { $0 > 0 && (again || f.ratings[$0] == nil) }.prefix(100))
        var got: [Int: SellerRecord] = [:]
        guard !left.isEmpty else { return }
        readingRatings[id, default: 0] += 1
        while !left.isEmpty, turn[id] == mine {
            let batch = left.prefix(5), before = got.count; left.removeFirst(batch.count)
            await withTaskGroup(of: (Int, SellerRecord?).self) { group in
                for s in batch { group.addTask { (s, try? TraderaAPI.readRatings(await self.ask(TraderaAPI.ratings(sellerID: s, key: key)))) } }
                for await (s, r) in group { if let r { got[s] = r } }
            }
            // Not one of five came: the line hangs or the limit is reached. The rest is not waited for.
            if got.count == before { break }
        }
        // Shown in one go, so the list does not jump about while he reads it.
        guard turn[id] == mine else { return }
        readingRatings[id, default: 1] -= 1
        guard !got.isEmpty else { return }
        found[id]?.ratings.merge(got) { $1 }
        keep(id)
    }

    struct Answer: Error { let code: Int }
    private func ask(_ r: URLRequest) async throws -> Data {
        let (d, answer) = try await session.data(for: r)
        let code = (answer as? HTTPURLResponse)?.statusCode ?? 0
        guard (200..<300).contains(code) else { throw Answer(code: code) }
        return d
    }

    static func words(_ error: Error) -> String {
        if let a = error as? Answer {
            switch a.code {
            case 401, 403: return "Tradera did not accept the key. Check it in Settings."
            case 429: return "Tradera's limit for searches is reached. Try again later."
            default: return "Tradera did not answer as it should (\(a.code)). Try again in a while."
            }
        }
        if let r = error as? TraderaAPI.Refused { return "Tradera says: " + r.message }
        if let u = error as? URLError {
            return [.notConnectedToInternet, .dataNotAllowed, .networkConnectionLost].contains(u.code) ? "There is no internet connection." : "Tradera did not answer. Try again in a while."
        }
        return "Tradera's answer could not be read. Try again in a while."
    }

    private static func sample(words: String, from: Int?, to: Int?) -> Found {
        Found(words: words, from: from, to: to, at: Date(), listings: ReuseData.sampleListings(), total: 2, pages: 1, sold: ReuseData.sampleSold(), ratings: ReuseData.sampleRatings)
    }
}
