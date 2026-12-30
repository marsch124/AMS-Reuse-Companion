import Foundation

// Tradera's official data service (https://api.tradera.com, version 4). Reading only: the app never bids or buys.
// Its licence: sold prices come from here and never from the web pages, each sold price shown links to its item,
// and nothing of it is used to train anything.

/// One ad for sale, as the app shows it.
public struct Listing: Codable, Equatable, Identifiable, Sendable {
    public var id: Int
    public var title: String
    /// The fixed price; nil for an auction without one.
    public var fixedPrice: Int?
    /// The highest bid now, or the first bid it takes; nil when it is no auction.
    public var bid: Int?
    public var bids: Int
    public var ends: Date?
    public var link: String
    public var picture: String?
    public var sellerID: Int
    public var sellerName: String
    public var rating: Double?
    public var isShop: Bool
    public var about: String
    /// More pictures, large (since 0.3; nil in results kept from before).
    public var pictures: [String]?

    /// The price to compare with others: only a fixed one says something.
    public var price: Int? { fixedPrice }
    public init(id: Int, title: String, fixedPrice: Int? = nil, bid: Int? = nil, bids: Int = 0, ends: Date? = nil, link: String = "", picture: String? = nil,
                sellerID: Int = 0, sellerName: String = "", rating: Double? = nil, isShop: Bool = false, about: String = "", pictures: [String]? = nil) {
        self.id = id; self.title = title; self.fixedPrice = fixedPrice; self.bid = bid; self.bids = bids; self.ends = ends; self.link = link; self.picture = picture
        self.sellerID = sellerID; self.sellerName = sellerName; self.rating = rating; self.isShop = isShop; self.about = about; self.pictures = pictures
    }
}

/// What only the ad itself says: its freight, its large pictures, since when it is there.
public struct ItemDetail: Codable, Equatable, Sendable {
    public var started: Date?
    /// What each way of sending costs.
    public var freight: [Int]
    public var pickup: Bool
    public var pictures: [String]
    public var about: String
    public var city: String
    public var ended: Bool
    public init(started: Date? = nil, freight: [Int] = [], pickup: Bool = false, pictures: [String] = [], about: String = "", city: String = "", ended: Bool = false) {
        self.started = started; self.freight = freight; self.pickup = pickup; self.pictures = pictures; self.about = about; self.city = city; self.ended = ended
    }
}

/// One sale that is over.
public struct SoldItem: Codable, Equatable, Identifiable, Sendable {
    public var id: Int
    public var title: String
    public var price: Int
    public var day: String
    public var link: String
    /// "New", "Used" or nil.
    public var condition: String?
    public init(id: Int, title: String, price: Int, day: String = "", link: String = "", condition: String? = nil) {
        self.id = id; self.title = title; self.price = price; self.day = day; self.link = link; self.condition = condition
    }
}

/// A seller's ratings in the last 12 months.
public struct SellerRecord: Codable, Equatable, Sendable {
    public var good: Int; public var bad: Int
    public init(good: Int, bad: Int) { self.good = good; self.bad = bad }
}

public enum TraderaAPI {
    public static let base = URL(string: "https://api.tradera.com/v4/")!
    public static let register = URL(string: "https://api.tradera.com/register")!
    public static let login = URL(string: "https://api.tradera.com/login")!
    public static let perPage = 50

    public struct Key: Equatable, Sendable {
        public var appID: String; public var appKey: String
        public init(appID: String, appKey: String) { self.appID = appID.trimmed; self.appKey = appKey.trimmed }
        public var isComplete: Bool { !appID.isEmpty && !appKey.isEmpty }
    }

    private static func request(_ url: URL, _ key: Key) -> URLRequest {
        var r = URLRequest(url: url, timeoutInterval: 20)
        r.setValue(key.appID, forHTTPHeaderField: "X-App-Id")
        r.setValue(key.appKey, forHTTPHeaderField: "X-App-Key")
        r.setValue("application/json", forHTTPHeaderField: "Accept")
        return r
    }

    /// What is for sale now, inside the spending interval. Tradera itself is asked for the cheapest fixed prices or the
    /// auctions ending soonest: the 50 most fitting ads need not hold them.
    public static func search(words: String, from: Int?, to: Int?, order: HitOrder = .risk, page: Int = 1, key: Key) throws -> URLRequest {
        struct Body: Encodable {
            let searchWords: String, categoryId = 0, mode = "And", orderBy: String, itemStatus = "Active", itemType: String, itemCondition = "All"
            let itemsPerPage: Int, pageNumber: Int, priceMinimum: Int?, priceMaximum: Int?
        }
        var r = request(base.appendingPathComponent("search/advanced"), key)
        r.httpMethod = "POST"
        r.setValue("application/json", forHTTPHeaderField: "Content-Type")
        r.httpBody = try JSONEncoder().encode(Body(searchWords: words, orderBy: order == .price ? "PriceAscending" : order == .ending ? "EndDateAscending" : "Relevance",
                                                 itemType: order == .price ? "BuyItNow" : order == .ending ? "Auction" : "All", itemsPerPage: perPage, pageNumber: page, priceMinimum: from, priceMaximum: to))
        return r
    }

