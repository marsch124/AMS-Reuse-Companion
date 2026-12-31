import Foundation

// What he sells (since 0.4, file format 3): a sale, the buyers who write, and the photos. Each its own record, so two
// devices never overwrite each other's buyer or photo. A device on 0.2 or 0.3 keeps all three without knowing them.

/// What kind of thing it is: decides which photos to take.
public enum SaleKind: String, CaseIterable, Identifiable, Sendable {
    case other = "", computer, phone, camera, sound, bike, furniture, clothes, kitchen, tool, toy
    public var id: String { rawValue }
    public var title: String {
        switch self { case .other: "Something else"; case .computer: "Computer"; case .phone: "Phone or tablet"; case .camera: "Camera"; case .sound: "Sound and TV"; case .bike: "Bike"; case .furniture: "Furniture"; case .clothes: "Clothes and shoes"; case .kitchen: "Kitchen"; case .tool: "Tool"; case .toy: "Toy" }
    }
    public var symbol: String {
        switch self { case .other: "shippingbox.fill"; case .computer: "laptopcomputer"; case .phone: "iphone"; case .camera: "camera.fill"; case .sound: "hifispeaker.fill"; case .bike: "bicycle"; case .furniture: "chair.lounge.fill"; case .clothes: "tshirt.fill"; case .kitchen: "cup.and.saucer.fill"; case .tool: "hammer.fill"; case .toy: "teddybear.fill" }
    }
    /// The photos a buyer wants to see, the most important first. The proof ones come at the end.
    public var shots: [Shot] {
        switch self {
        case .computer: [.whole, .screenOn, .keys, .ports, .fault, .along, .serial]
        case .phone: [.whole, .back, .screenOn, .battery, .fault, .along, .serial]
        case .camera: [.whole, .back, .screenOn, .lens, .fault, .along, .serial]
        case .sound: [.whole, .back, .screenOn, .ports, .fault, .along, .serial]
        case .bike: [.whole, .gears, .wheels, .size, .fault, .along, .serial]
        case .furniture: [.whole, .side, .surface, .measure, .fault]
        case .clothes: [.whole, .back, .size, .soles, .fault]
        case .kitchen, .tool: [.whole, .screenOn, .back, .fault, .along, .serial]
        case .toy: [.whole, .back, .fault, .along]
        case .other: [.whole, .back, .fault, .along, .serial]
        }
    }
}

/// One photo of the list.
public enum Shot: String, CaseIterable, Identifiable, Sendable {
    case whole, side, back, screenOn, battery, keys, ports, lens, gears, wheels, surface, measure, size, soles, fault, along, extra
    /// Only for him: proof, never for the ad.
    case serial, receipt, packed, parcel
    public var id: String { rawValue }
    public var title: String {
        switch self {
        case .whole: "Whole"; case .side: "Side"; case .back: "Back"; case .screenOn: "Running"; case .battery: "Battery page"; case .keys: "Keyboard"; case .ports: "Sockets"; case .lens: "Lens"
        case .gears: "Gears"; case .wheels: "Wheels"; case .surface: "Surface"; case .measure: "With a ruler"; case .size: "Size label"; case .soles: "Soles"; case .fault: "Every fault"; case .along: "What comes with it"; case .extra: "Another"
        case .serial: "Serial number"; case .receipt: "Receipt"; case .packed: "Packed"; case .parcel: "Parcel receipt"
        }
    }
    public var isProof: Bool { [.serial, .receipt, .packed, .parcel].contains(self) }
    public static let proofs: [Shot] = [.serial, .receipt, .packed, .parcel]
}

