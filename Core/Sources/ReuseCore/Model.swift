import Foundation

// Everything AMS Reuse Companion stores. One file in iCloud (`reuse.json`), merged record by record.
// 🚨 A new stored field anywhere in here: raise `ReuseData.currentFormat` by one in the same version.
// 🚨 Nothing real ever lives in this repository: every example, test and picture uses invented values.

/// What every record carries.
public struct Meta: Codable, Equatable, Sendable {
    public var createdAt: Date
    public var modifiedAt: Date
    /// Removed records stay as a tombstone so the removal reaches the other devices.
    public var deletedAt: Date?
    public init(now: Date = .stamp) { createdAt = now; modifiedAt = now; deletedAt = nil }
    enum CodingKeys: String, CodingKey { case createdAt, modifiedAt, deletedAt }
    public init(from d: Decoder) throws {
        let c = try d.container(keyedBy: CodingKeys.self)
        createdAt = try c.get(.createdAt, Date(timeIntervalSince1970: 0))
        modifiedAt = try c.get(.modifiedAt, createdAt)
        deletedAt = try c.opt(.deletedAt)
    }
    public mutating func touch(_ now: Date = .stamp) { modifiedAt = now }
}

// MARK: - A thing he wants to buy

public struct Thing: Record, Sendable {
    public static let kindName = "Thing"
    public var id: String
    public var meta: Meta
    /// In his own words.
    public var describe: String
    public var model: String
    /// This year or newer; nil = any.
    public var yearFrom: Int?
    /// Wishes, separated by commas ("16 GB, Swedish keyboard").
    public var other: String
    /// The spending interval, in whole kronor; nil = no limit.
    public var priceFrom: Int?
    public var priceTo: Int?
    public var newPrice: Int?
    /// The PARAGON project its tasks go to (its hidden id and its name when it was chosen).
    public var projectID: String?
    public var projectTitle: String
    /// The ids of the sites that are ticked.
    public var sites: [String]

    public init(id: String = newID("thing"), describe: String = "", model: String = "", yearFrom: Int? = nil, other: String = "",
                priceFrom: Int? = nil, priceTo: Int? = nil, newPrice: Int? = nil, projectID: String? = nil, projectTitle: String = "",
                sites: [String] = Site.builtIn.map(\.id), now: Date = .stamp) {
        self.id = id; meta = Meta(now: now); self.describe = describe; self.model = model; self.yearFrom = yearFrom; self.other = other
        self.priceFrom = priceFrom; self.priceTo = priceTo; self.newPrice = newPrice; self.projectID = projectID; self.projectTitle = projectTitle; self.sites = sites
    }
    enum CodingKeys: String, CodingKey { case id, meta, describe, model, yearFrom, other, priceFrom, priceTo, newPrice, projectID, projectTitle, sites }
    public init(from d: Decoder) throws {
        let c = try d.container(keyedBy: CodingKeys.self)
        id = try c.decode(String.self, forKey: .id)
        meta = try c.get(.meta, Meta(now: Date(timeIntervalSince1970: 0)))
        describe = try c.get(.describe, ""); model = try c.get(.model, ""); yearFrom = try c.opt(.yearFrom); other = try c.get(.other, "")
        priceFrom = try c.opt(.priceFrom); priceTo = try c.opt(.priceTo); newPrice = try c.opt(.newPrice)
        projectID = try c.opt(.projectID); projectTitle = try c.get(.projectTitle, "")
        sites = try c.get(.sites, Site.builtIn.map(\.id))
    }
    /// A short name for menus and headings: the model, else the first words of the description.
    public var title: String {
        let m = model.trimmed
        if !m.isEmpty { return m }
        let words = describe.split(whereSeparator: \.isWhitespace)
        guard !words.isEmpty else { return "New item" }
        return words.prefix(4).joined(separator: " ").trimmingCharacters(in: .punctuationCharacters)
    }
    /// Nothing was typed yet.
    public var isBlank: Bool { describe.trimmed.isEmpty && model.trimmed.isEmpty }
    /// The interval the right way round, also when he typed the larger one first.
    public var interval: (from: Int?, to: Int?) {
        if let a = priceFrom, let b = priceTo, a > b { return (b, a) }
        return (priceFrom, priceTo)
    }
}

// MARK: - A find he added himself

/// What is known about who sells. Tradera's results get theirs from Tradera; for a find he says it.
public enum SellerKind: String, CaseIterable, Identifiable, Sendable {
    case unknown, rated, new, shop
    public var id: String { rawValue }
    public var title: String {
        switch self {
        case .unknown: "No rating shown"
        case .rated: "Good ratings"
        case .new: "New on the site"
        case .shop: "A shop"
        }
    }
}

/// An ad on a site the app cannot search, kept by hand.
public struct Find: Record, Sendable {
    public static let kindName = "Find"
    public var id: String
    public var meta: Meta
    public var thingID: String
    public var title: String
    public var price: Int?
    public var link: String
    /// The id of the site.
    public var site: String
    /// A `SellerKind` raw value.
    public var seller: String
    public var wantsPaymentFirst: Bool
    public var canMeet: Bool

