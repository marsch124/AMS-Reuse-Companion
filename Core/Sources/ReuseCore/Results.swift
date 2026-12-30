import Foundation

/// One line of the results, whether Tradera found it or he added it.
public struct Hit: Identifiable, Equatable, Sendable {
    public enum Source: Equatable, Sendable { case tradera(Int), find(String) }
    public var id: String
    public var source: Source
    public var siteID: String
    public var title: String
    /// A price that can be compared; nil for a running auction.
    public var price: Int?
    public var bid: Int?
    public var bids: Int
    public var ends: Date?
    public var compared: String?
    public var seller: String
    public var link: String
    public var picture: String?
    public var risk: Risk
    /// The wishes its own words fulfil.
    public var has: [String]
    /// The year in its title when that is older than wished.
    public var olderYear: Int?
    /// The ad itself says broken or locked: these come last.
    public var fault: Fault?
    /// What its risk needs is still being read: no risk is shown yet.
    public var checking = false
}

public enum HitOrder: String, CaseIterable, Identifiable, Sendable {
    case risk, price, ending
    public var id: String { rawValue }
    public var title: String { self == .risk ? "Lowest risk first" : self == .price ? "Lowest price first" : "Ending soonest first" }
}

/// What an ad's own words say, read once: the list is made anew with every group of ratings.
private enum Read {
    private static let lock = NSLock()
    nonisolated(unsafe) private static var faults: [String: Fault?] = [:], stars: [String: [String]] = [:]
    static func fault(_ title: String, _ about: String) -> Fault? {
        let key = title + "\u{1}" + about
        if let f = lock.withLock({ faults[key] }) { return f }
        let f = Fault.found(title: title, about: about)
        lock.withLock { if faults.count > 1500 { faults = [:] }; faults[key] = .some(f) }
        return f
    }
    static func wishes(_ w: [String], _ text: String) -> [String] {
        guard !w.isEmpty else { return [] }
        let key = w.joined(separator: "\u{2}") + "\u{1}" + text
        if let s = lock.withLock({ stars[key] }) { return s }
        let s = Search.fulfilled(w, by: text)
        lock.withLock { if stars.count > 1500 { stars = [:] }; stars[key] = s }
        return s
    }
}

public enum Results {
    public static func hits(thing: Thing, finds: [Find], listings: [Listing], ratings: [Int: SellerRecord], usual: Usual?, sites: ReuseData = ReuseData(), order: HitOrder, readingSold: Bool = false, readingRatings: Bool = false, now: Date = Date()) -> [Hit] {
        let wishes = Search.wishes(thing)
        func older(_ title: String) -> Int? {
            guard let from = thing.yearFrom, let y = Search.year(in: title), y < from else { return nil }
            return y
        }
        func compared(_ p: Int?) -> String? { p.flatMap { p in usual.map { Usual.compared(p, to: $0.price) } } }
        var out = finds.map { f in
            let fault = Read.fault(f.title, "")
            return Hit(id: "find-" + f.id, source: .find(f.id), siteID: f.site, title: f.title.trimmed.isEmpty ? "Ad without a name" : f.title.trimmed, price: f.price, bid: nil, bids: 0, ends: nil,
                compared: fault == nil ? compared(f.price) : nil, seller: "", link: f.link, picture: nil,
                risk: Risk.of(.init(price: f.price, usual: usual?.price, newPrice: thing.newPrice, seller: f.knownSeller, wantsPaymentFirst: f.wantsPaymentFirst, canMeet: f.canMeet, fault: fault, falseSite: sites.falseSite(link: f.link, site: f.site))),
                has: Search.fulfilled(wishes, by: f.title), olderYear: older(f.title), fault: fault, checking: readingSold && f.price != nil)
        }
        // An ad he added by hand that Tradera also finds shows once: his own.
        let known = Set(finds.compactMap { f in Web.url(f.link).flatMap { traderaNumber($0) } })
        out += listings.filter { !known.contains($0.id) && ($0.ends ?? .distantFuture) > now }.map { l in
            let r = ratings[l.sellerID], fault = Read.fault(l.title, l.about)
            let words = [l.sellerName, l.rating.map(Risk.rating)].compactMap { $0 }.filter { !$0.isEmpty }
            return Hit(id: "tradera-\(l.id)", source: .tradera(l.id), siteID: Site.tradera.id, title: l.title, price: l.price, bid: l.bid, bids: l.bids, ends: l.ends,
                       compared: fault == nil ? compared(l.price) : nil, seller: words.joined(separator: ", "), link: l.link, picture: l.picture,
                       risk: Risk.of(.init(price: l.price, usual: usual?.price, newPrice: thing.newPrice, isAuction: l.bid != nil, seller: l.isShop ? .shop : .unknown, rating: l.rating, good: r?.good, bad: r?.bad, recordKnown: r != nil, fault: fault)),
                       has: Read.wishes(wishes, l.title + "\n" + l.about), olderYear: older(l.title), fault: fault,
                       checking: (readingSold && l.price != nil) || (readingRatings && r == nil))
        }
        func money(_ h: Hit) -> Int { h.price ?? h.bid ?? Int.max }
        /// A fixed price first, then bids (they still rise), then ads without a price.
        func kind(_ h: Hit) -> Int { h.price != nil ? 0 : h.bid != nil ? 1 : 2 }
        func last(_ h: Hit) -> Int { h.fault == nil ? 0 : 1 }
        return out.sorted { a, b in
            if order != .ending, last(a) != last(b) { return last(a) < last(b) }
            switch order {
            case .risk: return (a.risk.level.rawValue, a.olderYear == nil ? 0 : 1, -a.has.count, kind(a), money(a), a.id) < (b.risk.level.rawValue, b.olderYear == nil ? 0 : 1, -b.has.count, kind(b), money(b), b.id)
            case .price: return (kind(a), money(a), a.id) < (kind(b), money(b), b.id)
            case .ending: return (a.ends ?? .distantFuture, money(a), a.id) < (b.ends ?? .distantFuture, money(b), b.id)
            }
        }
    }
    /// The list as he sees it stays put while risks are still arriving: what was there keeps its place, new ones follow.
    public static func held(_ new: [Hit], as before: [String]) -> [Hit] {
        let place = Dictionary(before.enumerated().map { ($1, $0) }, uniquingKeysWith: { a, _ in a })
        return new.enumerated().sorted { a, b in
            (place[a.element.id] ?? Int.max, a.offset) < (place[b.element.id] ?? Int.max, b.offset)
        }.map(\.element)
    }
    /// The item number in a Tradera address ("…/item/344/612345678/…"): the category comes first, the item last.
    static func traderaNumber(_ url: URL) -> Int? {
        guard url.host?.lowercased().hasSuffix("tradera.com") == true else { return nil }
        return url.pathComponents.filter { $0.count >= 6 && $0.allSatisfy(\.isNumber) }.last.flatMap(Int.init)
    }
}
