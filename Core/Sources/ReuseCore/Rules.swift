import Foundation

// The rules: which words are searched, what a thing usually sells for, and how risky an ad looks — always with the
// reasons. An estimate for a person to judge by, never a verdict.

public enum Search {
    /// The words sent to a site: the model when there is one, else the first words of the description.
    public static func words(_ t: Thing) -> String {
        let source = t.model.trimmed.isEmpty ? t.describe : t.model
        let parts = source.split { $0.isWhitespace || ",;:()\"“”".contains($0) }.map(String.init)
        return parts.prefix(t.model.trimmed.isEmpty ? 4 : 8).joined(separator: " ")
    }
    /// His wishes, one by one.
    public static func wishes(_ t: Thing) -> [String] {
        t.other.split { $0 == "," || $0 == ";" || $0.isNewline }.map { String($0).trimmed }.filter { !$0.isEmpty }
    }
    /// The wishes an ad's own words fulfil ("16GB" counts as "16 GB").
    public static func fulfilled(_ wishes: [String], by text: String) -> [String] {
        let hay = squeezed(text)
        return wishes.filter { w in let n = squeezed(w); return !n.isEmpty && hay.contains(n) }
    }
    private static func squeezed(_ s: String) -> String {
        s.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: Locale(identifier: "sv_SE")).filter { $0.isLetter || $0.isNumber }
    }
    /// The newest year named in a title, when it reads as a year of making (1950 to next year).
    public static func year(in title: String, thisYear: Int = Calendar.current.component(.year, from: Date())) -> Int? {
        title.split { !$0.isNumber }.compactMap { $0.count == 4 ? Int($0) : nil }.filter { (1950...(thisYear + 1)).contains($0) }.max()
    }
}

/// What a thing usually sells for: the middle one of the prices comparable things sold for.
public struct Usual: Equatable, Sendable {
    /// Fewer sales than this say too little.
    public static let least = 5
    public var price: Int
    public var sales: Int
    public init(price: Int, sales: Int) { self.price = price; self.sales = sales }

    /// Sold for parts or broken: these would pull the usual price down.
    private static let broken = ["defekt", "trasig", "reservdel", "for delar", "sprucken", "icloud-last", "icloudlast", "endast lada", "tom kartong", "broken", "for parts"]
    public static func counts(_ s: SoldItem) -> Bool {
        guard s.price > 0, s.condition != "New" else { return false }
        let t = s.title.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: nil)
        return !broken.contains { t.contains($0) }
    }
    public static func from(_ sold: [SoldItem]) -> Usual? {
        let prices = sold.filter(counts).map(\.price).sorted()
        guard prices.count >= least else { return nil }
        let m = prices.count / 2
        return Usual(price: prices.count % 2 == 1 ? prices[m] : (prices[m - 1] + prices[m]) / 2, sales: prices.count)
    }

    /// "10% under usual", "8% over usual", "the usual price".
    public static func compared(_ price: Int, to usual: Int) -> String {
        guard usual > 0 else { return "" }
        let p = Int((Double(price - usual) / Double(usual) * 100).rounded())
        return p == 0 ? "The usual price" : p < 0 ? "\(-p)% under usual" : "\(p)% over usual"
    }
}

/// How risky an ad looks, with the reasons in plain words.
public struct Risk: Equatable, Sendable {
    public enum Level: Int, Comparable, CaseIterable, Sendable {
        case low, some, high
        public static func < (a: Level, b: Level) -> Bool { a.rawValue < b.rawValue }
        public var title: String { self == .low ? "Low risk" : self == .some ? "Some risk" : "High risk" }
    }
    public var level: Level
    /// The one that weighs most first.
    public var reasons: [String]

