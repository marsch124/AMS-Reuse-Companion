import Foundation

/// Where he stands with an ad.
public enum Stand: String, CaseIterable, Identifiable, Sendable {
    case none = "", asked, agreed, bought, gone
    public var id: String { rawValue }
    public var title: String {
        switch self { case .none: "Nothing yet"; case .asked: "Asked"; case .agreed: "Agreed"; case .bought: "Bought"; case .gone: "Gone" }
    }
    public var symbol: String {
        switch self { case .none: "circle.dashed"; case .asked: "bubble.left.fill"; case .agreed: "hands.clap.fill"; case .bought: "bag.fill"; case .gone: "flag.slash.fill" }
    }
}

/// What he has said about one ad of one item: kept, hidden, how far it is. With what the ad said then, because an ad of
/// Tradera's is only in the results as long as the search finds it.
public struct Mark: Record, Sendable {
    public static let kindName = "Mark"
    public var id: String
    public var meta: Meta
    public var extra: Extra = [:]
    public var thingID: String
    /// The id of the `Hit`.
    public var ad: String
    public var kept: Bool
    public var hidden: Bool
    /// A `Stand` raw value, and since when.
    public var stand: String
    public var standAt: Date?
    /// The price that was agreed or paid.
    public var agreed: Int?
    public var note: String
    /// When a task was sent to PARAGON.
    public var taskAt: Date?
    /// The highest bid he chose himself.
    public var bidMost: Int?
    public var title: String
    public var price: Int?
    public var link: String
    public var picture: String
    public var seller: String
    /// The risk it had when he said something about it (a `Risk.Level`), because its text and seller go with it.
    public var risk: Int?

    /// The same ad of the same item has the same mark on every device.
    public static func id(_ thingID: String, _ ad: String) -> String { "mark-\(thingID)-\(ad)" }
    public init(thingID: String, ad: String, now: Date = .stamp) {
        id = Mark.id(thingID, ad); meta = Meta(now: now); self.thingID = thingID; self.ad = ad
        kept = false; hidden = false; stand = ""; note = ""; title = ""; link = ""; picture = ""; seller = ""
    }
    enum CodingKeys: String, CodingKey, CaseIterable { case id, meta, thingID, ad, kept, hidden, stand, standAt, agreed, note, taskAt, bidMost, title, price, link, picture, seller, risk }
    public init(from d: Decoder) throws {
        let c = try d.container(keyedBy: CodingKeys.self)
        id = try c.decode(String.self, forKey: .id)
        meta = try c.get(.meta, Meta(now: Date(timeIntervalSince1970: 0)))
        thingID = try c.decode(String.self, forKey: .thingID); ad = try c.decode(String.self, forKey: .ad)
        kept = try c.get(.kept, false); hidden = try c.get(.hidden, false); stand = try c.get(.stand, ""); standAt = try c.opt(.standAt)
        agreed = try c.opt(.agreed); note = try c.get(.note, ""); taskAt = try c.opt(.taskAt); bidMost = try c.opt(.bidMost)
        title = try c.get(.title, ""); price = try c.opt(.price); link = try c.get(.link, ""); picture = try c.get(.picture, ""); seller = try c.get(.seller, ""); risk = try c.opt(.risk)
        extra = try d.extra(besides: CodingKeys.self)
    }
    public func encode(to e: Encoder) throws {
        var c = e.container(keyedBy: CodingKeys.self)
        try c.encode(id, forKey: .id); try c.encode(meta, forKey: .meta); try c.encode(thingID, forKey: .thingID); try c.encode(ad, forKey: .ad)
        try c.encode(kept, forKey: .kept); try c.encode(hidden, forKey: .hidden); try c.encode(stand, forKey: .stand); try c.encodeIfPresent(standAt, forKey: .standAt)
        try c.encodeIfPresent(agreed, forKey: .agreed); try c.encode(note, forKey: .note); try c.encodeIfPresent(taskAt, forKey: .taskAt); try c.encodeIfPresent(bidMost, forKey: .bidMost)
        try c.encode(title, forKey: .title); try c.encodeIfPresent(price, forKey: .price); try c.encode(link, forKey: .link); try c.encode(picture, forKey: .picture); try c.encode(seller, forKey: .seller); try c.encodeIfPresent(risk, forKey: .risk)
        try e.write(extra)
    }
    public var stands: Stand { Stand(rawValue: stand) ?? .none }
    /// He is following this ad: it stays in the list on top, also when the search does not find it any more.
    public var follows: Bool { !hidden && (kept || [.asked, .agreed, .bought].contains(stands)) }
    /// Nothing is said any more.
    public var isEmpty: Bool { !kept && !hidden && stands == .none && note.trimmed.isEmpty && agreed == nil && taskAt == nil && bidMost == nil }
}

