import Foundation

/// Invented things, ads and prices for tests and pictures.
public extension ReuseData {
    static func sample(now: Date = Date()) -> ReuseData {
        let t = Thing(id: "thing-mac", describe: "A light laptop for travelling, in good shape, with its charger", model: "MacBook Air M3", yearFrom: 2024,
                      other: "16 GB, Swedish keyboard", priceFrom: 4000, priceTo: 10000, newPrice: 14990, projectID: "p-0a1b2c3d4e5f", projectTitle: "New travel computer", now: now.toMillisecond)
        let b = Thing(id: "thing-bike", describe: "A road bike for the summer", model: "Road bike 56 cm", priceTo: 9000, now: now.addingTimeInterval(-86400).toMillisecond)
        let f1 = Find(id: "find-1", thingID: t.id, title: "MacBook Air M3 with charger", price: 6900, link: "https://www.blocket.se/recommerce/forsale/item/1", site: "blocket", seller: .rated, now: now.toMillisecond)
        var f1b = f1; f1b.text = "MacBook Air M3 med laddare, 16 GB och svenskt tangentbord. Finns i Exempelstad."; f1b.payment = .meet
        var f2 = Find(id: "find-2", thingID: t.id, title: "MacBook Air 2024, as new", price: 4500, link: "https://www.facebook.com/marketplace/item/1", site: "marketplace", seller: .new, wantsPaymentFirst: true, now: now.toMillisecond)
        f2.pay = "first"; f2.cannotMeet = true; f2.text = "Som ny! Swisha handpenning så håller jag den åt dig."
        let f3 = Find(id: "find-3", thingID: t.id, title: "MacBook Air 13 M3, silver, 16 GB", price: 9490, link: "https://mresell.se/product/1", site: "mresell", seller: .shop, now: now.toMillisecond)
        var kept = Mark(thingID: t.id, ad: "find-find-1", now: now.toMillisecond)
        kept.kept = true; kept.stand = "asked"; kept.standAt = now.toMillisecond; kept.note = "Can come on Saturday"; kept.title = f1.title; kept.price = f1.price; kept.link = f1.link
        return ReuseData(things: [t, b], finds: [f1b, f2, f3], marks: [kept])
    }
    /// The same with sales: one for sale with buyers, one draft with long words, one sold, and something bought.
    static func sampleSelling(now: Date = Date()) -> ReuseData {
        let now = now.toMillisecond, day = 86400.0
        var d = sample(now: now)
        var s = Sale(id: "sale-bike", title: "road bike, size 56", model: "Nordvind R2", sites: ["tradera", "blocket", "marketplace"], now: now.addingTimeInterval(-3 * day))
        s.kind = "bike"; s.condition = "good"; s.works = "yes"; s.faults = ["scratches"]; s.comes = ["receipt"]; s.comesWords = "two bottle holders"; s.pickup = true; s.place = "Exempelstad"; s.price = 5200; s.lowest = 4600; s.up = ["blocket", "marketplace"]; s.serial = "TEST-4711"
        var b1 = Buyer(id: "buyer-1", saleID: s.id, name: "Kim", site: "blocket", offer: 5000, now: now.addingTimeInterval(-day)); b1.comesAt = Calendar.current.date(bySettingHour: 14, minute: 0, second: 0, of: now.addingTimeInterval(2 * day)); b1.answer = "reserved"; b1.answerAt = now
        let b2 = Buyer(id: "buyer-2", saleID: s.id, name: "Robin", site: "marketplace", offer: 4700, now: now.addingTimeInterval(-day / 2))
        var b3 = Buyer(id: "buyer-3", saleID: s.id, name: "Alex with a very long name that goes on", site: "marketplace", offer: 3000, now: now.addingTimeInterval(-day / 3)); b3.answer = "no"; b3.note = "Asked if it can be sent to another town, and whether the bottle holders are part of the price"
        let photos = [("photo-1", Shot.whole, []), ("photo-2", .gears, []), ("photo-3", .fault, ["address"]), ("photo-4", .serial, ["serial"])].map { id, shot, reads in var p = Photo(id: id, saleID: "sale-bike", shot: shot, now: now); p.reads = reads; return p }
        var long = Sale(id: "sale-long", title: "Old wooden chest of drawers from my grandparents, four drawers, needs a little love", sites: ["tradera"], now: now.addingTimeInterval(-day)); long.kind = "furniture"; long.sends = true
        var gone = Sale(id: "sale-lamp", title: "desk lamp", sites: ["tradera", "blocket"], now: now.addingTimeInterval(-20 * day)); gone.sends = true; gone.price = 400; gone.paid = 250; gone.up = ["blocket"]; gone.sell(for: 380, on: "tradera", to: "buyer-9", at: now.addingTimeInterval(-2 * day))
        let b9 = Buyer(id: "buyer-9", saleID: gone.id, name: "Charlie", site: "tradera", offer: 380, now: now.addingTimeInterval(-3 * day)), b10 = Buyer(id: "buyer-10", saleID: gone.id, name: "Billie", site: "blocket", offer: 350, now: now.addingTimeInterval(-3 * day))
        var bought = Mark(thingID: "thing-bike", ad: "tradera-900777", now: now); bought.stand = "bought"; bought.standAt = now.addingTimeInterval(-5 * day); bought.title = "Helmet, size M"; bought.price = 300; bought.agreed = 250
        d.sales = [s, long, gone]; d.buyers = [b1, b2, b3, b9, b10]; d.photos = photos; d.marks.append(bought)
        return d
    }
    static func sampleListings(now: Date = Date()) -> [Listing] {
        [Listing(id: 900001, title: "MacBook Air 13 M3 16GB 2024", fixedPrice: 7900, ends: now.addingTimeInterval(3 * 86400), link: "https://www.tradera.com/item/1/900001", sellerID: 1, sellerName: "Nordlek", rating: 4.9, about: "Svenskt tangentbord"),
         Listing(id: 900002, title: "MacBook Air M3 midnight", bid: 5200, bids: 7, ends: now.addingTimeInterval(5 * 3600), link: "https://www.tradera.com/item/1/900002", sellerID: 2, sellerName: "Kajplats9", rating: 4.8)]
    }
    static func sampleDetails(now: Date = Date()) -> [Int: ItemDetail] {
        [900001: ItemDetail(started: now.addingTimeInterval(-3600), freight: [89, 129], about: "MacBook Air 13 tum med M3, 16 GB minne och svenskt tangentbord. Köpt 2024, kvitto finns. Batteriet är i fint skick.", city: "Exempelstad"),
         900002: ItemDetail(started: now.addingTimeInterval(-3 * 86400), freight: [89], pickup: true, about: "Säljes då den inte används. Laddare ingår.", city: "Provköping")]
    }
    static let sampleRatings: [Int: SellerRecord] = [1: SellerRecord(good: 310, bad: 2), 2: SellerRecord(good: 41, bad: 0)]
    static func sampleSold() -> [SoldItem] {
        [8200, 8500, 8700, 8800, 8900, 9100, 9400].enumerated().map { i, p in
            SoldItem(id: 800000 + i, title: "MacBook Air M3 13 tum", price: p, day: "2026-12-\(10 + i)", link: "https://www.tradera.com/item/1/\(800000 + i)", condition: "Used") }
            + [SoldItem(id: 800010, title: "Laddare till MacBook Air M3", price: 290, day: "2026-12-18", link: "https://www.tradera.com/item/1/800010", condition: "Used"), SoldItem(id: 800011, title: "MacBook Air M3, sprucken skärm", price: 3100, day: "2026-12-15", link: "https://www.tradera.com/item/1/800011", condition: "Used")]
    }
}