public enum Condition: String, CaseIterable, Identifiable, Sendable {
    case open = "", new, asNew, good, worn
    public static let answers: [Condition] = [.new, .asNew, .good, .worn]
    public var id: String { rawValue }
    public var title: String { switch self { case .open: "Not answered"; case .new: "New"; case .asNew: "As new"; case .good: "Good"; case .worn: "Worn" } }
    public var swedish: String { switch self { case .open: ""; case .new: "nyskick, oanvänd"; case .asNew: "som ny"; case .good: "gott skick"; case .worn: "använt skick" } }
}
public enum Works: String, CaseIterable, Identifiable, Sendable {
    case open = "", yes, partly, no, untested, none
    public static let answers: [Works] = [.yes, .partly, .no, .untested, .none]
    public var id: String { rawValue }
    public var title: String { switch self { case .open: "Not answered"; case .yes: "Everything works"; case .partly: "Not everything"; case .no: "Does not work"; case .untested: "Not tested"; case .none: "Nothing to test" } }
    public var swedish: String { switch self { case .open, .none: ""; case .yes: "Allt fungerar som det ska."; case .partly: "Allt fungerar inte, se nedan."; case .no: "Fungerar inte, säljs i befintligt skick."; case .untested: "Inte testad, säljs i befintligt skick." } }
}
/// Things the app can say in Swedish by itself: a tap instead of typing.
public struct Phrase: Identifiable, Equatable, Sendable {
    public let id: String, title: String, swedish: String
    public static let faults = [Phrase(id: "none", title: "None", swedish: ""), Phrase(id: "scratches", title: "Small scratches", swedish: "små repor"), Phrase(id: "dent", title: "A dent", swedish: "ett märke"), Phrase(id: "stain", title: "A stain", swedish: "en fläck"), Phrase(id: "crack", title: "A crack", swedish: "en spricka"), Phrase(id: "battery", title: "Weak battery", swedish: "svagt batteri"), Phrase(id: "part", title: "A part is missing", swedish: "en del saknas")]
    public static let comes = [Phrase(id: "nothing", title: "Only the thing itself", swedish: ""), Phrase(id: "receipt", title: "Receipt", swedish: "kvitto"), Phrase(id: "box", title: "Original box", swedish: "originalkartong"), Phrase(id: "charger", title: "Charger", swedish: "laddare"), Phrase(id: "cable", title: "Cables", swedish: "kablar"), Phrase(id: "manual", title: "Manual", swedish: "bruksanvisning"), Phrase(id: "case", title: "Case", swedish: "fodral"), Phrase(id: "warranty", title: "Warranty left", swedish: "garanti kvar")]
}

public enum SaleStage: Int, Sendable { case draft, forSale, reserved, sold }

public struct Sale: Record, Sendable {
    public static let kindName = "Sale"
    public var id: String
    public var meta: Meta
    public var extra: Extra = [:]
    /// What it is, in his words; and maker and model.
    public var title = "", model = ""
    /// Raw values of `SaleKind`, `Condition`, `Works`; ids of `Phrase`.
    public var kind = "", condition = "", works = "", faults: [String] = [], faultWords = "", comes: [String] = [], comesWords = ""
    /// Buyers fetch it; it can be sent.
    public var pickup = false, sends = false
    public var place = ""
    public var price: Int?, lowest: Int?
    /// Freight he pays himself; nil = the buyer pays it.
    public var freight: Int?
    public var newPrice: Int?
    /// Where it came from, when he bought it with this app.
    public var paid: Int?, boughtAt: Date?, boughtFrom = "", fromMark = ""
    /// Where he wants to sell it, where the ad is up now, and where it was up and is down.
    public var sites: [String] = [], up: [String] = [], down: [String] = []
    /// Fees he typed for a site whose fee the app does not know.
    public var fees: [String: Int] = [:]
    /// The search words of the price he chose himself, and the plain ones they replaced; sales he took out or in.
    public var words = "", wordsFor = "", salesOut: [Int] = [], salesIn: [Int] = []
    /// The ad as he changed it, by site ("title" is the title for all), and the app's own words it was made from.
    public var ownAd: [String: String] = [:], ownAdFor: [String: String] = [:]
    public var serial = "", parcel = "", sentAt: Date?
    public var sold: Int?, soldAt: Date?, soldSite = "", soldTo = ""
    /// Freight and fee as they were when it was sold.
    public var soldFee: Int?, soldFreight: Int?