    /// How far back sold prices are read. Tradera gives the OLDEST first, so when a period holds too many sales
    /// to read them all, a shorter one is asked for: old prices alone would mislead.
    public static let soldPeriods = [119, 30, 7]
    public static func soldWordsFit(_ words: String) -> Bool { (3...100).contains(words.count) }
    /// Tradera reads a day as Swedish time, whatever calendar and time zone the device has.
    private static let swedish: Calendar = { var c = Calendar(identifier: .gregorian); c.timeZone = TimeZone(identifier: "Europe/Stockholm") ?? .gmt; return c }()

    /// What was sold in the last so many days. nil when the words are too short or too long for Tradera.
    public static func sold(words: String, days: Int = 119, now: Date = Date(), cursor: String? = nil, key: Key) -> URLRequest? {
        guard soldWordsFit(words), let from = Day.adding(Day.text(now, calendar: swedish), days: -days, calendar: swedish) else { return nil }
        var c = URLComponents(url: base.appendingPathComponent("pricing/sold-items"), resolvingAgainstBaseURL: false)!
        c.queryItems = [URLQueryItem(name: "query", value: words), URLQueryItem(name: "soldFrom", value: from)]
        if let cursor { c.queryItems?.append(URLQueryItem(name: "cursor", value: cursor)) }
        // A plus sign would be read as a space.
        c.percentEncodedQuery = c.percentEncodedQuery?.replacingOccurrences(of: "+", with: "%2B")
        return c.url.map { request($0, key) }
    }

    public static func ratings(sellerID: Int, key: Key) -> URLRequest {
        request(base.appendingPathComponent("users/\(sellerID)/feedback/summary"), key)
    }

    /// One ad with its freight, pictures and whole text.
    public static func item(_ id: Int, key: Key) -> URLRequest { request(base.appendingPathComponent("items/\(id)"), key) }

    // MARK: Reading the answers. Every field may be missing.

    private struct SearchAnswer: Decodable {
        struct Item: Decodable {
            var id: Int?, shortDescription: String?, buyItNowPrice: Int?, sellerId: Int?, sellerAlias: String?, maxBid: Int?, thumbnailLink: String?
            var sellerDsrAverage: Double?, endDate: String?, nextBid: Int?, isEnded: Bool?, itemType: String?, itemUrl: String?, bidCount: Int?, longDescription: String?, imageLinks: [Picture]?
        }
        struct Picture: Decodable { var url: String?, format: String? }
        struct Loose: Decodable { let item: Item?; init(from d: Decoder) throws { item = try? Item(from: d) } }
        struct Problem: Decodable { var message: String? }
        var totalNumberOfItems: Int?, totalNumberOfPages: Int?, items: [Loose]?, errors: [Problem]?
    }
    public struct Page: Equatable, Sendable { public var listings: [Listing]; public var total: Int; public var pages: Int }
    public struct Refused: Error, Equatable { public let message: String }

    public static func readSearch(_ data: Data) throws -> Page {
        let a = try JSONDecoder().decode(SearchAnswer.self, from: data)
        if a.items == nil, let first = a.errors?.first { throw Refused(message: first.message ?? "Tradera refused the search.") }
        let list = (a.items ?? []).compactMap(\.item).compactMap { i -> Listing? in
            guard let id = i.id, i.isEnded != true else { return nil }
            let auction = i.itemType == "Auction" || i.itemType == "AuctionWithBuyItNow"
            let fixed = i.buyItNowPrice.flatMap { $0 > 0 ? $0 : nil }
            // An auction someone has bid on has no fixed price any more.
            let hasBid = (i.bidCount ?? 0) > 0 || (i.maxBid ?? 0) > 0
            let link = Web.url(i.itemUrl ?? "")?.absoluteString ?? "https://www.tradera.com/item/\(id)"
            return Listing(id: id, title: (i.shortDescription ?? "").trimmed, fixedPrice: auction && hasBid ? nil : fixed,
                           bid: auction ? [i.maxBid, i.nextBid].compactMap { $0 }.first { $0 > 0 } : nil, bids: i.bidCount ?? 0,
                           ends: i.endDate.flatMap(moment), link: link, picture: i.thumbnailLink.flatMap { Web.url($0)?.absoluteString },
                           sellerID: i.sellerId ?? 0, sellerName: i.sellerAlias ?? "", rating: i.sellerDsrAverage.flatMap { $0 > 0 ? $0 : nil },
                           isShop: i.itemType == "ShopItem", about: String((i.longDescription ?? "").prefix(4000)), pictures: large(i.imageLinks ?? []))
        }
        var seen = Set<Int>()
        return Page(listings: list.filter { seen.insert($0.id).inserted }, total: a.totalNumberOfItems ?? list.count, pages: a.totalNumberOfPages ?? 1)
    }

