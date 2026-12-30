import Foundation

/// What an ad really costs him. Tradera's rules as its own help page gave them on 30 Dec 2026: the buyer's protection is
/// 2 kr and 5% of the price, at most 499 kr. Private sellers: from 200 kr on. A Swedish shop: his own choice, so not counted.
public struct Cost: Equatable, Sendable {
    public var price: Int
    public var fee: Int
    /// The cheapest freight; nil when the ad does not say it.
    public var freight: Int?
    /// It can be fetched, and no freight is offered.
    public var pickupOnly: Bool
    /// The ad's own page was read; until then nobody knows whether it names a freight.
    public var isRead = true
    public init(price: Int, fee: Int, freight: Int?, pickupOnly: Bool = false, isRead: Bool = true) { self.isRead = isRead; self.price = price; self.fee = fee; self.freight = freight; self.pickupOnly = pickupOnly }

    public static func fee(_ price: Int, shop: Bool) -> Int { shop || price < 200 ? 0 : min(499, 2 + Int((Double(price) * 0.05).rounded())) }
    public static func of(_ price: Int, shop: Bool, detail: ItemDetail?) -> Cost {
        let pickup = detail != nil && detail!.freight.isEmpty && detail!.pickup
        return Cost(price: price, fee: pickup ? 0 : fee(price, shop: shop), freight: pickup ? 0 : detail?.freight.min(), pickupOnly: pickup, isRead: detail != nil)
    }
    public var total: Int { price + fee + (freight ?? 0) }
    /// "About 4 270 kr with fee and freight".
    public var line: String {
        if pickupOnly { return "Pick-up only, no freight" }
        if freight == nil, !isRead { return fee > 0 ? "About \(Money.text(total)) with fee, before freight" : "Before freight" }
        guard let freight else { return fee > 0 ? "About \(Money.text(total)) with fee, freight not given" : "Freight not given" }
        return fee > 0 ? "About \(Money.text(total)) with fee and freight" : freight > 0 ? "\(Money.text(total)) with freight" : "Free freight"
    }
}

/// The most he should bid: a tenth under what it usually sells for, and never over his own limit with fee and freight.
public enum Bid {
    public static func most(usual: Usual?, limit: Int?, shop: Bool, detail: ItemDetail?) -> Int? {
        guard let usual, usual.price > 0 else { return nil }
        var most = Int(Double(usual.price) * 0.9)
        if let limit {
            // The highest bid that still fits with the fee and the freight.
            var fits = limit
            while fits > 0, Cost.of(fits, shop: shop, detail: detail).total > limit { fits -= max(1, (Cost.of(fits, shop: shop, detail: detail).total - limit) / 2) }
            most = min(most, fits)
        }
        return most < 1 ? nil : even(most)
    }
    /// A sum a person would name, never over the given one.
    public static func even(_ kr: Int) -> Int { let step = kr >= 1000 ? 50 : kr >= 200 ? 10 : 1; return kr / step * step }
}