    public init(id: String = newID("sale"), title: String = "", model: String = "", sites: [String] = [], now: Date = .stamp) {
        self.id = id; meta = Meta(now: now); self.title = title; self.model = model; self.sites = sites
    }
    enum CodingKeys: String, CodingKey, CaseIterable { case id, meta, title, model, kind, condition, works, faults, faultWords, comes, comesWords, pickup, sends, place, price, lowest, freight, newPrice, paid, boughtAt, boughtFrom, fromMark, sites, up, down, fees, words, wordsFor, salesOut, salesIn, ownAd, ownAdFor, serial, parcel, sentAt, sold, soldAt, soldSite, soldTo, soldFee, soldFreight }
    public init(from d: Decoder) throws {
        let c = try d.container(keyedBy: CodingKeys.self)
        id = try c.decode(String.self, forKey: .id); meta = try c.get(.meta, Meta(now: Date(timeIntervalSince1970: 0)))
        title = try c.get(.title, ""); model = try c.get(.model, ""); kind = try c.get(.kind, ""); condition = try c.get(.condition, ""); works = try c.get(.works, "")
        faults = try c.get(.faults, []); faultWords = try c.get(.faultWords, ""); comes = try c.get(.comes, []); comesWords = try c.get(.comesWords, "")
        pickup = try c.get(.pickup, false); sends = try c.get(.sends, false); place = try c.get(.place, "")
        price = try c.opt(.price); lowest = try c.opt(.lowest); freight = try c.opt(.freight); newPrice = try c.opt(.newPrice)
        paid = try c.opt(.paid); boughtAt = try c.opt(.boughtAt); boughtFrom = try c.get(.boughtFrom, ""); fromMark = try c.get(.fromMark, "")
        sites = try c.get(.sites, []); up = try c.get(.up, []); down = try c.get(.down, []); fees = try c.get(.fees, [:])
        words = try c.get(.words, ""); wordsFor = try c.get(.wordsFor, ""); salesOut = try c.get(.salesOut, []); salesIn = try c.get(.salesIn, [])
        ownAd = try c.get(.ownAd, [:]); ownAdFor = try c.get(.ownAdFor, [:])
        serial = try c.get(.serial, ""); parcel = try c.get(.parcel, ""); sentAt = try c.opt(.sentAt)
        sold = try c.opt(.sold); soldAt = try c.opt(.soldAt); soldSite = try c.get(.soldSite, ""); soldTo = try c.get(.soldTo, ""); soldFee = try c.opt(.soldFee); soldFreight = try c.opt(.soldFreight)
        extra = try d.extra(besides: CodingKeys.self)
    }
    public func encode(to e: Encoder) throws {
        var c = e.container(keyedBy: CodingKeys.self)
        try c.encode(id, forKey: .id); try c.encode(meta, forKey: .meta); try c.encode(title, forKey: .title); try c.encode(model, forKey: .model)
        try c.encode(kind, forKey: .kind); try c.encode(condition, forKey: .condition); try c.encode(works, forKey: .works)
        try c.encode(faults, forKey: .faults); try c.encode(faultWords, forKey: .faultWords); try c.encode(comes, forKey: .comes); try c.encode(comesWords, forKey: .comesWords)
        try c.encode(pickup, forKey: .pickup); try c.encode(sends, forKey: .sends); try c.encode(place, forKey: .place)
        try c.encodeIfPresent(price, forKey: .price); try c.encodeIfPresent(lowest, forKey: .lowest); try c.encodeIfPresent(freight, forKey: .freight); try c.encodeIfPresent(newPrice, forKey: .newPrice)
        try c.encodeIfPresent(paid, forKey: .paid); try c.encodeIfPresent(boughtAt, forKey: .boughtAt); try c.encode(boughtFrom, forKey: .boughtFrom); try c.encode(fromMark, forKey: .fromMark)
        try c.encode(sites, forKey: .sites); try c.encode(up, forKey: .up); try c.encode(down, forKey: .down); try c.encode(fees, forKey: .fees)
        try c.encode(words, forKey: .words); try c.encode(wordsFor, forKey: .wordsFor); try c.encode(salesOut, forKey: .salesOut); try c.encode(salesIn, forKey: .salesIn)
        try c.encode(ownAd, forKey: .ownAd); try c.encode(ownAdFor, forKey: .ownAdFor)
        try c.encode(serial, forKey: .serial); try c.encode(parcel, forKey: .parcel); try c.encodeIfPresent(sentAt, forKey: .sentAt)
        try c.encodeIfPresent(sold, forKey: .sold); try c.encodeIfPresent(soldAt, forKey: .soldAt); try c.encode(soldSite, forKey: .soldSite); try c.encode(soldTo, forKey: .soldTo); try c.encodeIfPresent(soldFee, forKey: .soldFee); try c.encodeIfPresent(soldFreight, forKey: .soldFreight)
        try e.write(extra)
    }
    public var isBlank: Bool { title.trimmed.isEmpty && model.trimmed.isEmpty }
    public var name: String { let t = title.trimmed, m = model.trimmed; return !t.isEmpty ? String(t.prefix(80)) : m.isEmpty ? "New sale" : m }
    public var kinds: SaleKind { SaleKind(rawValue: kind) ?? .other }
    public var conditions: Condition { Condition(rawValue: condition) ?? .open }
    public var worksHow: Works { Works(rawValue: works) ?? .open }
    /// How many of the five questions are not answered yet.
    public var open: Int { [conditions == .open, worksHow == .open, faults.isEmpty && faultWords.trimmed.isEmpty, comes.isEmpty && comesWords.trimmed.isEmpty, !pickup && !sends].filter { $0 }.count }
    /// The same thing as something to look for: its sold prices are found with the same rules.
    public var asThing: Thing {
        var t = Thing(id: id, describe: title, model: model, newPrice: newPrice, sites: [Site.tradera.id], now: meta.createdAt)
        t.ownWords = words; t.ownWordsFor = wordsFor; t.salesOut = salesOut; t.salesIn = salesIn
        return t
    }
    /// A tap on an answer: "None" and the others put each other out.
    public static func toggled(_ list: [String], _ id: String, none: String) -> [String] {
        if list.contains(id) { return list.filter { $0 != id } }
        return id == none ? [id] : list.filter { $0 != none } + [id]
    }
}