/// How he would pay for an ad from another site.
public enum Payment: String, CaseIterable, Identifiable, Sendable {
    /// He has not answered yet.
    case open = ""
    case unsaid, meet, protected, first
    public var id: String { rawValue }
    public var title: String {
        switch self { case .open: "Not answered"; case .unsaid: "Not said yet"; case .meet: "When we meet"; case .protected: "Through the site, protected"; case .first: "Swish first" }
    }
    public static let answers: [Payment] = [.unsaid, .meet, .protected, .first]
}

/// What a shop shows about itself; nil = not answered.
public struct ShopCheck: Equatable, Sendable {
    public var number: Bool?, address: Bool?, card: Bool?
    public init(number: Bool? = nil, address: Bool? = nil, card: Bool? = nil) { self.number = number; self.address = address; self.card = card }
}

/// What the app needs to know about an ad it cannot read. Asked one at a time on the ad's card.
public enum Question: String, CaseIterable, Identifiable, Sendable {
    case seller, shopNumber, shopAddress, shopCard, pay, meet
    public var id: String { rawValue }
    public var text: String {
        switch self {
        case .seller: "Who sells it?"
        case .shopNumber: "Does the shop show a company number?"
        case .shopAddress: "Does it show an address?"
        case .shopCard: "Can you pay by card or invoice?"
        case .pay: "How do you pay?"
        case .meet: "Can you see it first?"
        }
    }
    /// The answers, each as it stands on its button.
    public var answers: [String] {
        switch self {
        case .seller: SellerKind.answers.map(\.title)
        case .pay: Payment.answers.map(\.title)
        default: ["Yes", "No"]
        }
    }
}

public extension Find {
    /// How he pays. A device on 0.2 only knows the switch "Wants payment first": what it says there counts.
    var payment: Payment {
        get { wantsPaymentFirst ? .first : pay == Payment.first.rawValue ? .open : Payment(rawValue: pay) ?? .open }
        set { pay = newValue.rawValue; wantsPaymentFirst = newValue == .first; if newValue == .meet { canMeet = true; cannotMeet = false } }
    }
    var meets: Bool? {
        get { canMeet ? true : cannotMeet ? false : nil }
        set { canMeet = newValue == true; cannotMeet = newValue == false; if newValue == false, payment == .meet { payment = .open } }
    }
    var shop: ShopCheck { ShopCheck(number: shopNumber, address: shopAddress, card: shopCard) }
    /// The shop the app itself knows by its address: nothing has to be asked.
    var isKnownShop: Bool { knownSeller == .shop && ReuseData().site(ofLink: link)?.id == Site.mresell.id }
    /// What is not answered yet, the next one first.
    var questions: [Question] {
        if knownSeller == .shop {
            if isKnownShop { return [] }
            return [shopNumber == nil ? .shopNumber : nil, shopAddress == nil ? .shopAddress : nil, shopCard == nil ? .shopCard : nil].compactMap { $0 }
        }
        return [knownSeller == .unknown ? .seller : nil, payment == .open ? .pay : nil, meets == nil ? .meet : nil].compactMap { $0 }
    }
    mutating func answer(_ q: Question, _ i: Int) {
        switch q {
        case .seller: if SellerKind.answers.indices.contains(i) { seller = SellerKind.answers[i].rawValue }
        case .pay: if Payment.answers.indices.contains(i) { payment = Payment.answers[i] }
        case .shopNumber: shopNumber = i == 0
        case .shopAddress: shopAddress = i == 0
        case .shopCard: shopCard = i == 0
        case .meet: meets = i == 0
        }
    }
}
