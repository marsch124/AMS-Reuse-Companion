import Foundation

/// What one sentence says by itself: "MacBook Air M3 from 2023, at most 10 000 kr". Read by plain rules, on every device.
public struct Told: Equatable, Sendable {
    public var from: Int?, to: Int?, year: Int?
    /// The sentence without what was read out of it.
    public var rest: String

    private static let sum = #"([0-9]{1,3}(?:[ .,\u00A0\u202F][0-9]{3})+(?![0-9])|[0-9]{1,7})"#
    private static let money = #"\s?(?:kr(?:onor)?\b|:-|sek\b)"#
    private static let most = #"(?:(?:for |för )?(?:at most|at the most|no more than|not more than|less than|up to|max(?:imum|imalt|\.)?|under|below|högst|som mest|upp till|inte över|not over)(?: för| for)?)"#
    private static let least = #"(?:at least|from|minst|från|over|above|över)"#

    public static func read(_ text: String, thisYear: Int = Calendar.current.component(.year, from: Date())) -> Told {
        var out = Told(rest: text)
        /// Takes the first match that `use` accepts out of the sentence.
        func take(_ pattern: String, _ use: ([Int]) -> Bool) {
            guard let re = try? NSRegularExpression(pattern: pattern, options: .caseInsensitive) else { return }
            for m in re.matches(in: out.rest, range: NSRange(out.rest.startIndex..., in: out.rest)) {
                let n = (1..<m.numberOfRanges).compactMap { Range(m.range(at: $0), in: out.rest).flatMap { Int(out.rest[$0].filter(\.isNumber)) } }
                guard use(n), let whole = Range(m.range, in: out.rest) else { continue }
                out.rest.replaceSubrange(whole, with: " , ")
                return
            }
        }
        func looksLikeAYear(_ n: Int) -> Bool { (1950...(thisYear + 1)).contains(n) }
        // "between 4 000 and 8 000 kr", "4000–8000 kr"
        take(#"(?:\b(?:between|mellan)\s+)"# + sum + "(?:" + money + #")?\s*(?:and|och|to|till|-|–)\s*"# + sum + "(?:" + money + ")?") { guard $0.count == 2, !looksLikeAYear($0[0]) || !looksLikeAYear($0[1]) else { return false }; out.from = min($0[0], $0[1]); out.to = max($0[0], $0[1]); return true }
        if out.to == nil { take(#"(?<![\w.,])"# + sum + "(?:" + money + #")?\s*(?:-|–|to|till)\s*"# + sum + money) { guard $0.count == 2 else { return false }; out.from = min($0[0], $0[1]); out.to = max($0[0], $0[1]); return true } }
        if out.to == nil {
            // With "kr" any sum counts; without it never a year ("under 2023") and never a small number ("under 13 inches").
            take(#"\b"# + most + #"\s+"# + sum + money) { guard $0.count == 1, $0[0] > 0 else { return false }; out.to = $0[0]; return true }
            if out.to == nil { take(#"\b"# + most + #"\s+"# + sum + #"(?!\s?(?:kr|sek|gb|tb|cm|mm|m\b|km|kg|mil|inch|tum|year|år|%|w\b|"|″))"#) { guard $0.count == 1, $0[0] >= 100, !looksLikeAYear($0[0]) else { return false }; out.to = $0[0]; return true } }
            take(#"\b"# + least + #"\s+"# + sum + money) { guard $0.count == 1, $0[0] > 0 else { return false }; out.from = $0[0]; return true }
            if out.to == nil, out.from == nil { take(#"(?<![\w.,])"# + sum + money) { guard $0.count == 1, $0[0] > 0 else { return false }; out.to = $0[0]; return true } }
        }
        let y = #"((?:19|20)[0-9]{2})(?![\w-])"#
        take(#"\b(?:newer than|nyare än|after|efter)\s+"# + y) { guard let y = $0.first, looksLikeAYear(y) else { return false }; out.year = $0[0] + 1; return true }
        if out.year == nil { take(#"\b(?:made in|from|since|från|year|år|årsmodell)\s+"# + y + #"(?:\s*(?:or|and|eller|och)\s+(?:newer|later|nyare|senare))?"#) { guard let y = $0.first, looksLikeAYear(y) else { return false }; out.year = $0[0]; return true } }
        if out.year == nil { take(#"(?<![\w-])((?:19|20)[0-9]{2})\s*(?:or|and|eller|och)\s+(?:newer|later|nyare|senare)"#) { guard let y = $0.first, looksLikeAYear(y) else { return false }; out.year = $0[0]; return true } }
        return out
    }
    public var isEmpty: Bool { from == nil && to == nil && year == nil }
}

public extension Search {
    /// Words that say nothing about the thing.
    private static let filler: Set<String> = ["a", "an", "the", "some", "any", "i", "am", "im", "i'm", "we", "my", "me", "looking", "look", "want", "wants", "need", "search", "searching", "buy", "would", "like", "to", "please", "good", "nice", "fine", "great", "cheap", "used", "second-hand", "secondhand", "find", "really", "very", "is", "it", "of", "and", "or",
        "en", "ett", "den", "det", "jag", "vi", "söker", "letar", "efter", "vill", "ha", "köpa", "behöver", "bra", "fin", "fint", "fina", "billig", "billigt", "begagnad", "begagnat", "gärna", "någon", "något", "och", "eller", "att"]
    /// After these comes what it is for, or what it should have: not the thing itself.
    private static let stops: Set<String> = ["for", "with", "in", "on", "at", "that", "which", "without", "from", "för", "med", "till", "i", "på", "som", "utan", "från"]

    /// The words the item itself gives: the model, else the words of the description that name the thing.
    static func plainWords(_ t: Thing) -> String {
        func split(_ s: String) -> [String] { s.split { $0.isWhitespace || ",;:()\"“”".contains($0) }.map(String.init) }
        if !t.model.trimmed.isEmpty { return split(t.model).prefix(8).joined(separator: " ") }
        let all = Told.read(t.describe).rest
        for part in all.split(whereSeparator: { ",;:()\"“”.!?\n".contains($0) }) {
            var out: [String] = []
            for w in part.split(whereSeparator: \.isWhitespace).map(String.init) {
                let l = w.lowercased()
                if stops.contains(l) { if out.isEmpty { continue } else { break } }
                if !filler.contains(l), w.contains(where: { $0.isLetter || $0.isNumber }) { out.append(w) }
            }
            if !out.isEmpty { return out.prefix(4).joined(separator: " ") }
        }
        return ""
    }
    /// The words sent to a site: those he chose himself, as long as the item still says the same, else the item's own.
    static func words(_ t: Thing) -> String {
        let plain = plainWords(t)
        return !t.ownWords.trimmed.isEmpty && t.ownWordsFor == plain ? t.ownWords : plain
    }
    static func isOwn(_ t: Thing) -> Bool { words(t) != plainWords(t) }

    /// The Swedish word for a common English one: buyers write English here, sellers Swedish.
    static func swedishWord(for word: String) -> String? { nouns[word.lowercased()] }
    private static let nouns: [String: String] = [
        "lamp": "lampa", "bike": "cykel", "bicycle": "cykel", "sofa": "soffa", "couch": "soffa", "chair": "stol", "armchair": "fåtölj", "table": "bord", "desk": "skrivbord", "bed": "säng", "shelf": "hylla", "bookcase": "bokhylla", "bookshelf": "bokhylla", "cupboard": "skåp", "cabinet": "skåp", "wardrobe": "garderob", "drawer": "låda", "dresser": "byrå", "mirror": "spegel", "carpet": "matta", "rug": "matta", "curtains": "gardiner", "computer": "dator", "laptop": "bärbar", "phone": "mobil", "screen": "skärm", "monitor": "skärm", "keyboard": "tangentbord", "mouse": "mus", "headphones": "hörlurar", "speaker": "högtalare", "speakers": "högtalare", "camera": "kamera", "lens": "objektiv", "watch": "klocka", "clock": "klocka", "printer": "skrivare", "vacuum": "dammsugare", "fridge": "kylskåp", "freezer": "frys", "oven": "ugn", "stove": "spis", "dishwasher": "diskmaskin", "microwave": "mikro", "kettle": "vattenkokare", "coffee": "kaffe", "machine": "maskin", "drill": "borrmaskin", "saw": "såg", "hammer": "hammare", "tools": "verktyg", "ladder": "stege", "lawnmower": "gräsklippare", "tent": "tält", "backpack": "ryggsäck", "suitcase": "resväska", "bag": "väska", "jacket": "jacka", "coat": "kappa", "shoes": "skor", "boots": "stövlar", "dress": "klänning", "trousers": "byxor", "skis": "skidor", "skates": "skridskor", "helmet": "hjälm", "boat": "båt", "kayak": "kajak", "wheel": "hjul", "wheels": "hjul", "tyres": "däck", "tires": "däck", "stroller": "barnvagn", "toy": "leksak", "toys": "leksaker", "doll": "docka", "book": "bok", "books": "böcker", "painting": "tavla", "vase": "vas", "bowl": "skål", "plate": "tallrik", "plates": "tallrikar", "glasses": "glas", "cup": "kopp", "cups": "koppar", "knife": "kniv", "pot": "gryta", "pan": "stekpanna", "guitar": "gitarr", "drums": "trummor", "road": "racer", "blue": "blå", "black": "svart", "white": "vit", "red": "röd", "green": "grön", "yellow": "gul", "brown": "brun", "grey": "grå", "gray": "grå", "small": "liten", "large": "stor", "big": "stor", "wood": "trä", "wooden": "trä", "oak": "ek", "leather": "läder", "garden": "trädgård", "outdoor": "utomhus", "electric": "elektrisk", "children's": "barn", "kids": "barn",
    ]
}