    /// The largest of each picture: Tradera lists every picture in several sizes, named by `format`.
    private static func large(_ all: [SearchAnswer.Picture]) -> [String] {
        let sizes = Dictionary(grouping: all.compactMap { p in p.url.flatMap { Web.url($0)?.absoluteString }.map { ($0, (p.format ?? "").lowercased()) } }, by: \.1)
        let best = ["normal", "gallery", "large", "original"].compactMap { sizes[$0] }.last ?? sizes.max { $0.value.count < $1.value.count }?.value ?? []
        var seen = Set<String>()
        return best.map(\.0).filter { seen.insert($0).inserted }.prefix(12).map { $0 }
    }

    private struct ItemAnswer: Decodable {
        struct Freight: Decodable { var cost: Int? }
        struct Status: Decodable { var ended: Bool? }
        struct Seller: Decodable { var city: String? }
        var startDate: String?, longDescription: String?, acceptsPickup: Bool?, imageLinks: [String]?, detailedImageLinks: [SearchAnswer.Picture]?, shippingOptions: [Freight]?, status: Status?, seller: Seller?
    }
    public static func readItem(_ data: Data) throws -> ItemDetail {
        let a = try JSONDecoder().decode(ItemAnswer.self, from: data)
        let fine = large(a.detailedImageLinks ?? [])
        return ItemDetail(started: a.startDate.flatMap(swedishMoment), freight: (a.shippingOptions ?? []).compactMap(\.cost).filter { $0 >= 0 }, pickup: a.acceptsPickup ?? false,
                          pictures: fine.isEmpty ? (a.imageLinks ?? []).compactMap { Web.url($0)?.absoluteString } : fine, about: String((a.longDescription ?? "").prefix(8000)), city: a.seller?.city?.trimmed ?? "", ended: a.status?.ended ?? false)
    }
    /// The item itself gives Swedish time without saying so ("2026-12-10T19:30:00").
    static func swedishMoment(_ text: String) -> Date? {
        if let d = moment(text) { return d }
        let f = DateFormatter(); f.locale = Locale(identifier: "en_US_POSIX"); f.timeZone = swedish.timeZone; f.dateFormat = "yyyy-MM-dd'T'HH:mm:ss"
        return f.date(from: String(text.prefix(19)))
    }

    private struct SoldAnswer: Decodable {
        struct Item: Decodable { var itemId: Int?, title: String?, soldPrice: Int?, endDate: String?, url: String?, condition: String? }
        struct Loose: Decodable { let item: Item?; init(from d: Decoder) throws { item = try? Item(from: d) } }
        var items: [Loose]?, nextCursor: String?
    }
    public static func readSold(_ data: Data) throws -> (items: [SoldItem], next: String?) {
        let a = try JSONDecoder().decode(SoldAnswer.self, from: data)
        let items = (a.items ?? []).compactMap(\.item).compactMap { i -> SoldItem? in
            guard let id = i.itemId, let p = i.soldPrice else { return nil }
            return SoldItem(id: id, title: (i.title ?? "").trimmed, price: p, day: String((i.endDate ?? "").prefix(10)),
                            link: Web.url(i.url ?? "")?.absoluteString ?? "https://www.tradera.com/item/\(id)", condition: i.condition)
        }
        return (items, a.nextCursor)
    }

    private struct RatingAnswer: Decodable { struct Part: Decodable { var totalPositive: Int?, totalNegative: Int? }; var lastTwelveMonth: Part? }
    public static func readRatings(_ data: Data) throws -> SellerRecord? {
        try JSONDecoder().decode(RatingAnswer.self, from: data).lastTwelveMonth.map { SellerRecord(good: $0.totalPositive ?? 0, bad: $0.totalNegative ?? 0) }
    }

    static func moment(_ text: String) -> Date? {
        (try? Date(text, strategy: Date.ISO8601FormatStyle())) ?? (try? Date(text, strategy: Date.ISO8601FormatStyle(includingFractionalSeconds: true)))
    }
}
