import Foundation

/// Words in an ad's own text that often go with fraud. They are quoted, so he can judge them himself.
public struct Alarm: Equatable, Hashable, Sendable {
    public enum Kind: Sendable { case payFirst, oddMoney, outside, away }
    public var quote: String
    public var kind: Kind
    public var weight: Int { kind == .payFirst || kind == .oddMoney ? 3 : kind == .outside ? 2 : 1 }
    public var reason: String { "The ad says “\(quote)”" }

    private static let patterns: [(String, Kind)] = [
        (#"(?:swisha|swish|betala|betalar|betalas|betalning|skicka pengar\w*)(?: \w+){0,2} (?:handpenning|deposition|i förskott|i förväg|först|innan)\w*"#, .payFirst),
        (#"\w*(?:handpenning|förskottsbetalning|förskott)\w*"#, .payFirst),
        (#"(?:pay|payment|paid)(?: \w+){0,2} (?:first|in advance|upfront|up front)"#, .payFirst),
        (#"\b(?:deposit|deposition\w*)\b"#, .payFirst),
        (#"\b(?:bankid|bank-id|presentkort|gift ?cards?|western union|bitcoin|krypto\w*|crypto\w*)\b"#, .oddMoney),
        (#"\b(?:whatsapp|whats app|telegram)\b"#, .outside),
        (#"\b(?:befinner mig utomlands|jag är utomlands|är utomlands|bor utomlands|(?:jag|vi) (?:jobbar|arbetar|reser) utomlands|i am abroad|i'm abroad|currently abroad)\b"#, .away),
    ]
    /// "Verifierad med BankID" is how a site knows its sellers; it asks him for nothing.
    private static let proof: Set<String> = ["verifierad", "verifierat", "legitimerad", "verified"]
    /// With one of these beside it he is asked to do something.
    private static let asks = ["länk", "link", "dig", "du", "köpare"]
    /// After "handpenning" these say that it IS wanted.
    private static let wanted: Set<String> = ["krävs", "kräver", "önskas", "behövs", "gäller", "först", "tack", "innan"]
    private static let compiled: [(NSRegularExpression, Kind)] = patterns.compactMap { p, k in (try? NSRegularExpression(pattern: p, options: .caseInsensitive)).map { ($0, k) } }
    private static let no: Set<String> = ["ingen", "inget", "inga", "inte", "ej", "aldrig", "utan", "no", "not", "never", "without", "don't"]
    /// The heaviest first; each kind once.
    public static func found(_ text: String) -> [Alarm] {
        var out: [Alarm] = []
        for (re, kind) in compiled where !out.contains(where: { $0.kind == kind }) {
            for m in re.matches(in: text, range: NSRange(text.startIndex..., in: text)) {
                guard let r = Range(m.range, in: text) else { continue }
                // Only the same part of the sentence can deny it: "ingen frakt, swisha handpenning" asks for money.
                let before = text[..<r.lowerBound].suffix(120).split(maxSplits: .max, omittingEmptySubsequences: false) { ".!?\n;,".contains($0) }.last ?? ""
                func words(_ s: some StringProtocol) -> [String] { s.lowercased().split { !$0.isLetter && $0 != "'" }.map(String.init) }
                let after = text[r.upperBound...].prefix(20).split(omittingEmptySubsequences: false) { ".!?\n;,".contains($0) }.first ?? ""
                var near = Array(words(before).suffix(4))
                near += words(text[r])
                near += words(after).prefix(2)
                if near.contains(where: no.contains) { continue }
                let near4 = words(before).suffix(4), rest = text[r.upperBound...].prefix(80).split(omittingEmptySubsequences: false) { ".!?\n;".contains($0) }.first ?? ""
                if words(text[r]).contains("bankid"), near4.contains(where: proof.contains) || (near4.contains("legitimerar") && near4.contains("mig")),
                   !(words(before) + words(rest)).contains(where: { w in asks.contains { $0.count > 3 ? w.hasPrefix($0) : w == $0 } }) { continue }
                // One "no" covers a list: "inget förskott, handpenning eller liknande".
                let listed = words(before), bare = words(text[r]).count == 1
                if (bare && listed.count <= 1) || listed.last == "eller", !words(after).prefix(2).contains(where: wanted.contains), !after.contains(where: \.isNumber),
                   let part = text[..<r.lowerBound].suffix(160).split(omittingEmptySubsequences: false, whereSeparator: { ".!?\n;".contains($0) }).last?.split(separator: ",", omittingEmptySubsequences: false).dropLast().last,
                   words(part).contains(where: no.contains) { continue }
                out.append(Alarm(quote: String(text[r]).trimmed, kind: kind))
                break
            }
        }
        return out.sorted { $0.weight > $1.weight }
    }
}

/// A message to the seller, in Swedish: polite, short, only what is still missing. He reads it and sends it himself.
public enum Letter {
    private static let phrases: [String: String] = ["swedish keyboard": "svenskt tangentbord", "keyboard": "tangentbord", "charger": "laddare", "receipt": "kvitto", "warranty": "garanti", "box": "originalkartong", "case": "fodral", "battery": "batteri", "manual": "bruksanvisning", "leather": "läder", "wood": "trä", "oak": "ek"]
    /// The wish as a Swede would write it; nil when the app cannot say it.
    static func swedish(_ wish: String) -> String? {
        let w = wish.trimmed.lowercased()
        if let p = phrases[w] ?? Search.swedishWord(for: w) { return p }
        // "16 GB", "56 cm": the same in both languages.
        return w.range(of: #"^\d+([.,]\d+)?\s?(gb|tb|cm|mm|kg|l|w|v|tum)$"#, options: .regularExpression) != nil ? wish.trimmed : nil
    }
    public static func questions(title: String, missing: [Question], pays: Bool, wishes: [String], hasPrice: Bool, fault: Fault?, cheap: Bool, year: Bool) -> String {
        var lines: [String] = []
        if !hasPrice { lines.append("Vad vill du ha för den?") }
        if fault == .broken { lines.append("Vad är det som är trasigt?") } else if fault == .locked { lines.append("Kan du låsa upp den innan jag köper?") }
        let asks = wishes.compactMap(swedish)
        if !asks.isEmpty { lines.append("Stämmer det att den har \(list(asks))?") }
        if year { lines.append("Vilket år är den från?") }
        if missing.contains(.shopNumber) || missing.contains(.shopAddress) { lines.append("Vad är ert organisationsnummer och er adress?") }
        if missing.contains(.shopCard) { lines.append("Kan jag betala med kort eller faktura?") }
        if missing.contains(.meet) { lines.append("Kan jag komma och titta på den först?") }
        if pays { lines.append("Hur vill du ha betalt? Jag betalar gärna när vi ses, eller genom sajtens skyddade betalning.") }
        if cheap { lines.append("Varför säljer du den så billigt? Skicka gärna en ny bild, med dagens datum på en lapp.") }
        return "Hej!\n\nJag är intresserad av ”\(title)”. Finns den kvar?\n" + (lines.isEmpty ? "" : "\n" + lines.joined(separator: "\n") + "\n") + "\nVänliga hälsningar"
    }
    public static func offer(title: String, kr: Int?, meets: Bool) -> String {
        "Hej!\n\nJag är intresserad av ”\(title)”. Skulle du kunna sälja den för \(kr.map(Money.text) ?? "… kr")?\n\n" + (meets ? "Jag kan komma och hämta den, och betalar när vi ses." : "Jag kan bestämma mig direkt.") + "\n\nVänliga hälsningar"
    }
    /// A tenth under what is asked, but never over the usual price.
    public static func fair(asked: Int?, usual: Int?) -> Int? { asked.map { Bid.even(min(Int(Double($0) * 0.9), usual ?? .max)) } }
    private static func list(_ w: [String]) -> String { w.count < 2 ? w.first ?? "" : w.dropLast().joined(separator: ", ") + " och " + w.last! }
}

/// The short page before the money leaves, for this very ad.
public enum BeforePay {
    public static func lines(site: String, siteName: String, pay: Payment?, meets: Bool?, isShop: Bool, isAuctionSite: Bool, falseSite: Bool) -> [String] {
        var out: [String] = []
        if falseSite { out.append("Stop: the address of this ad is not the site’s. Do not pay.") }
        if isAuctionSite { out.append("Pay only inside Tradera, with its buyer’s protection. Never by Swish to the seller.") }
        else if isShop { out.append("Pay by card or invoice. Then you can get the money back.") }
        else if meets == true { out.append("See it, test it, and pay only then.") }
        else { out.append("See it first, or pay through \(siteName)’s own protected payment.") }
        if pay == .first { out.append("The seller wants Swish first. That money cannot be fetched back.") }
        out.append("Open no payment link from a chat or a message. Go to the site yourself.")
        out.append("Never use BankID because someone asks you to.")
        out.append("Check the name Swish shows before you confirm.")
        if isAuctionSite || isShop { out.removeLast() }
        return out
    }
}
