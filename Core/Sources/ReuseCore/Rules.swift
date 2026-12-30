import Foundation

// The rules: which words are searched, what a thing usually sells for, and how risky an ad looks — always with the
// reasons. An estimate for a person to judge by, never a verdict.

public enum Search {
    /// His wishes, one by one.
    public static func wishes(_ t: Thing) -> [String] {
        t.other.split { $0 == "," || $0 == ";" || $0.isNewline }.map { String($0).trimmed }.filter { !$0.isEmpty }
    }
    /// The wishes an ad's own words fulfil ("16GB" counts as "16 GB"). A star is only given when the ad says it plainly:
    /// whole words, next to each other, and not "utan", "ingen" or "saknas" beside them. Better a star missed than a wrong one.
    public static func fulfilled(_ wishes: [String], by text: String) -> [String] {
        let sentences = text.replacingOccurrences(of: #"[.!?]\s+|[\n\r;]+"#, with: "\n", options: .regularExpression).split(separator: "\n").map { tokens(String($0)) }
        return wishes.filter { wish in
            let want = tokens(wish)
            return !want.isEmpty && sentences.contains { says(want, in: $0) }
        }
    }
    private static func says(_ want: [String], in ad: [String]) -> Bool {
        let whole = want.joined()
        for i in ad.indices {
            // As he wrote it, however it is spaced: "16 GB", "16GB".
            var joined = "", end = i
            while end < ad.count, joined.count < whole.count { joined += ad[end]; end += 1 }
            if holds(joined, whole, atStart: end > i + 1), !denied(ad, i..<end) { return true }
            // Common English words as Swedish ads write them, next to each other.
            let last = i + want.count
            guard last <= ad.count, want.contains(where: { swedish[$0] != nil || swedishStarts[$0] != nil }) else { continue }
            let near = ad[i..<last]
            if want.allSatisfy({ w in near.contains { holds($0, w) || (swedish[w] ?? []).contains($0) || (swedishStarts[w] ?? []).contains(where: $0.hasPrefix) } }), !denied(ad, i..<last) { return true }
        }
        return false
    }
    /// The same word, or a long word at the start or (six letters and more) inside a joined one: "originalladdare".
    private static func holds(_ word: String, _ wanted: String, atStart: Bool = false) -> Bool {
        if word == wanted { return true }
        guard wanted.count >= 5, let r = word.range(of: wanted), (wanted.count >= 6 && !atStart) || r.lowerBound == word.startIndex else { return false }
        // "M3 Pro 1" is not in "M3 Pro 14".
        let before = r.lowerBound > word.startIndex ? word[word.index(before: r.lowerBound)] : " ", after = r.upperBound < word.endIndex ? word[r.upperBound] : " "
        return !(before.isNumber && wanted.first!.isNumber) && !(after.isNumber && wanted.last!.isNumber)
    }
    private static func denied(_ ad: [String], _ at: Range<Int>) -> Bool {
        ad[max(0, at.lowerBound - 3)..<at.lowerBound].contains(where: ["utan", "ingen", "inget", "inga", "ej", "inte", "saknar", "saknas", "no", "not", "without"].contains)
            || ad[at.upperBound..<min(ad.count, at.upperBound + 3)].contains(where: ["saknas", "ej", "inte", "missing", "broken"].contains)
            // "Skärmen är sprucken", "trasig skärm": there, but no good.
            || ad[max(0, at.lowerBound - 2)..<min(ad.count, at.upperBound + 3)].contains { w in ["sprucken", "sprucket", "trasig", "dalig", "defekt"].contains(where: w.hasPrefix) }
    }
    private static func tokens(_ s: String) -> [String] {
        s.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: Locale(identifier: "sv_SE")).lowercased().split { !$0.isLetter && !$0.isNumber }.map(String.init)
    }
    /// Short words count only as they stand, longer ones also with an ending. Written without dots and rings, as `tokens` gives them.
    private static let swedish: [String: [String]] = ["wood": ["tra", "massivtra"], "oak": ["ek", "ektra", "massivek"], "blue": ["bla", "blatt", "blaa"], "green": ["gron", "gront", "grona"], "black": ["svart", "svarta"]]
    private static let swedishStarts: [String: [String]] = [
        "swedish": ["svensk"], "keyboard": ["tangentbord"], "charger": ["laddare", "originalladdare"], "receipt": ["kvitto", "originalkvitto"], "warranty": ["garanti"],
        "box": ["kartong", "originalkartong"], "case": ["fodral", "vaska"], "leather": ["lader", "skinn"], "wireless": ["tradlos"], "battery": ["batteri"], "screen": ["skarm"],
        "unused": ["oanvand"], "complete": ["komplett"], "manual": ["bruksanvisning"],
    ]
    /// The newest year named in a title, when it reads as a year of making (1950 to next year).
    public static func year(in title: String, thisYear: Int = Calendar.current.component(.year, from: Date())) -> Int? {
        // "2000D" is a model and "1980-tal" a decade: only four digits that stand alone count.
        guard let re = try? NSRegularExpression(pattern: #"(?<!\w)(?<![^\W\d]-)\d{4}(?!\w|-tal)"#) else { return nil }
        return re.matches(in: title, range: NSRange(title.startIndex..., in: title)).compactMap { Range($0.range, in: title).flatMap { Int(title[$0]) } }
            .filter { (1950...(thisYear + 1)).contains($0) }.max()
    }
}

/// What a thing usually sells for: the middle one of the prices comparable things sold for.
public struct Usual: Equatable, Sendable {
    /// Fewer sales than this say too little.
    public static let least = 5
    public var price: Int
    public var sales: Int
    /// The middle half of the sales lies between these two.
    public var low: Int, high: Int
    public init(price: Int, sales: Int, low: Int? = nil, high: Int? = nil) { self.price = price; self.sales = sales; self.low = low ?? price; self.high = high ?? price }

