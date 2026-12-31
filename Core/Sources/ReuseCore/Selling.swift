import Foundation

// The rules of selling: three prices, what is left, the Swedish ad, the replies, and the one line that keeps him from being cheated.

/// Three prices from the same sales the usual price is made of: the lower quarter, the middle, the upper quarter.
public struct ThreePrices: Equatable, Sendable {
    public var quick: Int, fair: Int, high: Int, sales: Int
    public init?(_ u: Usual?) {
        guard let u, u.price > 0 else { return nil }
        quick = max(1, Bid.even(u.low)); fair = max(1, Bid.even(u.price)); high = max(1, Bid.even(u.high)); sales = u.sales
    }
    public var all: [(name: String, price: Int)] { [("Quick", quick), ("Fair", fair), ("Start high", high)] }
}

/// What is left of a price on one site. Only Tradera's fee is known: 10% of the price, at least 3 and at most 200 kr
/// (its own price list, read on 31 Dec 2026). For every other site the fee is his to type; it is never guessed.
public struct Net: Equatable, Sendable {
    public var price: Int, fee: Int?, freight: Int
    public var left: Int { price - (fee ?? 0) - freight }
    public static func traderaFee(_ price: Int) -> Int { price <= 0 ? 0 : min(200, max(3, Int((Double(price) * 0.1).rounded()))) }
    public static func of(_ s: Sale, on site: String, price: Int? = nil) -> Net? {
        guard let p = price ?? s.price, p > 0 else { return nil }
        // Freight only counts where it is sent; a sale that is only fetched has none.
        return Net(price: p, fee: site == Site.tradera.id ? traderaFee(p) : s.fees[site], freight: s.sends ? max(0, s.freight ?? 0) : 0)
    }
    public var line: String {
        let f = fee.map { $0 == 0 ? "No fee" : "Fee \(Money.text($0))" } ?? "Fee not known"
        return freight > 0 ? f + ", freight \(Money.text(freight))" : f
    }
}

/// Where it would sell best, and why. nil when nothing speaks for one of them.
public enum WhereToSell {
    public static func advice(_ s: Sale, sales: Int) -> String? {
        if s.pickup, !s.sends { return "It is picked up, so Blocket and Marketplace suit it best." }
        if s.sends, sales >= Usual.least { return "It can be sent, and \(sales) like it sold on Tradera." }
        return nil
    }
}