    /// What is known about one ad. Leave out what is not known: it is never guessed.
    public struct Facts: Equatable, Sendable {
        /// A fixed price; nil for an auction that is still running (its bid says nothing yet).
        public var price: Int?
        public var usual: Int?
        public var seller: SellerKind
        /// 1 to 5; nil = none.
        public var rating: Double?
        /// How many ratings the seller got in the last 12 months; nil = not known.
        public var good: Int?
        public var bad: Int?
        public var wantsPaymentFirst = false
        public var canMeet = false
        public init(price: Int? = nil, usual: Int? = nil, seller: SellerKind = .unknown, rating: Double? = nil, good: Int? = nil, bad: Int? = nil, wantsPaymentFirst: Bool = false, canMeet: Bool = false) {
            self.price = price; self.usual = usual; self.seller = seller; self.rating = rating; self.good = good; self.bad = bad
            self.wantsPaymentFirst = wantsPaymentFirst; self.canMeet = canMeet
        }
    }

    public static func of(_ f: Facts) -> Risk {
        var found: [(weight: Int, text: String)] = []
        if let p = f.price, let u = f.usual, u > 0 {
            let share = Double(p) / Double(u)
            if share < 0.55 { found.append((3, "Far under the usual price")) }
            else if share < 0.75 { found.append((1, "Well under the usual price")) }
        }
        if f.wantsPaymentFirst, f.seller != .shop { found.append((3, "Wants payment first")) }
        let good = f.good ?? 0, bad = f.bad ?? 0, total = good + bad
        if bad >= 2, total > 0, Double(bad) / Double(total) > 0.05 { found.append((2, "\(bad) bad ratings this year")) }
        var trusted: String?
        switch f.seller {
        case .shop: trusted = "A shop, not a private seller"
        case .new: found.append((2, "The seller is new on the site"))
        case .rated: trusted = "Good ratings"
        case .unknown:
            if let r = f.rating, r > 0, r < 4 { found.append((2, "Low seller rating")) }
            else if total >= 10 { trusted = "\(good) good ratings this year" }
            else if total > 0 || (f.rating ?? 0) > 0 { found.append((1, "Few ratings so far")) }
            else { found.append((1, "No seller rating")) }
        }
        var sum = found.reduce(0) { $0 + $1.weight }
        // Seeing the thing before paying takes one step off, but never hides a price that is far too good.
        if f.canMeet, sum > 0, sum < 3 { sum -= 1 }
        var reasons = found.sorted { $0.weight > $1.weight }.map(\.text)
        if let trusted { reasons.append(trusted) }
        if f.canMeet { reasons.append("You can meet and test it") }
        return Risk(level: sum >= 3 ? .high : sum >= 1 ? .some : .low, reasons: reasons)
    }
}

/// Reads an ad he copied: its address, its price, its first line.
public enum AdText {
    public struct Read: Equatable, Sendable {
        public var link: String?; public var price: Int?; public var title: String?
        public init(link: String? = nil, price: Int? = nil, title: String? = nil) { self.link = link; self.price = price; self.title = title }
    }
    public static func read(_ text: String) -> Read {
        var out = Read()
        var rest = text
        if let r = text.range(of: #"https?://[^\s<>"“”]+"#, options: .regularExpression) {
            let link = String(text[r]).trimmingCharacters(in: CharacterSet(charactersIn: ".,;)]"))
            if Web.url(link) != nil { out.link = link; rest.removeSubrange(r) }
        }
        out.price = price(in: rest)
        out.title = rest.split(whereSeparator: \.isNewline).map { String($0).trimmed }
            .first { $0.contains(where: \.isLetter) && price(in: $0) == nil }
            .map { String($0.prefix(120)) }
        return out
    }
    /// "7 900 kr", "7.900:-", "SEK 7900". Only a number that says it is money.
    static func price(in text: String) -> Int? {
        let number = #"(\d{1,3}(?:[ .\u00A0\u202F]\d{3})+|\d{1,9})"#
        for pattern in [number + #"\s?(?:kr\b|:-|sek\b)"#, #"(?:sek|kr)\s?"# + number] {
            guard let re = try? NSRegularExpression(pattern: pattern, options: .caseInsensitive),
                  let m = re.firstMatch(in: text, range: NSRange(text.startIndex..., in: text)), let r = Range(m.range(at: 1), in: text) else { continue }
            if let v = Int(text[r].filter(\.isNumber)), v > 0 { return v }
        }
        return nil
    }
}
