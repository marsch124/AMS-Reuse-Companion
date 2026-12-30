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
    /// What he said about it.
    public var mark: Mark?
    /// Not there when he last looked.
    public var isNew = false
    /// It cost this much when he last looked.
    public var was: Int?
    /// With fee and freight; nil when the app cannot know them (other sites) or no fixed price is given.
    public var cost: Cost?
    /// The most he should bid; his own number when he chose one.
    public var bidMost: Int?
    /// What he has not answered yet about an ad from another site.
    public var questions: [Question] = []
    /// The whole text and all pictures, as far as they are known.
    public var about = ""
    public var pictures: [String] = []
    public var city = ""
    /// He follows it, but the search does not find it any more.
    public var isAway = false
    public var hasEnded = false
    public var isShop = false
    public var falseSite = false
    public var stand: Stand { mark?.stands ?? .none }
    public var isKept: Bool { mark?.follows ?? false }
    /// With questions open there is no risk to show yet, unless it is high already.
    public var isAsking: Bool { !questions.isEmpty && risk.level != .high }
}

/// What the last searches knew, for "New" and "was 8 500 kr".
public struct Before: Equatable, Sendable {
    /// The ads he has seen, with their fixed price then (0 = none).
    public var seen: [Int: Int]
    /// When he last looked.
    public var at: Date
    /// Tradera's whole answer fits on one page: an unknown ad really is a new one.
    public var whole: Bool
    public init(seen: [Int: Int], at: Date, whole: Bool) { self.seen = seen; self.at = at; self.whole = whole }
    /// New since he last looked. An ad that only moved up from a later page is not new: its start says so.
    public func isNew(_ l: Listing, _ d: ItemDetail?) -> Bool {
        guard seen[l.id] == nil else { return false }
        return d?.started.map { $0 > at } ?? whole
    }
    public func was(_ l: Listing) -> Int? { seen[l.id].flatMap { old in l.price.flatMap { $0 < old ? old : nil } } }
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
        lock.withLock { if faults.count > 6000 { faults = [:] }; faults[key] = .some(f) }
        return f
    }
    nonisolated(unsafe) private static var warnings: [String: [Alarm]] = [:]
    static func alarms(_ text: String) -> [Alarm] {
        if let a = lock.withLock({ warnings[text] }) { return a }
        let a = Alarm.found(text)
        lock.withLock { if warnings.count > 6000 { warnings = [:] }; warnings[text] = a }
        return a
    }
    static func wishes(_ w: [String], _ text: String) -> [String] {
        guard !w.isEmpty else { return [] }
        let key = w.joined(separator: "\u{2}") + "\u{1}" + text
        if let s = lock.withLock({ stars[key] }) { return s }
        let s = Search.fulfilled(w, by: text)
        lock.withLock { if stars.count > 6000 { stars = [:] }; stars[key] = s }
        return s
    }
}