    /// Sold for parts or broken: these would pull the usual price down.
    private static let broken = ["defekt", "trasig", "reservdel", "for delar", "sprucken", "icloud-last", "icloudlast", "endast lada", "tom kartong", "broken", "for parts"]
    public static func counts(_ s: SoldItem) -> Bool {
        guard s.price > 0, s.condition != "New" else { return false }
        let t = s.title.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: nil)
        return !broken.contains { t.contains($0) } && Fault.found(title: s.title) == nil
    }
    public static func from(_ sold: [SoldItem]) -> Usual? {
        middle(sold.filter(counts).map(\.price))
    }
    static func middle(_ all: [Int]) -> Usual? {
        let prices = all.sorted()
        guard prices.count >= least else { return nil }
        let m = prices.count / 2
        return Usual(price: prices.count % 2 == 1 ? prices[m] : (prices[m - 1] + prices[m]) / 2, sales: prices.count, low: prices[prices.count / 4], high: prices[prices.count - 1 - prices.count / 4])
    }

    /// "10% under usual", "8% over usual", "the usual price".
    public static func compared(_ price: Int, to usual: Int) -> String {
        guard usual > 0 else { return "" }
        let p = Int((Double(price - usual) / Double(usual) * 100).rounded())
        return p == 0 ? "The usual price" : p < 0 ? "\(-p)% under usual" : "\(p)% over usual"
    }
}

/// What an ad itself says is wrong with the thing. Only plain words count, and never beside "inte", "inga" or "utan".
public enum Fault: String, Equatable, Sendable {
    case broken, locked
    public var reason: String { self == .broken ? "The ad says broken" : "The ad says locked" }