    public init(id: String = newID("find"), thingID: String, title: String = "", price: Int? = nil, link: String = "", site: String = Site.blocket.id,
                seller: SellerKind = .unknown, wantsPaymentFirst: Bool = false, canMeet: Bool = false, now: Date = .stamp) {
        self.id = id; meta = Meta(now: now); self.thingID = thingID; self.title = title; self.price = price; self.link = link; self.site = site
        self.seller = seller.rawValue; self.wantsPaymentFirst = wantsPaymentFirst; self.canMeet = canMeet
    }
    enum CodingKeys: String, CodingKey { case id, meta, thingID, title, price, link, site, seller, wantsPaymentFirst, canMeet }
    public init(from d: Decoder) throws {
        let c = try d.container(keyedBy: CodingKeys.self)
        id = try c.decode(String.self, forKey: .id)
        meta = try c.get(.meta, Meta(now: Date(timeIntervalSince1970: 0)))
        thingID = try c.decode(String.self, forKey: .thingID)
        title = try c.get(.title, ""); price = try c.opt(.price); link = try c.get(.link, ""); site = try c.get(.site, "")
        seller = try c.get(.seller, SellerKind.unknown.rawValue)
        wantsPaymentFirst = try c.get(.wantsPaymentFirst, false); canMeet = try c.get(.canMeet, false)
    }
    public var knownSeller: SellerKind { SellerKind(rawValue: seller) ?? .unknown }
}

// MARK: - A site

/// A place to look. Tradera is searched inside the app; every other one is opened with the search filled in.
public struct Site: Record, Sendable {
    public static let kindName = "Site"
    /// What stands in an address where the search words go.
    public static let mark = "{words}"
    public var id: String
    public var meta: Meta
    public var name: String
    /// The address of a search, with `{words}` where the words go.
    public var address: String

    public init(id: String = newID("site"), name: String, address: String, now: Date = .stamp) {
        self.id = id; meta = Meta(now: now); self.name = name; self.address = address
    }
    enum CodingKeys: String, CodingKey { case id, meta, name, address }
    public init(from d: Decoder) throws {
        let c = try d.container(keyedBy: CodingKeys.self)
        id = try c.decode(String.self, forKey: .id)
        meta = try c.get(.meta, Meta(now: Date(timeIntervalSince1970: 0)))
        name = try c.get(.name, ""); address = try c.get(.address, "")
    }

    private static let start = Date(timeIntervalSince1970: 0)
    public static let tradera = Site(id: "tradera", name: "Tradera", address: "https://www.tradera.com/search?q={words}", now: start)
    public static let blocket = Site(id: "blocket", name: "Blocket", address: "https://www.blocket.se/recommerce/forsale/search?q={words}", now: start)
    public static let marketplace = Site(id: "marketplace", name: "Marketplace", address: "https://www.facebook.com/marketplace/search/?query={words}", now: start)
    public static let mresell = Site(id: "mresell", name: "mResell", address: "https://mresell.se/?s={words}&post_type=product", now: start)
    public static let builtIn = [tradera, blocket, marketplace, mresell]
    public var isBuiltIn: Bool { Site.builtIn.contains { $0.id == id } }
    public var isInApp: Bool { id == Site.tradera.id }

    /// The site's own search page for these words.
    public func search(_ words: String) -> URL? {
        guard !words.trimmed.isEmpty else { return nil }
        var free = CharacterSet.alphanumerics; free.insert(charactersIn: "-._~")
        // Only plain letters and digits stay as they are: å, & and + are written the way an address needs them.
        free.formIntersection(CharacterSet(charactersIn: Unicode.Scalar(0)...Unicode.Scalar(127)))
        guard let safe = words.trimmed.addingPercentEncoding(withAllowedCharacters: free) else { return nil }
        return Web.url(address.replacingOccurrences(of: Site.mark, with: safe))
    }

    /// Makes a site from the address of a search he did there for `word`. nil when the word is not in the address.
    public static func address(from pasted: String, searchedFor word: String) -> String? {
        let w = word.trimmed
        guard !w.isEmpty, let url = Web.url(pasted.trimmed), let host = url.host?.lowercased() else { return nil }
        let text = url.absoluteString
        // Never inside the site's own name ("lampor.se" searched for "lampor").
        guard let hostEnd = text.range(of: host, options: .caseInsensitive)?.upperBound else { return nil }
        guard let hit = text.range(of: w, options: [.caseInsensitive, .backwards], range: hostEnd..<text.endIndex) else { return nil }
        return text.replacingCharacters(in: hit, with: mark)
    }
}