public enum Results {
    public static func hits(thing: Thing, finds: [Find], listings: [Listing], ratings: [Int: SellerRecord], usual: Usual?, sites: ReuseData = ReuseData(), marks: [String: Mark] = [:], details: [Int: ItemDetail] = [:], before: Before? = nil, hidden: Bool = false, order: HitOrder, readingSold: Bool = false, readingRatings: Bool = false, now: Date = Date()) -> [Hit] {
        let wishes = Search.wishes(thing)
        func older(_ title: String) -> Int? {
            guard let from = thing.yearFrom, let y = Search.year(in: title), y < from else { return nil }
            return y
        }
        func compared(_ p: Int?) -> String? { p.flatMap { p in usual.map { Usual.compared(p, to: $0.price) } } }
        var out = finds.map { f -> Hit in
            let fault = Read.fault(f.title, f.text), fake = sites.falseSite(link: f.link, site: f.site), shop = f.knownSeller == .shop
            var h = Hit(id: "find-" + f.id, source: .find(f.id), siteID: f.site, title: f.title.trimmed.isEmpty ? "Ad without a name" : f.title.trimmed, price: f.price, bid: nil, bids: 0, ends: nil,
                compared: fault == nil ? compared(f.price) : nil, seller: "", link: f.link, picture: nil,
                risk: Risk.of(.init(price: f.price, usual: usual?.price, newPrice: thing.newPrice, seller: f.knownSeller, pay: f.payment, canMeet: f.meets, shop: shop && !f.isKnownShop ? f.shop : nil, alarms: Read.alarms(f.title + "\n" + f.text), fault: fault, falseSite: fake)),
                has: Read.wishes(wishes, f.title + "\n" + f.text), olderYear: older(f.title), fault: fault, checking: readingSold && f.price != nil)
            h.questions = f.questions; h.about = f.text; h.isShop = shop; h.falseSite = fake != nil
            h.mark = marks[h.id]
            return h
        }
        // An ad he added by hand that Tradera also finds shows once: his own.
        let known = Set(finds.compactMap { f in Web.url(f.link).flatMap { traderaNumber($0) } })
        out += listings.filter { !known.contains($0.id) && ($0.ends ?? .distantFuture) > now && details[$0.id]?.ended != true }.map { l -> Hit in
            let d = details[l.id], about = (d?.about).flatMap { $0.isEmpty ? nil : $0 } ?? l.about
            let r = ratings[l.sellerID], fault = Read.fault(l.title, about)
            let words = [l.sellerName, l.rating.map(Risk.rating)].compactMap { $0 }.filter { !$0.isEmpty }
            var h = Hit(id: "tradera-\(l.id)", source: .tradera(l.id), siteID: Site.tradera.id, title: l.title, price: l.price, bid: l.bid, bids: l.bids, ends: l.ends,
                       compared: fault == nil ? compared(l.price) : nil, seller: words.joined(separator: ", "), link: l.link, picture: l.picture,
                       risk: Risk.of(.init(price: l.price, usual: usual?.price, newPrice: thing.newPrice, isAuction: l.bid != nil, seller: l.isShop ? .shop : .unknown, rating: l.rating, good: r?.good, bad: r?.bad, recordKnown: r != nil, alarms: Read.alarms(l.title + "\n" + about), fault: fault)),
                       has: Read.wishes(wishes, l.title + "\n" + about), olderYear: older(l.title), fault: fault,
                       checking: (readingSold && l.price != nil) || (readingRatings && r == nil))
            h.mark = marks[h.id]; h.about = about; h.city = d?.city ?? ""; h.isShop = l.isShop
            let large = d?.pictures ?? [], some = l.pictures ?? []
            h.pictures = !large.isEmpty ? large : !some.isEmpty ? some : [l.picture].compactMap { $0 }
            if let p = l.price { h.cost = Cost.of(p, shop: l.isShop, detail: d) }
            if l.bid != nil { h.bidMost = h.mark?.bidMost ?? Bid.most(usual: fault == nil ? usual : nil, limit: thing.interval.to, shop: l.isShop, detail: d) }
            if let before { h.isNew = before.isNew(l, d); h.was = before.was(l) }
            return h
        }
        // Ads he follows that the search does not find any more: as they were when he kept them.
        let there = Set(out.map(\.id))
        out += marks.values.filter { $0.follows && $0.ad.hasPrefix("tradera-") && !there.contains($0.ad) }.compactMap { m -> Hit? in
            guard let n = Int(m.ad.dropFirst(8)), !known.contains(n) else { return nil }
            let fault = Read.fault(m.title, details[n]?.about ?? ""), over = details[n]?.ended == true || listings.contains { $0.id == n && ($0.ends ?? .distantFuture) <= now }
            var h = Hit(id: m.ad, source: .tradera(n), siteID: Site.tradera.id, title: m.title, price: m.price, bid: nil, bids: 0, ends: nil, compared: fault == nil ? compared(m.price) : nil, seller: m.seller, link: m.link,
                        picture: m.picture.isEmpty ? nil : m.picture, risk: Risk.of(.init(price: m.price, usual: usual?.price, newPrice: thing.newPrice, recordKnown: false, alarms: Read.alarms(m.title + "\n" + (details[n]?.about ?? "")), fault: fault)).atLeast(m.risk), has: Read.wishes(wishes, m.title), olderYear: older(m.title), fault: fault)
            h.mark = m; h.isAway = true; h.hasEnded = over; h.about = details[n]?.about ?? ""; h.city = details[n]?.city ?? ""
            h.pictures = details[n]?.pictures ?? [h.picture].compactMap { $0 }
            return h
        }
        out = out.filter { ($0.mark?.hidden ?? false) == hidden }
        func money(_ h: Hit) -> Int { h.price ?? h.bid ?? Int.max }
        /// A fixed price first, then bids (they still rise), then ads without a price.
        func kind(_ h: Hit) -> Int { h.price != nil ? 0 : h.bid != nil ? 1 : 2 }
        func last(_ h: Hit) -> Int { h.fault == nil ? 0 : 1 }
        /// What he follows stands on top, then what waits for his answers, and what is gone at the foot.
        func place(_ h: Hit) -> Int { h.stand == .gone || h.hasEnded ? 3 : h.isKept ? 0 : h.isAsking ? 1 : 2 }
        return out.sorted { a, b in
            if place(a) != place(b) { return place(a) < place(b) }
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
