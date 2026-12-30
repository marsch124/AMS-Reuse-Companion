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
    /// What its risk needs is still being read: no risk is shown yet.
    public var checking = false
}

public enum HitOrder: String, CaseIterable, Identifiable, Sendable {
    case risk, price, ending
    public var id: String { rawValue }
    public var title: String { self == .risk ? "Lowest risk first" : self == .price ? "Lowest price first" : "Ending soonest first" }
}

public enum Results {
    public static func hits(thing: Thing, finds: [Find], listings: [Listing], ratings: [Int: SellerRecord], usual: Usual?, order: HitOrder, readingSold: Bool = false, readingRatings: Bool = false, now: Date = Date()) -> [Hit] {
        let wishes = Search.wishes(thing)
        func older(_ title: String) -> Int? {
            guard let from = thing.yearFrom, let y = Search.year(in: title), y < from else { return nil }
            return y
        }
        func compared(_ p: Int?) -> String? { p.flatMap { p in usual.map { Usual.compared(p, to: $0.price) } } }
        var out = finds.map { f in
            Hit(id: "find-" + f.id, source: .find(f.id), siteID: f.site, title: f.title.trimmed.isEmpty ? "Ad without a name" : f.title.trimmed, price: f.price, bid: nil, bids: 0, ends: nil,
                compared: compared(f.price), seller: "", link: f.link, picture: nil,
                risk: Risk.of(.init(price: f.price, usual: usual?.price, seller: f.knownSeller, wantsPaymentFirst: f.wantsPaymentFirst, canMeet: f.canMeet)),
                has: Search.fulfilled(wishes, by: f.title), olderYear: older(f.title), checking: readingSold && f.price != nil)
        }
        // An ad he added by hand that Tradera also finds shows once: his own.
        let known = Set(finds.compactMap { f in Web.url(f.link).flatMap { traderaNumber($0) } })
        out += listings.filter { !known.contains($0.id) && ($0.ends ?? .distantFuture) > now }.map { l in
            let r = ratings[l.sellerID]
            let words = [l.sellerName, l.rating.map(Risk.rating)].compactMap { $0 }.filter { !$0.isEmpty }
            return Hit(id: "tradera-\(l.id)", source: .tradera(l.id), siteID: Site.tradera.id, title: l.title, price: l.price, bid: l.bid, bids: l.bids, ends: l.ends,
                       compared: compared(l.price), seller: words.joined(separator: ", "), link: l.link, picture: l.picture,
                       risk: Risk.of(.init(price: l.price, usual: usual?.price, seller: l.isShop ? .shop : .unknown, rating: l.rating, good: r?.good, bad: r?.bad, recordKnown: r != nil)),
                       has: Search.fulfilled(wishes, by: l.title + "\n" + l.about), olderYear: older(l.title),
                       checking: (readingSold && l.price != nil) || (readingRatings && r == nil && !l.isShop))
        }
        func money(_ h: Hit) -> Int { h.price ?? h.bid ?? Int.max }
        return out.sorted { a, b in
            switch order {
            case .risk: return (a.risk.level.rawValue, a.olderYear == nil ? 0 : 1, -a.has.count, money(a), a.id) < (b.risk.level.rawValue, b.olderYear == nil ? 0 : 1, -b.has.count, money(b), b.id)
            case .price: return (money(a), a.id) < (money(b), b.id)
            case .ending: return (a.ends ?? .distantFuture, money(a), a.id) < (b.ends ?? .distantFuture, money(b), b.id)
            }
        }
    }
    /// The item number in a Tradera address ("…/item/344/612345678/…"): the category comes first, the item last.
    static func traderaNumber(_ url: URL) -> Int? {
        guard url.host?.lowercased().hasSuffix("tradera.com") == true else { return nil }
        return url.pathComponents.filter { $0.count >= 6 && $0.allSatisfy(\.isNumber) }.last.flatMap(Int.init)
    }
}