    private static let no: Set<String> = ["utan", "ingen", "inget", "inga", "ej", "inte", "aldrig", "varken", "no", "not", "without", "never", "non"]
    /// Shop talk about what might happen, or about repairs, when it stands before the word: not about this thing.
    private static let ifs: Set<String> = ["om", "ifall", "vid", "byter", "byt", "byts", "bytt", "laga", "lagar", "reparera", "reparerar", "lämna", "köper", "ersätter", "ersätt", "if", "repair", "replace"]
    private static let packing = ["kartong", "förpackning", "emballage", "ask", "box", "packaging"]
    private static let doors = ["dörr", "skåp", "låda", "lucka", "door", "drawer"]
    private static let makers: Set<String> = ["icloud", "apple", "google", "samsung", "telia", "telenor", "tele2", "operatör", "operatören", "operatörs", "sim", "carrier"]
    public static func found(title: String, about: String = "") -> Fault? {
        if let f = read(words(title), isTitle: true) { return f }
        for sentence in about.replacingOccurrences(of: #"[.!?]\s+|[\n\r;]+"#, with: "\n", options: .regularExpression).split(separator: "\n") {
            if let f = read(words(String(sentence)), isTitle: false) { return f }
        }
        return nil
    }
    private static func read(_ t: [String], isTitle: Bool) -> Fault? {
        for (i, w) in t.enumerated() {
            let before = t[max(0, i - 6)..<i], next = t[safe: i + 1] ?? ""
            if !isTitle, before.indices.contains(where: { ifs.contains(t[$0]) && !(t[$0] == "om" && $0 > 0 && t[$0 - 1] == "aning") }) { continue }
            if dead(t, i) { return .broken }
            guard !denied(t, i), !packing.contains(where: next.hasPrefix) else { continue }
            if isLocked(w), !doors.contains(where: next.hasPrefix), isTitle || !["låst", "låsta", "locked"].contains(w) || t[max(0, i - 3)..<min(t.count, i + 5)].contains(where: makers.contains) { return .locked }
            // A fabric; and another thing that broke: "säljes då min tv gick sönder".
            if w.hasPrefix("krossa"), ["sammet", "is"].contains(next) { continue }
            if w == "sönder", i > 0, ["gick", "gått"].contains(t[i - 1]), t[max(0, i - 5)..<i].contains(where: ["min", "gamla", "förra"].contains) { continue }
            // A cracked screen protector is not a cracked screen.
            if broken(w), !t[max(0, i - 4)..<i].contains(where: { $0.contains("skydd") }) { return .broken }
            guard isTitle else { continue }
            let parts = w.hasPrefix("reservdel") && i > 0 && ["till", "som", "för"].contains(t[i - 1])
            if w.hasPrefix("skadad") || parts || (w == "för" && next == "delar") || (w == "for" && next == "parts") { return .broken }
        }
        return nil
    }
    /// "Låst", "telialåst", "icloudlåst"; not "upplåst", "operatörsolåst", "handblåst".
    private static func isLocked(_ w: String) -> Bool {
        if w == "locked" { return true }
        let word = w.hasSuffix("låsta") ? String(w.dropLast()) : w
        guard word.hasSuffix("låst") else { return false }
        return !["blåst", "olåst", "upplåst", "avlåst", "inlåst", "fastlåst"].contains(where: word.hasSuffix)
    }
    private static func broken(_ w: String) -> Bool { ["defekt", "trasig", "sprucke", "sprucki", "spräckt", "krossad", "krossat", "vattenskad"].contains(where: w.hasPrefix) || ["sönder", "spricka", "sprickan", "sprickor"].contains(w) || w == "broken" || w == "faulty" }
    /// "Fungerar ej", "startar inte", "not working"; not "fungerar ej med iPad".
    private static func dead(_ t: [String], _ i: Int) -> Bool {
        let not = ["ej", "inte"], small = ["tyvärr", "just", "nu", "dock", "längre", "numera"]
        var end = i
        if ["fungerar", "funkar", "startar"].contains(t[i]) {
            if not.contains(t[safe: i + 1] ?? "") { end = i + 1 } else if small.contains(t[safe: i + 1] ?? ""), not.contains(t[safe: i + 2] ?? "") { end = i + 2 } else { return false }
        } else if t[i] == "not", t[safe: i + 1] == "working" { end = i + 1 }
        // "Går inte att starta"
        else if t[i] == "går", not.contains(t[safe: i + 1] ?? ""), t[safe: i + 2] == "att", ["starta", "ladda", "använda"].contains(t[safe: i + 3] ?? ""), !["ner", "ned", "upp", "hem"].contains(t[safe: i + 4] ?? "") { end = i + 3 }
        else { return false }
        return !["med", "till", "ihop", "tillsammans", "for", "with"].contains(t[safe: end + 1] ?? "")
    }
    private static func denied(_ t: [String], _ i: Int) -> Bool { t[max(0, i - 4)..<i].contains(where: no.contains) }
    private static func words(_ s: String) -> [String] { s.precomposedStringWithCanonicalMapping.lowercased().split { !$0.isLetter && !$0.isNumber }.map(String.init) }
}
private extension Array { subscript(safe i: Int) -> Element? { indices.contains(i) ? self[i] : nil } }