/// Somebody who wrote about a sale.
public struct Buyer: Record, Sendable {
    public static let kindName = "Buyer"
    public enum Answer: String, Sendable { case open = "", reserved, no }
    public var id: String
    public var meta: Meta
    public var extra: Extra = [:]
    public var saleID: String
    public var name = "", site = "", offer: Int?, comesAt: Date?, note = ""
    /// An `Answer` raw value, and since when.
    public var answer = "", answerAt: Date?
    public init(id: String = newID("buyer"), saleID: String, name: String = "", site: String = "", offer: Int? = nil, now: Date = .stamp) {
        self.id = id; meta = Meta(now: now); self.saleID = saleID; self.name = name; self.site = site; self.offer = offer
    }
    enum CodingKeys: String, CodingKey, CaseIterable { case id, meta, saleID, name, site, offer, comesAt, note, answer, answerAt }
    public init(from d: Decoder) throws {
        let c = try d.container(keyedBy: CodingKeys.self)
        id = try c.decode(String.self, forKey: .id); meta = try c.get(.meta, Meta(now: Date(timeIntervalSince1970: 0))); saleID = try c.decode(String.self, forKey: .saleID)
        name = try c.get(.name, ""); site = try c.get(.site, ""); offer = try c.opt(.offer); comesAt = try c.opt(.comesAt); note = try c.get(.note, "")
        answer = try c.get(.answer, ""); answerAt = try c.opt(.answerAt)
        extra = try d.extra(besides: CodingKeys.self)
    }
    public func encode(to e: Encoder) throws {
        var c = e.container(keyedBy: CodingKeys.self)
        try c.encode(id, forKey: .id); try c.encode(meta, forKey: .meta); try c.encode(saleID, forKey: .saleID); try c.encode(name, forKey: .name); try c.encode(site, forKey: .site)
        try c.encodeIfPresent(offer, forKey: .offer); try c.encodeIfPresent(comesAt, forKey: .comesAt); try c.encode(note, forKey: .note)
        try c.encode(answer, forKey: .answer); try c.encodeIfPresent(answerAt, forKey: .answerAt)
        try e.write(extra)
    }
    public var answered: Answer { Answer(rawValue: answer) ?? .open }
    public var title: String { name.trimmed.isEmpty ? "A buyer" : name.trimmed }
}