/// Which sales are left out of the usual price, and why.
public enum LeftOut: Equatable, Sendable {
    case new, broken, extra, size, byHand
    public var reason: String {
        switch self { case .new: "New"; case .broken: "Broken"; case .extra: "An accessory"; case .size: "Another size"; case .byHand: "You took it out" }
    }
    private static let extras = ["fodral", "skal", "laddare", "kabel", "väska", "hölje", "skydd", "hållare", "adapter", "armband", "stativ", "tomkartong", "sleeve", "case", "cover", "charger", "cable", "strap", "holder", "stand", "protector"]
    private static let exact: Set<String> = ["skal", "case", "cover", "stand", "strap", "cable"]
    private static let along: Set<String> = ["med", "inkl", "inklusive", "och", "samt", "plus", "with", "incl", "including", "and"]
    private static let there: Set<String> = ["ingår", "medföljer", "följer", "included"]
    private static func isExtra(_ w: String) -> Bool { extras.contains { exact.contains($0) ? w == $0 || ($0 == "skal" && w.hasSuffix("skal") && w.count > 5) : w.hasSuffix($0) || w == $0 + "s" } }
    private static let joining = try! NSRegularExpression(pattern: "[+&,/]")
    private static let sizing = try! NSRegularExpression(pattern: #"(?<![\w.,])([0-9]{1,4})(?:[.,][0-9])?\s?(gb|tb|tum|inch(?:es)?|"|”|″|cm|mm)(?!\w)"#, options: .caseInsensitive)
    private static func words(_ s: String) -> [String] {
        // "+", "&" and a comma join things sold together.
        let t = s.precomposedStringWithCanonicalMapping.lowercased()
        return joining.stringByReplacingMatches(in: t, range: NSRange(t.startIndex..., in: t), withTemplate: " och ").split { !$0.isLetter && !$0.isNumber }.map(String.init)
    }
    /// "16 GB", "256gb", "13 tum", "13\"" as (number, unit).
    static func sizes(_ s: String) -> [String: Set<Int>] {
        var out: [String: Set<Int>] = [:]
        for m in sizing.matches(in: s, range: NSRange(s.startIndex..., in: s)) {
            guard let n = Range(m.range(at: 1), in: s).flatMap({ Int(s[$0]) }), let u = Range(m.range(at: 2), in: s) else { continue }
            let unit = s[u].lowercased()
            if unit == "tb" { out["gb", default: []].insert(n * 1000) } else { out[["gb", "cm", "mm"].contains(unit) ? unit : "tum", default: []].insert(n) }
        }
        return out
    }
    /// What a sale's name says, read once: the usual price is asked for with every redraw.
    private struct Name { var broken: Bool, extra: Bool, sizes: [String: Set<Int>] }
    private static let lock = NSLock()
    nonisolated(unsafe) private static var names: [String: Name] = [:]
    private static func name(_ s: SoldItem) -> Name {
        if let n = lock.withLock({ names[s.title] }) { return n }
        let t = words(s.title)
        var extra = false
        if let i = t.firstIndex(where: isExtra) { extra = !t[..<i].suffix(4).contains(where: along.contains) && !t[(i + 1)...].prefix(2).contains(where: there.contains) }
        var plain = s; plain.price = 1; plain.condition = ""
        let n = Name(broken: !Usual.counts(plain), extra: extra, sizes: sizes(s.title))
        lock.withLock { if names.count > 8000 { names = [:] }; names[s.title] = n }
        return n
    }
    /// The search words, read once for all sales.
    public struct Wanted {
        var anyExtra: Bool, sizes: [String: Set<Int>]
        public init(_ words: String) { let w = LeftOut.words(words); anyExtra = w.isEmpty || w.contains(where: LeftOut.isExtra); sizes = LeftOut.sizes(words) }
    }
    /// Why this sale does not count for these search words; nil = it counts.
    public static func reason(_ s: SoldItem, _ wanted: Wanted) -> LeftOut? {
        if s.condition == "New" { return .new }
        let n = name(s)
        if n.broken || s.price <= 0 { return .broken }
        if !wanted.anyExtra, n.extra { return .extra }
        for (unit, w) in wanted.sizes { if let other = n.sizes[unit], w.isDisjoint(with: other) { return .size } }
        return nil
    }
    public static func reason(_ s: SoldItem, words wanted: String) -> LeftOut? { reason(s, Wanted(wanted)) }
    public static func reason(_ s: SoldItem, for t: Thing, _ wanted: Wanted? = nil) -> LeftOut? {
        if t.salesOut.contains(s.id) { return .byHand }
        if t.salesIn.contains(s.id) { return nil }
        return reason(s, wanted ?? Wanted(Search.words(t)))
    }
}
public extension Usual {
    static func from(_ sold: [SoldItem], for t: Thing) -> Usual? { let w = LeftOut.Wanted(Search.words(t)); return middle(sold.filter { $0.price > 0 && LeftOut.reason($0, for: t, w) == nil }.map(\.price)) }
}