/// An address that is not the site's. `pretends`: it carries the site's name ("blocket-betalning.com").
public struct FalseSite: Equatable, Sendable {
    public var name: String, pretends: Bool
    public init(_ name: String, pretends: Bool) { self.name = name; self.pretends = pretends }
}

/// How risky an ad looks, with the reasons in plain words.
public struct Risk: Equatable, Sendable {
    public enum Level: Int, Comparable, CaseIterable, Sendable {
        case low, some, high
        public static func < (a: Level, b: Level) -> Bool { a.rawValue < b.rawValue }
        public var title: String { self == .low ? "Low risk" : self == .some ? "Some risk" : "High risk" }
    }
    public var level: Level
    /// What raises it, the heaviest first; what is not known; what speaks for the ad.
    public var raised: [String], unknown: [String], lowered: [String]
    /// What to do now, one sentence each.
    public var advice: [String]
    /// All reasons, the one that weighs most first.
    public var reasons: [String] { raised + unknown + lowered }
    /// Never lower than it was when more was known about the ad.
    func atLeast(_ then: Int?) -> Risk {
        guard let then = then.flatMap(Level.init(rawValue:)), then > level else { return self }
        var r = self
        r.level = then; r.raised.insert("It was \(then.title.lowercased()) when you saw it", at: 0)
        return r
    }

    /// What is known about one ad. Leave out what is not known: it is never guessed.
    public struct Facts: Equatable, Sendable {
        /// A fixed price; nil for an auction that is still running (its bid says nothing yet).
        public var price: Int?
        public var usual: Int?
        /// What the thing costs new: a rough check when no usual price is known.
        public var newPrice: Int?
        public var isAuction = false
        public var seller: SellerKind
        /// 1 to 5; nil = none.
        public var rating: Double?
        /// How many ratings the seller got in the last 12 months; nil = not known.
        public var good: Int?
        public var bad: Int?
        /// False when Tradera's record of the seller could not be read.
        public var recordKnown = true
        /// How he would pay; nil = not asked here (Tradera's own ads).
        public var pay: Payment?
        /// He can see it first; nil = not known.
        public var canMeet: Bool?
        /// What a shop shows; nil = a shop that needs no check (Tradera's have ratings, mResell is known by its address).
        public var shop: ShopCheck?
        /// Words in the ad that often go with fraud.
        public var alarms: [Alarm] = []
        public var fault: Fault?
        /// The address is not the site's.
        public var falseSite: FalseSite?
        public init(price: Int? = nil, usual: Int? = nil, newPrice: Int? = nil, isAuction: Bool = false, seller: SellerKind = .unknown, rating: Double? = nil, good: Int? = nil, bad: Int? = nil, recordKnown: Bool = true,
                    pay: Payment? = nil, canMeet: Bool? = nil, shop: ShopCheck? = nil, alarms: [Alarm] = [], fault: Fault? = nil, falseSite: FalseSite? = nil) {
            self.price = price; self.usual = usual; self.newPrice = newPrice; self.isAuction = isAuction; self.seller = seller; self.rating = rating; self.good = good; self.bad = bad; self.recordKnown = recordKnown
            self.pay = pay; self.canMeet = canMeet; self.shop = shop; self.alarms = alarms; self.fault = fault; self.falseSite = falseSite
        }
    }