/// One photo of a sale. The picture itself is a file of its own beside the shared file, named by the id.
public struct Photo: Record, Sendable {
    public static let kindName = "Photo"
    public var id: String
    public var meta: Meta
    public var extra: Extra = [:]
    public var saleID: String
    /// A `Shot` raw value.
    public var shot: String
    /// What can be read on it (`Readable` raw values); nil = not looked at yet.
    public var reads: [String]?
    /// His own word on whether it goes into the ad; nil = the app decides.
    public var inAd: Bool?
    public init(id: String = newID("photo"), saleID: String, shot: Shot, now: Date = .stamp) { self.id = id; meta = Meta(now: now); self.saleID = saleID; self.shot = shot.rawValue }
    enum CodingKeys: String, CodingKey, CaseIterable { case id, meta, saleID, shot, reads, inAd }
    public init(from d: Decoder) throws {
        let c = try d.container(keyedBy: CodingKeys.self)
        id = try c.decode(String.self, forKey: .id); meta = try c.get(.meta, Meta(now: Date(timeIntervalSince1970: 0))); saleID = try c.decode(String.self, forKey: .saleID)
        shot = try c.get(.shot, Shot.extra.rawValue); reads = try c.opt(.reads); inAd = try c.opt(.inAd)
        extra = try d.extra(besides: CodingKeys.self)
    }
    public func encode(to e: Encoder) throws {
        var c = e.container(keyedBy: CodingKeys.self)
        try c.encode(id, forKey: .id); try c.encode(meta, forKey: .meta); try c.encode(saleID, forKey: .saleID); try c.encode(shot, forKey: .shot)
        try c.encodeIfPresent(reads, forKey: .reads); try c.encodeIfPresent(inAd, forKey: .inAd)
        try e.write(extra)
    }
    public var kind: Shot { Shot(rawValue: shot) ?? .extra }
    public var warnings: [Readable] { (reads ?? []).compactMap(Readable.init(rawValue:)) }
    /// Proof, and photos on which something private can be read, stay out until he says otherwise. So does one nobody has looked at.
    public var goesInAd: Bool { inAd ?? (!kind.isProof && reads != nil && warnings.isEmpty) }
    /// The picture's file. Only letters, digits, "_" and "-": an id never leads out of the folder.
    public var file: String? { !id.isEmpty && id.allSatisfy { $0.isASCII && ($0.isLetter || $0.isNumber || $0 == "_" || $0 == "-") } ? id + ".jpg" : nil }
}