/// The ad, in Swedish, from his five answers. What he typed himself is turned into Swedish where the app knows the word.
public enum AdWriter {
    private static let phrases: [(String, String)] = [("road bike", "racercykel"), ("mountain bike", "mountainbike"), ("electric bike", "elcykel"), ("kids bike", "barncykel"), ("coffee grinder", "kaffekvarn"), ("coffee machine", "kaffemaskin"), ("coffee maker", "kaffebryggare"), ("espresso machine", "espressomaskin"), ("coffee table", "soffbord"), ("dining table", "matbord"), ("office chair", "kontorsstol"), ("desk lamp", "skrivbordslampa"), ("floor lamp", "golvlampa"), ("table lamp", "bordslampa"), ("vacuum cleaner", "dammsugare"), ("washing machine", "tvättmaskin"), ("running shoes", "löparskor"), ("hard drive", "hårddisk"), ("bottle holders", "flaskställ"), ("bottle holder", "flaskställ"), ("sewing machine", "symaskin"), ("lawn mower", "gräsklippare"), ("chest of drawers", "byrå"), ("in good shape", "i fint skick"), ("as new", "som ny")]
    private static let small: [String: String] = ["size": "storlek", "with": "med", "and": "och", "without": "utan", "inch": "tum", "inches": "tum", "new": "ny", "old": "gammal", "two": "två", "three": "tre", "four": "fyra", "one": "en", "on": "på", "the": "", "a": "", "an": "", "scratch": "repa", "scratches": "repor", "dent": "märke", "frame": "ram", "receipt": "kvitto", "charger": "laddare", "box": "kartong", "cable": "kabel", "cables": "kablar", "battery": "batteri", "from": "från", "in": "i", "of": "av"]
    /// Names that look like plain English.
    private static let names = ["new balance", "the north face", "north face", "xbox one", "xbox series", "one plus", "oneplus", "apple watch", "galaxy watch", "pixel watch", "box spring", "google home", "magic mouse", "magic keyboard", "on cloud", "on one", "the ordinary", "of sweden"]
    private static let little: Set<String> = ["on", "in", "one", "a", "an", "the", "of", "new", "from"]
    /// Word for word, and only words it knows: names, numbers and Swedish stay as they are.
    /// In a title a little word counts only before a word the app knows: else it is most often part of a name.
    public static func swedish(_ text: String, inTitle: Bool = false) -> String {
        var t = " " + (inTitle ? text.trimmed.replacingOccurrences(of: #"^(?i:a|an|the)\s+(?=\p{Ll})(?!north face|ordinary)"#, with: "", options: .regularExpression) : text.trimmed) + " "
        for (en, sv) in phrases { t = t.replacingOccurrences(of: #"(?i)(?<!\p{L})"# + en + #"(?!\p{L})"#, with: sv, options: .regularExpression) }
        guard let re = try? NSRegularExpression(pattern: #"\p{L}+"#) else { return text }
        let kept = names.flatMap { n -> [Range<String.Index>] in
            var found: [Range<String.Index>] = [], at = t.startIndex
            while let r = t.range(of: #"(?<!\p{L})"# + n + #"(?!\p{L})"#, options: [.regularExpression, .caseInsensitive], range: at..<t.endIndex) { found.append(r); at = r.upperBound }
            return found
        }
        var out = "", from = t.startIndex
        for m in re.matches(in: t, range: NSRange(t.startIndex..., in: t)) {
            guard let r = Range(m.range, in: t) else { continue }
            out += t[from..<r.lowerBound]; from = r.upperBound
            let w = String(t[r]), low = w.lowercased()
            // "a7", "a4", "27 in": a word that belongs to a number is no word.
            let before = t[..<r.lowerBound].last, after = t[r.upperBound...].first
            let byNumber = before?.isNumber == true || after?.isNumber == true || before == "-" || after == "-" || (low == "in" && String(t[..<r.lowerBound]).trimmed.last?.isNumber == true)
            // "On" and "In" inside a name stay: only small letters count there.
            let rest = String(t[r.upperBound...].drop { $0 == " " }), next = String(rest.prefix { $0.isLetter }).lowercased()
            let isKnown = small[next].map { !$0.isEmpty } ?? false || Search.swedishWord(for: next) != nil || phrases.contains { $0.1.hasPrefix(next) && !next.isEmpty } || (low == "from" && rest.range(of: #"^(19|20)\d{2}(?!\d)"#, options: .regularExpression) != nil)
            let afterLittle = ["a", "an", "the"].contains(low) && String(t[..<r.lowerBound]).range(of: #"(?<!\p{L})(with|from|in|of|on)\s$"#, options: .regularExpression) != nil
            let isName = byNumber || kept.contains { $0.overlaps(r) } || (little.contains(low) && (w != low || (inTitle && !isKnown && !afterLittle && !(low == "in" && next == "the"))))
            out += isName ? w : small[low] ?? Search.swedishWord(for: low) ?? w
        }
        out += t[from...]
        return out.replacingOccurrences(of: #"[ \t]{2,}"#, with: " ", options: .regularExpression).trimmed
    }
    /// "iPhone" keeps its small first letter.
    private static func capital(_ s: String) -> String { s.prefix { $0 != " " }.dropFirst().contains(where: \.isUppercase) ? s : s.prefix(1).uppercased() + s.dropFirst() }
    private static func said(_ ids: [String], _ words: String, _ list: [Phrase]) -> String {
        (ids.compactMap { id in list.first { $0.id == id }?.swedish } + [swedish(words).trimmingCharacters(in: CharacterSet(charactersIn: " .,;\n"))]).filter { !$0.isEmpty }.joined(separator: ", ")
    }
    private static func name(_ s: Sale) -> String {
        let what = swedish(s.title, inTitle: true), model = s.model.trimmed
        return model.isEmpty || what.lowercased().contains(model.lowercased()) ? what : what.isEmpty ? model : what + ", " + model
    }
    public static func title(_ s: Sale) -> String { capital(name(s)) }
    /// `onTradera`: the price, the payment and the freight have fields of their own there.
    public static func text(_ s: Sale, site: String) -> String {
        let onTradera = site == Site.tradera.id
        var out = ["Säljer " + (name(s).isEmpty ? "…" : name(s)) + "."]
        let faults = said(s.faults, s.faultWords, Phrase.faults), comes = said(s.comes, s.comesWords, Phrase.comes)
        if s.conditions != .open { out.append("Skick: \(s.conditions.swedish).") }
        if !s.worksHow.swedish.isEmpty { out.append(faults.isEmpty && s.worksHow == .partly ? "Allt fungerar inte." : s.worksHow.swedish) }
        if !faults.isEmpty { out.append("Att känna till: \(faults). Se bilderna.") } else if s.faults.contains("none") { out.append("Inga fel som jag vet om.") }
        if !comes.isEmpty { out.append("Ingår: \(comes).") }
        var how: [String] = []
        let place = s.place.trimmed
        if s.pickup { how.append(place.isEmpty ? "Kan hämtas." : "Kan hämtas i \(place).") }
        if s.sends { how.append((s.freight ?? 0) > 0 ? "Kan skickas, frakten ingår." : "Kan skickas, köparen betalar frakten.") }
        if s.pickup, !onTradera { how.append("Betalning med Swish när vi ses.") }
        if !how.isEmpty { out.append(how.joined(separator: " ")) }
        if let n = s.newPrice, n > (s.price ?? 0) { out.append("Nypris: \(Money.text(n)).") }
        if let p = s.price, !onTradera { out.append("Pris: \(Money.text(p)).") }
        return out.joined(separator: "\n")
    }
    /// The ad as it stands: his own words when he changed it, else the app's. `isOld`: price or answers changed since he did.
    public static func now(_ s: Sale, site: String) -> (title: String, text: String, isOwn: Bool, isOld: Bool) {
        let t = title(s), x = text(s, site: site), ownT = s.ownAd["title"], ownX = s.ownAd[site]
        let old = (ownT != nil && s.ownAdFor["title"] != t) || (ownX != nil && s.ownAdFor[site] != x)
        return (ownT ?? t, ownX ?? x, ownT != nil || ownX != nil, old)
    }
    public static func change(_ s: inout Sale, _ key: String, to words: String) {
        let own = key == "title" ? title(s) : text(s, site: key)
        if words == own { s.ownAd[key] = nil; s.ownAdFor[key] = nil } else { if s.ownAd[key] == nil || s.ownAdFor[key] == nil { s.ownAdFor[key] = own }; s.ownAd[key] = words }
    }
    public static func again(_ s: inout Sale, site: String) { for k in ["title", site] { s.ownAd[k] = nil; s.ownAdFor[k] = nil } }
    /// He read the changed ad and keeps his own words.
    public static func keep(_ s: inout Sale, site: String) { if s.ownAd["title"] != nil { s.ownAdFor["title"] = title(s) }; if s.ownAd[site] != nil { s.ownAdFor[site] = text(s, site: site) } }
}

/// Short Swedish replies. He copies and sends them himself.
public enum Reply: String, CaseIterable, Identifiable, Sendable {
    case here, lowest, agreed, reserved, no, gone
    public var id: String { rawValue }
    public var title: String { switch self { case .here: "Still here"; case .lowest: "Lowest price"; case .agreed: "It is yours"; case .reserved: "Reserved"; case .no: "No, thank you"; case .gone: "Sold" } }
    public func text(_ s: Sale, buyer: Buyer?) -> String {
        let name = buyer?.name.trimmed ?? "", hi = name.isEmpty ? "Hej!" : "Hej \(name)!", least = s.lowest ?? s.price
        switch self {
        case .here: return hi + " Ja, den finns kvar." + (s.pickup ? " När skulle du kunna komma?" : "")
        case .lowest: return hi + (least.map { " Mitt lägsta pris är \(Money.text($0))." } ?? " Priset är fast.")
        case .agreed:
            let kr = buyer?.offer ?? s.price
            var out = hi + " Då säger vi så" + (kr.map { ", \(Money.text($0))" } ?? "") + ". Jag håller den åt dig."
            if s.pickup { out += buyer?.comesAt == nil ? " När kan du komma?" : " Välkommen \(buyer!.comesAt!.formatted(Date.FormatStyle(locale: Locale(identifier: "sv_SE")).weekday(.wide).day().month(.wide).hour().minute()))." }
            return out
        case .reserved: return hi + " Den är reserverad just nu. Jag hör av mig om det ändras."
        case .no: return hi + " Tack för ditt bud, men jag tackar nej den här gången."
        case .gone: return hi + " Tyvärr är den såld. Tack för visat intresse!"
        }
    }
    /// What fits now, first.
    public static func fitting(_ stage: SaleStage, buyer: Buyer?, isReserved: Bool) -> Reply {
        if stage == .sold { return .gone }
        if isReserved { return .agreed }
        if buyer?.answered == .no { return .no }
        return stage == .reserved ? .reserved : .here
    }
}

/// The one line at the right step, so that he is not the one who is cheated.
public enum SellerGuard {
    public static func line(_ s: Sale, stage: SaleStage, reserved: Buyer?) -> String? {
        switch stage {
        case .draft: return nil
        case .forSale: return "Nobody needs your card, your BankID or a link to pay you. If a buyer asks for one, stop."
        case .reserved:
            if reserved?.site == Site.tradera.id { return (s.sends ? "Send it" : "Hand it over") + " only when Tradera itself says it is paid. Look there, not in an e-mail." }
            return s.pickup || !s.sends ? "Hand it over only when you see the money in your own Swish, not on the buyer's screen." : "Send it only when you see the money in your own Swish or bank."
        case .sold: return nil
        }
    }
}

public enum SaleProof {
    /// Everything the app has kept, in Swedish: for the site, the bank or the police.
    public static func facts(_ s: Sale, buyer: Buyer?, photos: [Photo], siteName: String, zone: TimeZone = .current) -> String {
        func day(_ d: Date) -> String { d.formatted(Date.FormatStyle(locale: Locale(identifier: "sv_SE"), timeZone: zone).day().month(.wide).year().hour().minute()) }
        var out = ["Vara: \(AdWriter.title(s))"]
        func add(_ name: String, _ v: String) { if !v.trimmed.isEmpty { out.append("\(name): \(v.trimmed)") } }
        add("Serienummer", s.serial); add("Skick", s.conditions.swedish)
        let faults = (s.faults.compactMap { id in Phrase.faults.first { $0.id == id }?.swedish } + [AdWriter.swedish(s.faultWords)]).filter { !$0.isEmpty }.joined(separator: ", ")
        add("Kända fel", faults)
        add("Såld på", siteName); add("Köpare", buyer?.name ?? ""); if let p = s.sold { add("Pris", Money.text(p)) }; if let d = s.soldAt { add("Såld", day(d)) }
        add("Paketnummer", s.parcel); if let d = s.sentAt { add("Skickad", day(d)) }
        if !photos.isEmpty { add("Bilder", photos.map { day($0.meta.createdAt) }.first.map { "\(photos.count), den första \($0)" } ?? "") }
        // Only an ad that was really up.
        if let site = ([s.soldSite] + s.up + s.down.reversed()).first(where: { (s.up + s.down).contains($0) }) {
            let ad = AdWriter.now(s, site: site)
            out.append("\nAnnonsens text enligt appen:\n\(ad.title)\n\(ad.text)")
        }
        return out.joined(separator: "\n")
    }
}
public extension Sale {
    /// Marks it sold. The fee as it was then is kept, so a later price list changes nothing.
    /// `fee`: what he typed for a site whose fee the app does not know. Sold somewhere else, to a friend say, costs nothing.
    /// `sent`: it went by post, so the freight he pays counts.
    mutating func sell(for kr: Int?, on site: String, to buyer: String, fee: Int? = nil, sent: Bool? = nil, at: Date = .stamp) {
        sold = kr; soldSite = site; soldTo = buyer; if soldAt == nil { soldAt = at }
        soldFee = site.isEmpty ? 0 : site == Site.tradera.id ? kr.map(Net.traderaFee) : fee
        soldFreight = sent ?? (sends && !pickup) ? max(0, freight ?? 0) : 0
    }
    mutating func unsell() { sold = nil; soldAt = nil; soldSite = ""; soldTo = ""; soldFee = nil; soldFreight = nil }
    /// What he got, after fee and freight.
    var got: Net? { sold.map { Net(price: $0, fee: soldFee, freight: soldFreight ?? 0) } }
    mutating func setUp(_ site: String, _ on: Bool) {
        up.removeAll { $0 == site }; down.removeAll { $0 == site }
        if on { up.append(site); if !sites.contains(site) { sites.append(site) } } else { down.append(site) }
    }
}