    /// Up to this much a loss is small: such an ad is at most "some risk".
    public static let smallSum = 500

    /// "4,9 of 5".
    public static func rating(_ r: Double) -> String { r.formatted(.number.precision(.fractionLength(1)).locale(Locale(identifier: "sv_SE"))) + " of 5" }

    public static func of(_ f: Facts) -> Risk {
        var up: [(weight: Int, text: String)] = [], open: [(weight: Int, text: String)] = [], good: [String] = [], todo: [String] = []
        // The address
        if let s = f.falseSite?.name { up.append((f.falseSite!.pretends ? 4 : 1, "This address is not \(s)’s")); todo.append("Do not type anything on that page. Search for the ad on \(s) itself.") }
        // The price. Never green without one that was compared.
        if let fault = f.fault { up.append((1, fault.reason)); todo.append(fault == .broken ? "Ask what is broken and what a repair costs." : "Do not buy it before the seller has unlocked it in front of you.") }
        else if f.isAuction, f.price == nil { open.append((0, "The final price is not known yet")); todo.append("Decide your highest price before you bid.") }
        else if f.price == nil { open.append((0, "No price is given")) }
        else if let p = f.price, let u = f.usual, u > 0 {
            let share = Double(p) / Double(u)
            if share < 0.55 { up.append((3, "Far under the usual price")) }
            else if share < 0.75 { up.append((1, "Well under the usual price")) }
            else if share < 0.9 { good.append("A little under the usual price") }
            else if share <= 1.1 { good.append("Near the usual price") }
            if share < 0.75 { todo.append("Ask why it is so cheap, and for a new photo with today’s date on a note.") }
        } else if let p = f.price {
            if let n = f.newPrice, n > 0, Double(p) / Double(n) < 0.3 { up.append((2, "Far under the price when new")); todo.append("Ask why it is so cheap, and for a new photo with today’s date on a note.") }
            open.append((0, "Price not compared"))
        }
        // What the ad says. "Swish first" is counted once, by his own answer or by the ad's words.
        let first = f.pay == .first && f.seller != .shop
        for a in f.alarms where !(first && a.kind == .payFirst) { up.append((a.weight, a.reason)) }
        if let a = f.alarms.first { todo.append(a.kind == .payFirst ? "Do not pay first, also when the seller asks nicely." : a.kind == .oddMoney ? "Never pay that way, and never use BankID for a seller." : "Write and pay only on the site itself.") }
        // The payment
        switch f.seller == .shop ? nil : f.pay {
        case .first: up.append((3, "Wants Swish first")); todo.append("Do not pay first. See it before you pay, or pay through the site’s own protection.")
        case .open, .unsaid: open.append((0, "How you pay is not said yet")); todo.append("Ask how you pay.")
        case .protected: good.append("Paid through the site’s protection")
        case .meet: good.append("You pay when you meet")
        case nil: break
        }
        // The seller
        let plus = f.good ?? 0, minus = f.bad ?? 0, total = plus + minus
        let record = minus > 0 ? "\(plus) good, \(minus) bad ratings this year" : "\(plus) good ratings this year"
        switch f.seller {
        case .shop:
            if minus > 0, plus == 0 { up.append((3, "Only bad ratings this year")) }
            else if minus >= 2, Double(minus) / Double(total) > 0.05 { up.append((2, record)) }
            else if let shop = f.shop {
                if shop.card == false { up.append((3, "The shop takes no card or invoice")) }
                if shop.number == false { up.append((2, "The shop shows no company number")) }
                if shop.address == false { up.append((1, "The shop shows no address")) }
                if [shop.number, shop.address, shop.card].contains(nil) { open.append((1, "Shop not checked")); todo.append("Look for its company number and address, and pay by card or invoice only.") }
                else if shop == ShopCheck(number: true, address: true, card: true) { good.append("The shop shows who it is, and takes card or invoice") }
            }
            else { good.append("A shop, not a private seller") }
        case .new: up.append((2, "The seller is new on the site"))
        case .rated: good.append("Good ratings")
        case .unrated: open.append((1, "No seller rating"))
        case .unknown:
            let rating = f.rating ?? 0
            if minus > 0, plus == 0 { up.append((3, "Only bad ratings this year")) }
            else if minus >= 2, Double(minus) / Double(total) > 0.05 { up.append((2, record)) }
            else if f.recordKnown, total >= 10 { good.append(record) }
            else if rating > 0, rating < 4 { up.append((2, "Low seller rating")) }
            // An average without a number of ratings is no proof: three friends can give it.
            else if !f.recordKnown { open.append((1, "The seller’s ratings could not be read")) }
            else if total > 0 || rating > 0 { open.append((1, "Few ratings so far")) }
            else { open.append((1, f.pay == nil ? "No seller rating" : "You have not said who sells it")) }
        }
        let sellerUnsure = f.seller == .new || f.seller == .unrated || (f.seller == .unknown && good.isEmpty) || up.contains { $0.text == record || $0.text.hasSuffix("ratings this year") }
        if sellerUnsure, todo.count < 3 { todo.append("Look at the seller’s page: how long they have been there and what others wrote.") }
        // Together. Seeing the thing before paying takes one step off.
        var sum = (up + open).reduce(0) { $0 + $1.weight }
        if f.canMeet == true { good.append("You can meet and test it") } else if f.canMeet == false, f.seller != .shop { open.append((0, "You cannot see it first")) }
        if f.canMeet == true || f.pay == .protected, sum > 0, sum < 3 { sum -= 1 }
        var level: Level = sum >= 3 ? .high : sum >= 1 ? .some : .low
        // A price nobody compared, or a thing with a fault, is never green.
        if level == .low, f.fault != nil || f.price == nil || (f.usual ?? 0) <= 0 { level = .some }
        // Nor is one as long as nobody knows how it is paid or who the shop is.
        if level == .low, f.seller == .shop ? f.shop.map { [$0.number, $0.address, $0.card].contains(nil) } ?? false : f.pay == .open || f.pay == .unsaid { level = .some }
        // A small sum, or paying only when it stands before him: never red. A false address stays red.
        let worth = f.usual ?? f.newPrice, small = (f.price ?? .max) <= smallSum && (worth ?? .max) <= smallSum
        if level == .high, f.falseSite?.pretends != true {
            if small { level = .some; good.append("A small sum") }
            else if f.canMeet == true, f.pay != .first, !f.alarms.contains(where: { $0.weight >= 3 }) { level = .some }
        }
        if f.canMeet == true, f.pay != .first { todo.append("Test it when you meet, and pay only then.") }
        if todo.isEmpty { todo.append("Read the whole ad once more before you pay.") }
        return Risk(level: level, raised: up.sorted { $0.weight > $1.weight }.map(\.text), unknown: open.sorted { $0.weight > $1.weight }.map(\.text), lowered: good, advice: todo)
    }
}

