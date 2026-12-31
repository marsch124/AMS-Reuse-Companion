import Foundation

// Everything AMS Reuse Companion stores. One file in iCloud (`reuse.json`), merged record by record.
// 🚨 A new stored field anywhere in here: raise `ReuseData.currentFormat` by one in the same version (0.1 then stops
// saving, because it would drop the field) and leave `ReuseData.leastFormat` alone: from 0.2 on every version keeps what
// it does not know. Raise `leastFormat` only when the MEANING of something old changes, because that locks older devices.
// 🚨 Nothing real ever lives in this repository: every example, test and picture uses invented values.

/// What every record carries.
public struct Meta: Codable, Equatable, Sendable {
    public var createdAt: Date
    public var modifiedAt: Date
    /// Removed records stay as a tombstone so the removal reaches the other devices.
    public var deletedAt: Date?
    /// When each field was last changed (since 0.3), so that two devices' changes to different fields both stay.
    public var fields: [String: Date] = [:]
    /// The moment of the last change by a version that keeps `fields`. Not the same as `modifiedAt` = a device on 0.2 changed it since.
    public var stampedAt: Date?
    public var extra: Extra = [:]
    public init(now: Date = .stamp) { createdAt = now; modifiedAt = now; deletedAt = nil; stampedAt = now }
    /// Changed last by 0.2, which cannot say which fields it changed.
    public var isOldChange: Bool { stampedAt != modifiedAt }
    /// All fields without a time of their own.
    public static let all = "*"
    /// When a field was last changed, as far as anybody knows.
    public func changed(_ field: String) -> Date? { fields[field] ?? fields[Meta.all] }
    /// Every change goes through here. What 0.2 changed before counts, field by field, as changed at that moment.
    public mutating func move(to at: Date) {
        if isOldChange { let old = modifiedAt; fields = fields.mapValues { max($0, old) }; fields[Meta.all] = old }
        modifiedAt = at; stampedAt = at
    }
    enum CodingKeys: String, CodingKey, CaseIterable { case createdAt, modifiedAt, deletedAt, fields, stampedAt }
    public init(from d: Decoder) throws {
        let c = try d.container(keyedBy: CodingKeys.self)
        createdAt = try c.get(.createdAt, Date(timeIntervalSince1970: 0))
        modifiedAt = try c.get(.modifiedAt, createdAt)
        deletedAt = try c.opt(.deletedAt); fields = try c.get(.fields, [:]); stampedAt = try c.opt(.stampedAt)
        extra = try d.extra(besides: CodingKeys.self)
    }
    public func encode(to e: Encoder) throws {
        var c = e.container(keyedBy: CodingKeys.self)
        try c.encode(createdAt, forKey: .createdAt); try c.encode(modifiedAt, forKey: .modifiedAt); try c.encodeIfPresent(deletedAt, forKey: .deletedAt)
        if !fields.isEmpty { try c.encode(fields, forKey: .fields) }
        try c.encodeIfPresent(stampedAt, forKey: .stampedAt)
        try e.write(extra)
    }
    public mutating func touch(_ now: Date = .stamp) { move(to: now) }
}

// MARK: - A thing he wants to buy

public struct Thing: Record, Sendable {
    public static let kindName = "Thing"
    public var id: String
    public var meta: Meta
    /// What a newer version of the app added: kept and written back untouched.
    public var extra: Extra = [:]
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
    /// The search words he chose himself, and the item's own words they were made from: when those change, his are out of date.
    public var ownWords = "", ownWordsFor = ""
    /// Sales he took out of the usual price, and ones he put in although the app leaves them out.
    public var salesOut: [Int] = [], salesIn: [Int] = []