/// Something private that can be read on a photo.
public enum Readable: String, CaseIterable, Sendable {
    case serial, address, phone, mail, person, plate
    public var title: String { switch self { case .serial: "a serial number"; case .address: "an address"; case .phone: "a phone number"; case .mail: "an e-mail address"; case .person: "a personal number"; case .plate: "a number plate" } }
    private static let rules: [(Readable, String)] = [
        (.serial, #"(?i)\b(serial(\s?(no|number|nr))?|serienr|serienummer|s/n|sn|imei|meid)\b\W{0,4}[a-z0-9][a-z0-9\- ]{5,}"#), (.serial, #"(?<!\d)\d{2}[ -]?\d{6}[ -]?\d{6}[ -]?\d(?!\d)"#),
        (.address, #"(?i)\b[\p{L}]{2,}(gatan|vägen|gränd|gränden|stigen|allén|backen|torget|plan|väg|gata)\s+\d{1,4}\b"#), (.address, #"(?i)\b\p{L}{2,}\s(gatan|vägen|gränd|gränden|stigen|allén|backen|torget|väg|gata)\s+\d{1,4}\b"#), (.address, #"\b(?:SE?-?\s?)?\d{3}\s\d{2}\s+\p{Lu}\p{L}{2,}"#),
        (.person, #"(?<!\d)(19|20)?\d{2}(0[1-9]|1[0-2])([0-2]\d|3[01])[-+]\d{4}(?!\d)"#), (.phone, #"(?<!\d)(\+46|0046|0)\s?(\(0\))?\s?7[02369]([\s-]?\d){7}(?!\d)"#), (.phone, #"(?<![\d-])0\d{1,3}\s?-\s?\d{2,3}(\s?\d{2,3}){1,3}(?![\d-])"#), (.phone, #"(?<!\d)0[1-9]\d{0,2}(\s\d{2,3}){3}(?!\d)"#), (.phone, #"(?<!\d)08\d{7,8}(?!\d)"#), (.phone, #"(\+46|(?<!\d)0046)\s?(\(0\))?\s?\d{1,3}([\s-]?\d{2,3}){2,4}(?!\d)"#), (.mail, #"(?i)[a-z0-9._%+-]+@[a-z0-9.-]+\.[a-z]{2,}"#), (.plate, #"(?<![\p{L}\d])[A-HJ-PR-UW-Z]{3}\s?\d{2}[\dA-HJ-NPR-UW-Z](?![\p{L}\d])"#),
    ]
    private static func isPhone(_ s: String) -> Bool { s.filter(\.isNumber).count >= 8 && s.range(of: #"^\d{1,2}\s?-\s?\d{2}\s?-?\s?(19|20)\d{2}$"#, options: .regularExpression) == nil }
    private static func isPerson(_ s: String) -> Bool {
        guard s.count == 10 || (s.count == 12 && (s.hasPrefix("19") || s.hasPrefix("20"))) else { return false }
        let d = s.suffix(10).compactMap(\.wholeNumberValue)
        guard d.count == 10, (1...12).contains(d[2] * 10 + d[3]), (1...31).contains(d[4] * 10 + d[5]) else { return false }
        return d.enumerated().reduce(0) { $0 + ($1.offset % 2 == 0 ? $1.element * 2 / 10 + $1.element * 2 % 10 : $1.element) } % 10 == 0
    }
    /// `lines` as the device read them. A single line that is nothing but a plate counts as one, not "ABC 123" in a sentence.
    public static func found(_ lines: [String]) -> [Readable] {
        var out: [Readable] = []
        for (kind, pattern) in rules where !out.contains(kind) {
            if lines.contains(where: { l in
                // "02-2024" on a type label is a date, "045-1234" a part number.
                if kind == .phone {
                    var rest = l[...]
                    while let r = rest.range(of: pattern, options: .regularExpression) {
                        if isPhone(String(l[r])) { return true }
                        rest = l[r.upperBound...]
                    }
                    return false
                }
                guard let r = l.range(of: pattern, options: .regularExpression) else { return false }
                return kind != .plate || l[r].count >= l.trimmed.count - 1
            }) { out.append(kind) }
        }
        // A personal number written without its dash: the date and the check digit must both be right.
        if !out.contains(.person), lines.contains(where: { l in l.split { !$0.isNumber }.contains { isPerson(String($0)) } }) { out.append(.person) }
        // The word and the number often stand on two lines.
        if !out.contains(.serial), zip(lines, lines.dropFirst()).contains(where: { ($0 + " " + $1).range(of: rules[0].1, options: .regularExpression) != nil && $1.contains(where: \.isNumber) }) { out.append(.serial) }
        return out
    }
}

public extension ReuseData {
    /// The newest first; the sold ones by the day they were sold.
    var liveSales: [Sale] { sales.filter { !$0.isRemoved }.sorted { ($0.soldAt ?? $0.meta.createdAt, $0.id) > ($1.soldAt ?? $1.meta.createdAt, $1.id) } }
    func sale(_ id: String) -> Sale? { sales.first { $0.id == id && !$0.isRemoved } }
    func buyer(_ id: String) -> Buyer? { buyers.first { $0.id == id && !$0.isRemoved } }
    /// Who has it reserved. Two devices may each have reserved it: the later one counts.
    func reserved(_ saleID: String) -> Buyer? { buyers.filter { !$0.isRemoved && $0.saleID == saleID && $0.answered == .reserved }.max { ($0.answerAt ?? .distantPast, $0.id) < ($1.answerAt ?? .distantPast, $1.id) } }
    /// Reserved first, then the highest offer, then who wrote first; those he said no to last.
    func buyers(of saleID: String) -> [Buyer] {
        let first = reserved(saleID)?.id
        func rank(_ b: Buyer) -> Int { b.id == first ? 0 : b.answered == .no ? 2 : 1 }
        return buyers.filter { !$0.isRemoved && $0.saleID == saleID }.sorted {
            if rank($0) != rank($1) { return rank($0) < rank($1) }
            if ($0.offer ?? 0) != ($1.offer ?? 0) { return ($0.offer ?? 0) > ($1.offer ?? 0) }
            return ($0.meta.createdAt, $0.id) < ($1.meta.createdAt, $1.id)
        }
    }
    func photos(of saleID: String) -> [Photo] { photos.filter { !$0.isRemoved && $0.saleID == saleID }.sorted { ($0.meta.createdAt, $0.id) < ($1.meta.createdAt, $1.id) } }
    func stage(_ s: Sale) -> SaleStage { s.soldAt != nil ? .sold : reserved(s.id) != nil ? .reserved : s.up.isEmpty ? .draft : .forSale }
    /// The sites where he can sell: mResell is a shop that sells to him.
    var sellSites: [Site] { allSites.filter { $0.id != Site.mresell.id } }
    /// What he bought with the app and has no sale yet, the newest first.
    var boughtToSell: [Mark] {
        let have = Set(sales.filter { !$0.isRemoved }.map(\.fromMark))
        return marks.filter { !$0.isRemoved && $0.stands == .bought && !have.contains($0.id) }.sorted { ($0.standAt ?? .distantPast, $0.id) > ($1.standAt ?? .distantPast, $1.id) }
    }
    /// A sale made from an ad marked "bought". The same ad gives the same sale on every device, unless that one was removed.
    func sale(from m: Mark) -> Sale {
        let id = "sale-" + m.id, t = things.first { $0.id == m.thingID }
        var s = Sale(id: sales.contains { $0.id == id } ? newID("sale") : id, title: m.title.trimmed.isEmpty ? t?.title ?? "" : m.title, model: t?.model ?? "", sites: lastSellSites)
        s.fromMark = m.id; s.paid = m.agreed ?? m.price; s.boughtAt = m.standAt; s.newPrice = t?.newPrice
        s.boughtFrom = [m.title, m.seller, m.link].map(\.trimmed).filter { !$0.isEmpty }.joined(separator: "\n")
        return s
    }
    /// A new sale starts with the sites of the last one, else with the three built-in ones.
    var lastSellSites: [String] {
        let known = sellSites.map(\.id), last = sales.filter { !$0.isRemoved }.max { ($0.meta.createdAt, $0.id) < ($1.meta.createdAt, $1.id) }
        let kept = (last?.sites ?? []).filter(known.contains)
        return kept.isEmpty ? [Site.tradera.id, Site.blocket.id, Site.marketplace.id] : kept
    }
}