/// Reads an ad he copied: its address, its price, its first line.
public enum AdText {
    public struct Read: Equatable, Sendable {
        public var link: String?; public var price: Int?; public var title: String?
        /// The whole ad, when more than its name was copied.
        public var text: String?
        public init(link: String? = nil, price: Int? = nil, title: String? = nil, text: String? = nil) { self.link = link; self.price = price; self.title = title; self.text = text }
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
        let whole = rest.trimmed
        if whole.count > (out.title?.count ?? 0) + 25 { out.text = String(whole.prefix(20_000)) }
        return out
    }
    /// Words before a sum that is not what he pays, and words before one that is. The last of them before the sum decides.
    private static let other = #"\b(nypris(et)?( är)?( nu)?|ny pris|pris(et)? (som )?nytt|rek\.? ?pris|betalade|(ny|nya|nytt) kostar|ordinarie( pris)?|ord\.? ?pris|kostade|köpt(es|e)?|inköpt|inköpspris(et)?|butikspris(et)?|tidigare pris|förr|värd|värde|new price|price (when )?new|bought for|frakt\w*|porto|shipping)\b"#
    private static let asked = #"\b(sälj\w*|pris|priset|(?<!är )nu|now|price|asking|utgångspris)\b"#
    private static func last(_ pattern: String, in t: String) -> String.Index? {
        var end: String.Index?, from = t.startIndex
        while let r = t.range(of: pattern, options: .regularExpression, range: from..<t.endIndex) { end = r.upperBound; from = r.upperBound }
        return end
    }
    /// The sum after these words is the price when new, the freight and the like.
    private static func isOther(_ before: String) -> Bool {
        let t = before.replacingOccurrences(of: "ca.", with: "ca").replacingOccurrences(of: #"fri frakt(?! (över|vid|från|om))|fraktfri\w*|(inkl\.?|inklusive) frakt|frakt ingår"#, with: "", options: .regularExpression)
        guard let end = last(other, in: t) else { return false }
        if let a = last(asked, in: t), a > end { return false }
        // "Köpt 2023. 6 000 kr": the sentence is over.
        return !t[end...].contains { ".,;!?".contains($0) }
    }
    /// "7 900 kr", "7.900:-", "SEK 7900". Only a number that says it is money.
    static func price(in text: String) -> Int? {
        let number = #"(\d{1,3}(?:[ .,\u00A0\u202F]\d{3})+(?!\d)|\d{1,9})"#
        for pattern in [#"(?<![\w.,])"# + number + #"(?:[.,]\d{1,2})?\s?(?:kr\b|:-|sek\b)"#, #"(?:sek|kr)\s?"# + number] {
            guard let re = try? NSRegularExpression(pattern: pattern, options: .caseInsensitive) else { continue }
            var from = text.startIndex
            for m in re.matches(in: text, range: NSRange(text.startIndex..., in: text)) {
                guard let whole = Range(m.range, in: text), let r = Range(m.range(at: 1), in: text) else { continue }
                // Only the words since the last price and on the same line belong to this one.
                let before = text[from..<r.lowerBound].split(maxSplits: .max, omittingEmptySubsequences: false, whereSeparator: \.isNewline).last.map { String($0.suffix(45)).lowercased() } ?? ""
                let after = text[whole.upperBound...].prefix(12).lowercased()
                from = whole.upperBound
                var sum = String(text[r])
                // "iPhone 14 500 kr" is an iPhone 14.
                if before.range(of: #"\b(iphone|pixel) $"#, options: .regularExpression) != nil, let g = sum.range(of: #"^1[0-9] (?=\d{3}$)"#, options: .regularExpression) { sum.removeSubrange(g) }
                guard let v = Int(sum.filter(\.isNumber)), v > 0 else { continue }
                // "Frakt 69 kr", "Nypris 12 000 kr, säljes för 6 000 kr": neither is what he pays for it.
                if isOther(before) { continue }
                if after.trimmingCharacters(in: .whitespaces).hasPrefix("nypris") || after.hasPrefix(" i nypris") || after.hasPrefix(" i frakt") { continue }
                return v
            }
        }
        return nil
    }
}