    public init(id: String = newID("thing"), describe: String = "", model: String = "", yearFrom: Int? = nil, other: String = "",
                priceFrom: Int? = nil, priceTo: Int? = nil, newPrice: Int? = nil, projectID: String? = nil, projectTitle: String = "",
                sites: [String] = Site.builtIn.map(\.id), now: Date = .stamp) {
        self.id = id; meta = Meta(now: now); self.describe = describe; self.model = model; self.yearFrom = yearFrom; self.other = other
        self.priceFrom = priceFrom; self.priceTo = priceTo; self.newPrice = newPrice; self.projectID = projectID; self.projectTitle = projectTitle; self.sites = sites
    }
    enum CodingKeys: String, CodingKey, CaseIterable { case id, meta, describe, model, yearFrom, other, priceFrom, priceTo, newPrice, projectID, projectTitle, sites, ownWords, ownWordsFor, salesOut, salesIn }
    public init(from d: Decoder) throws {
        let c = try d.container(keyedBy: CodingKeys.self)
        id = try c.decode(String.self, forKey: .id)
        meta = try c.get(.meta, Meta(now: Date(timeIntervalSince1970: 0)))
        describe = try c.get(.describe, ""); model = try c.get(.model, ""); yearFrom = try c.opt(.yearFrom); other = try c.get(.other, "")
        priceFrom = try c.opt(.priceFrom); priceTo = try c.opt(.priceTo); newPrice = try c.opt(.newPrice)
        projectID = try c.opt(.projectID); projectTitle = try c.get(.projectTitle, "")
        sites = try c.get(.sites, Site.builtIn.map(\.id))
        ownWords = try c.get(.ownWords, ""); ownWordsFor = try c.get(.ownWordsFor, ""); salesOut = try c.get(.salesOut, []); salesIn = try c.get(.salesIn, [])
        extra = try d.extra(besides: CodingKeys.self)
    }
    public func encode(to e: Encoder) throws {
        var c = e.container(keyedBy: CodingKeys.self)
        try c.encode(id, forKey: .id); try c.encode(meta, forKey: .meta); try c.encode(describe, forKey: .describe); try c.encode(model, forKey: .model)
        try c.encodeIfPresent(yearFrom, forKey: .yearFrom); try c.encode(other, forKey: .other)
        try c.encodeIfPresent(priceFrom, forKey: .priceFrom); try c.encodeIfPresent(priceTo, forKey: .priceTo); try c.encodeIfPresent(newPrice, forKey: .newPrice)
        try c.encodeIfPresent(projectID, forKey: .projectID); try c.encode(projectTitle, forKey: .projectTitle); try c.encode(sites, forKey: .sites)
        try c.encode(ownWords, forKey: .ownWords); try c.encode(ownWordsFor, forKey: .ownWordsFor); try c.encode(salesOut, forKey: .salesOut); try c.encode(salesIn, forKey: .salesIn)
        try e.write(extra)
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
    case unknown, rated, unrated, new, shop
    /// What he can answer; `unknown` means he has not answered yet.
    public static let answers: [SellerKind] = [.rated, .unrated, .new, .shop]
    public var id: String { rawValue }
    public var title: String {
        switch self {
        case .unknown: "Not answered"
        case .unrated: "No rating shown"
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
    /// What a newer version of the app added: kept and written back untouched.
    public var extra: Extra = [:]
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
    /// The ad's own words, as he pasted them.
    public var text = ""
    /// A `Payment` raw value. "Swish first" also stands in `wantsPaymentFirst`, the only one 0.2 knows.
    public var pay = ""
    /// He said no to "Can you see it first?".
    public var cannotMeet = false
    /// What a shop shows; nil = not answered.
    public var shopNumber: Bool?, shopAddress: Bool?, shopCard: Bool?

    public init(id: String = newID("find"), thingID: String, title: String = "", price: Int? = nil, link: String = "", site: String = Site.blocket.id,
                seller: SellerKind = .unknown, wantsPaymentFirst: Bool = false, canMeet: Bool = false, now: Date = .stamp) {
        self.id = id; meta = Meta(now: now); self.thingID = thingID; self.title = title; self.price = price; self.link = link; self.site = site
        self.seller = seller.rawValue; self.wantsPaymentFirst = wantsPaymentFirst; self.canMeet = canMeet
    }
    enum CodingKeys: String, CodingKey, CaseIterable { case id, meta, thingID, title, price, link, site, seller, wantsPaymentFirst, canMeet, text, pay, cannotMeet, shopNumber, shopAddress, shopCard }
    public init(from d: Decoder) throws {
        let c = try d.container(keyedBy: CodingKeys.self)
        id = try c.decode(String.self, forKey: .id)
        meta = try c.get(.meta, Meta(now: Date(timeIntervalSince1970: 0)))
        thingID = try c.decode(String.self, forKey: .thingID)
        title = try c.get(.title, ""); price = try c.opt(.price); link = try c.get(.link, ""); site = try c.get(.site, "")
        seller = try c.get(.seller, SellerKind.unknown.rawValue)
        wantsPaymentFirst = try c.get(.wantsPaymentFirst, false); canMeet = try c.get(.canMeet, false)
        text = try c.get(.text, ""); pay = try c.get(.pay, ""); cannotMeet = try c.get(.cannotMeet, false)
        shopNumber = try c.opt(.shopNumber); shopAddress = try c.opt(.shopAddress); shopCard = try c.opt(.shopCard)
        extra = try d.extra(besides: CodingKeys.self)
    }
    public func encode(to e: Encoder) throws {
        var c = e.container(keyedBy: CodingKeys.self)
        try c.encode(id, forKey: .id); try c.encode(meta, forKey: .meta); try c.encode(thingID, forKey: .thingID); try c.encode(title, forKey: .title)
        try c.encodeIfPresent(price, forKey: .price); try c.encode(link, forKey: .link); try c.encode(site, forKey: .site); try c.encode(seller, forKey: .seller)
        try c.encode(wantsPaymentFirst, forKey: .wantsPaymentFirst); try c.encode(canMeet, forKey: .canMeet)
        try c.encode(text, forKey: .text); try c.encode(pay, forKey: .pay); try c.encode(cannotMeet, forKey: .cannotMeet)
        try c.encodeIfPresent(shopNumber, forKey: .shopNumber); try c.encodeIfPresent(shopAddress, forKey: .shopAddress); try c.encodeIfPresent(shopCard, forKey: .shopCard)
        try e.write(extra)
    }
    /// Takes in what he pasted. Another ad's link means another ad: nothing of the one before stays.
    public mutating func take(_ r: AdText.Read, sites: ReuseData) {
        if let l = r.link {
            if !link.trimmed.isEmpty, Web.url(link)?.absoluteString != Web.url(l)?.absoluteString {
                title = ""; price = nil; seller = SellerKind.unknown.rawValue; wantsPaymentFirst = false; canMeet = false
                text = ""; pay = ""; cannotMeet = false; shopNumber = nil; shopAddress = nil; shopCard = nil
            }
            link = l; site = sites.site(ofLink: l)?.id ?? Site.other
        }
        if let p = r.price { price = p }
        if let t = r.title { title = t }
        if let t = r.text { text = t }
    }
    public var knownSeller: SellerKind { SellerKind(rawValue: seller) ?? .unknown }
}

// MARK: - A site

/// A place to look. Tradera is searched inside the app; every other one is opened with the search filled in.
public struct Site: Record, Sendable {
    public static let kindName = "Site"
    /// What stands in an address where the search words go.
    public static let mark = "{words}"
    /// The id an ad carries when its address belongs to no site in the list.
    public static let other = "other"
    public var id: String
    public var meta: Meta
    /// What a newer version of the app added: kept and written back untouched.
    public var extra: Extra = [:]
    public var name: String
    /// The address of a search, with `{words}` where the words go.
    public var address: String

    public init(id: String = newID("site"), name: String, address: String, now: Date = .stamp) {
        self.id = id; meta = Meta(now: now); self.name = name; self.address = address
    }
    enum CodingKeys: String, CodingKey, CaseIterable { case id, meta, name, address }
    public init(from d: Decoder) throws {
        let c = try d.container(keyedBy: CodingKeys.self)
        id = try c.decode(String.self, forKey: .id)
        meta = try c.get(.meta, Meta(now: Date(timeIntervalSince1970: 0)))
        name = try c.get(.name, ""); address = try c.get(.address, "")
        extra = try d.extra(besides: CodingKeys.self)
    }
    public func encode(to e: Encoder) throws {
        var c = e.container(keyedBy: CodingKeys.self)
        try c.encode(id, forKey: .id); try c.encode(meta, forKey: .meta); try c.encode(name, forKey: .name); try c.encode(address, forKey: .address)
        try e.write(extra)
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
    public static let currentFormat = 3
    /// The oldest format whose meaning this version still writes.
    public static let leastFormat = 1
    public var format: Int
    /// The lowest format a version must know to be allowed to write this file; nil = `format` itself (files of 0.1).
    public var least: Int?
    /// Whole parts of the file a newer version added: kept and written back untouched.
    public var extra: Extra = [:]
    public var things: [Thing]
    public var finds: [Find]
    /// Only the sites he added; the four built-in ones are part of the app.
    public var sites: [Site]
    /// What he said about single ads (since 0.3).
    public var marks: [Mark]
    /// What he sells, who wrote about it, and the photos (since 0.4).
    public var sales: [Sale]
    public var buyers: [Buyer]
    public var photos: [Photo]
    /// Entries this version cannot read, kept exactly as they are.
    public var unreadableThings: [JSONValue] = []
    public var unreadableFinds: [JSONValue] = []
    public var unreadableSites: [JSONValue] = []
    public var unreadableMarks: [JSONValue] = []
    public var unreadableSales: [JSONValue] = []
    public var unreadableBuyers: [JSONValue] = []
    public var unreadablePhotos: [JSONValue] = []

    public init(things: [Thing] = [], finds: [Find] = [], sites: [Site] = [], marks: [Mark] = [], sales: [Sale] = [], buyers: [Buyer] = [], photos: [Photo] = []) {
        format = ReuseData.currentFormat; least = ReuseData.leastFormat; self.things = things; self.finds = finds; self.sites = sites; self.marks = marks; self.sales = sales; self.buyers = buyers; self.photos = photos
    }
    enum CodingKeys: String, CodingKey, CaseIterable { case format, least, things, finds, sites, marks, sales, buyers, photos }
    public init(from d: Decoder) throws {
        let c = try d.container(keyedBy: CodingKeys.self)
        format = try c.get(.format, 1); least = try c.opt(.least)
        extra = try d.extra(besides: CodingKeys.self)
        let t: (items: [Thing], unreadable: [JSONValue]) = try c.lossy(.things)
        let f: (items: [Find], unreadable: [JSONValue]) = try c.lossy(.finds)
        let s: (items: [Site], unreadable: [JSONValue]) = try c.lossy(.sites)
        let m: (items: [Mark], unreadable: [JSONValue]) = try c.lossy(.marks)
        let sa: (items: [Sale], unreadable: [JSONValue]) = try c.lossy(.sales)
        let b: (items: [Buyer], unreadable: [JSONValue]) = try c.lossy(.buyers)
        let p: (items: [Photo], unreadable: [JSONValue]) = try c.lossy(.photos)
        marks = m.items; unreadableMarks = m.unreadable
        sales = sa.items; unreadableSales = sa.unreadable; buyers = b.items; unreadableBuyers = b.unreadable; photos = p.items; unreadablePhotos = p.unreadable
        things = t.items; unreadableThings = t.unreadable
        finds = f.items; unreadableFinds = f.unreadable
        sites = s.items; unreadableSites = s.unreadable
    }
    public func encode(to e: Encoder) throws {
        var c = e.container(keyedBy: CodingKeys.self)
        try c.encode(format, forKey: .format); try c.encodeIfPresent(least, forKey: .least)
        try e.write(extra)
        var t = c.nestedUnkeyedContainer(forKey: .things)
        for x in things { try t.encode(x) }; for x in unreadableThings { try t.encode(x) }
        var f = c.nestedUnkeyedContainer(forKey: .finds)
        for x in finds { try f.encode(x) }; for x in unreadableFinds { try f.encode(x) }
        var s = c.nestedUnkeyedContainer(forKey: .sites)
        for x in sites { try s.encode(x) }; for x in unreadableSites { try s.encode(x) }
        var m = c.nestedUnkeyedContainer(forKey: .marks)
        for x in marks { try m.encode(x) }; for x in unreadableMarks { try m.encode(x) }
        var sa = c.nestedUnkeyedContainer(forKey: .sales)
        for x in sales { try sa.encode(x) }; for x in unreadableSales { try sa.encode(x) }
        var b = c.nestedUnkeyedContainer(forKey: .buyers)
        for x in buyers { try b.encode(x) }; for x in unreadableBuyers { try b.encode(x) }
        var p = c.nestedUnkeyedContainer(forKey: .photos)
        for x in photos { try p.encode(x) }; for x in unreadablePhotos { try p.encode(x) }
    }

    /// A file only a newer version understands: this version shows it but never writes over it. A newer file that says
    /// this version may write it (`least`) is written, with everything unknown kept.
    public var isFromNewerVersion: Bool { (least ?? format) > ReuseData.currentFormat }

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
    /// What he said about the ads of an item, by the ad.
    public func marks(of thingID: String) -> [String: Mark] {
        Dictionary(marks.filter { !$0.isRemoved && $0.thingID == thingID }.map { ($0.ad, $0) }, uniquingKeysWith: { a, _ in a })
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

    /// The site a false address pretends to be: he chose the site and the address is somebody else's, or the address
    /// carries the site's name ("blocket-betalning.com"). Only the address is read, never the page.
    public func falseSite(link: String, site id: String) -> FalseSite? {
        guard let url = Web.url(link), let host = url.host?.lowercased() else { return nil }
        // A site he knows, only another one than chosen: a slip, not a trick.
        if site(ofLink: link) != nil { return nil }
        let shown = (url.user ?? "") + " " + host
        for (word, name) in [("blocket", "Blocket"), ("tradera", "Tradera"), ("facebook", "Marketplace"), ("marketplace", "Marketplace"), ("mresell", "mResell")] where shown.lowercased().contains(word) { return FalseSite(name, pretends: true) }
        // Only another address than the chosen site has: 0.1 also saved unknown addresses as Blocket.
        return site(id).map { FalseSite($0.name, pretends: false) }
    }
    /// The sites a new item starts with: those of the item changed last, without sites that are gone.
    public var lastSites: [String] {
        let known = Set(allSites.map(\.id))
        let last = things.filter { !$0.isRemoved && !$0.isBlank }.max { ($0.meta.modifiedAt, $0.id) < ($1.meta.modifiedAt, $1.id) }
        let kept = (last?.sites ?? []).filter(known.contains)
        return kept.isEmpty ? Site.builtIn.map(\.id) : kept
    }

    /// Two copies of the file become one: of each record the newest change of every field stays.
    public static func merged(_ a: ReuseData, _ b: ReuseData) -> ReuseData {
        var out = a
        out.format = max(a.format, b.format)
        out.least = a.least == nil && b.least == nil ? nil : max(a.least ?? a.format, b.least ?? b.format)
        out.extra = a.extra.merging(b.extra) { JSONValue.merged($0, $1) }
        out.things = mergeRecords(a.things, b.things)
        out.finds = mergeRecords(a.finds, b.finds)
        out.sites = mergeRecords(a.sites, b.sites)
        out.marks = mergeRecords(a.marks, b.marks)
        out.sales = mergeRecords(a.sales, b.sales)
        out.buyers = mergeRecords(a.buyers, b.buyers)
        out.photos = mergeRecords(a.photos, b.photos)
        out.unreadableThings = keepOnce(a.unreadableThings + b.unreadableThings)
        out.unreadableFinds = keepOnce(a.unreadableFinds + b.unreadableFinds)
        out.unreadableSites = keepOnce(a.unreadableSites + b.unreadableSites)
        out.unreadableMarks = keepOnce(a.unreadableMarks + b.unreadableMarks)
        out.unreadableSales = keepOnce(a.unreadableSales + b.unreadableSales)
        out.unreadableBuyers = keepOnce(a.unreadableBuyers + b.unreadableBuyers)
        out.unreadablePhotos = keepOnce(a.unreadablePhotos + b.unreadablePhotos)
        return out
    }
    private static func keepOnce(_ list: [JSONValue]) -> [JSONValue] {
        var out: [JSONValue] = []
        for v in list where !out.contains(v) { out.append(v) }
        return out
    }
}