/// Addresses the app may open: web pages only.
public enum Web {
    public static func url(_ text: String) -> URL? {
        var t = text.trimmed
        guard !t.isEmpty, !t.contains(where: \.isWhitespace) else { return nil }
        if !t.contains("://") { t = "https://" + t }
        guard let u = URL(string: t), ["http", "https"].contains(u.scheme?.lowercased() ?? ""), let h = u.host, h.contains(".") else { return nil }
        return u
    }
}

public extension String {
    var trimmed: String { trimmingCharacters(in: .whitespacesAndNewlines) }
}

// MARK: - The file

public struct ReuseData: Codable, Equatable, Sendable {
    /// Raised by one whenever a stored field is added.
    public static let currentFormat = 1
    public var format: Int
    public var things: [Thing]
    public var finds: [Find]
    /// Only the sites he added; the four built-in ones are part of the app.
    public var sites: [Site]
    /// Entries this version cannot read, kept exactly as they are.
    public var unreadableThings: [JSONValue] = []
    public var unreadableFinds: [JSONValue] = []
    public var unreadableSites: [JSONValue] = []

    public init(things: [Thing] = [], finds: [Find] = [], sites: [Site] = []) {
        format = ReuseData.currentFormat; self.things = things; self.finds = finds; self.sites = sites
    }
    enum CodingKeys: String, CodingKey { case format, things, finds, sites }
    public init(from d: Decoder) throws {
        let c = try d.container(keyedBy: CodingKeys.self)
        format = try c.get(.format, 1)
        let t: (items: [Thing], unreadable: [JSONValue]) = try c.lossy(.things)
        let f: (items: [Find], unreadable: [JSONValue]) = try c.lossy(.finds)
        let s: (items: [Site], unreadable: [JSONValue]) = try c.lossy(.sites)
        things = t.items; unreadableThings = t.unreadable
        finds = f.items; unreadableFinds = f.unreadable
        sites = s.items; unreadableSites = s.unreadable
    }
    public func encode(to e: Encoder) throws {
        var c = e.container(keyedBy: CodingKeys.self)
        try c.encode(format, forKey: .format)
        var t = c.nestedUnkeyedContainer(forKey: .things)
        for x in things { try t.encode(x) }; for x in unreadableThings { try t.encode(x) }
        var f = c.nestedUnkeyedContainer(forKey: .finds)
        for x in finds { try f.encode(x) }; for x in unreadableFinds { try f.encode(x) }
        var s = c.nestedUnkeyedContainer(forKey: .sites)
        for x in sites { try s.encode(x) }; for x in unreadableSites { try s.encode(x) }
    }

    /// A file written by a newer version of the app: this version shows it but never writes over it.
    public var isFromNewerVersion: Bool { format > ReuseData.currentFormat }

    /// The newest first.
    public var liveThings: [Thing] {
        things.filter { !$0.isRemoved }.sorted { ($0.meta.createdAt, $0.id) > ($1.meta.createdAt, $1.id) }
    }
    public func thing(_ id: String) -> Thing? { things.first { $0.id == id && !$0.isRemoved } }
    public func find(_ id: String) -> Find? { finds.first { $0.id == id && !$0.isRemoved } }
    /// The newest first.
    public func finds(of thingID: String) -> [Find] {
        finds.filter { !$0.isRemoved && $0.thingID == thingID }.sorted { ($0.meta.createdAt, $0.id) > ($1.meta.createdAt, $1.id) }
    }
    /// The built-in sites, then his own in the order he added them.
    public var allSites: [Site] { Site.builtIn + sites.filter { !$0.isRemoved }.sorted { ($0.meta.createdAt, $0.id) < ($1.meta.createdAt, $1.id) } }
    public func site(_ id: String) -> Site? { allSites.first { $0.id == id } }
    /// The site an ad's address belongs to.
    public func site(ofLink link: String) -> Site? {
        guard let host = Web.url(link)?.host?.lowercased() else { return nil }
        func core(_ h: String) -> String { h.split(separator: ".").suffix(2).joined(separator: ".") }
        if ["fb.com", "fb.me"].contains(core(host)) { return Site.marketplace }
        return allSites.first { s in Web.url(s.address.replacingOccurrences(of: Site.mark, with: "x"))?.host.map { core($0.lowercased()) == core(host) } ?? false }
    }

    /// Two copies of the file become one: the newest change of each record wins.
    public static func merged(_ a: ReuseData, _ b: ReuseData) -> ReuseData {
        var out = a
        out.format = max(a.format, b.format)
        out.things = mergeRecords(a.things, b.things)
        out.finds = mergeRecords(a.finds, b.finds)
        out.sites = mergeRecords(a.sites, b.sites)
        out.unreadableThings = keepOnce(a.unreadableThings + b.unreadableThings)
        out.unreadableFinds = keepOnce(a.unreadableFinds + b.unreadableFinds)
        out.unreadableSites = keepOnce(a.unreadableSites + b.unreadableSites)
        return out
    }
    private static func keepOnce(_ list: [JSONValue]) -> [JSONValue] {
        var out: [JSONValue] = []
        for v in list where !out.contains(v) { out.append(v) }
        return out
    }
}
