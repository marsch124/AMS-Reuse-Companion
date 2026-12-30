import XCTest
@testable import ReuseCore

final class RulesTests: XCTestCase {
    func testSearchWordsComeFromTheModelElseTheDescription() {
        XCTAssertEqual(Search.words(Thing(describe: "something", model: " MacBook  Air, M3 ")), "MacBook Air M3")
        XCTAssertEqual(Search.words(Thing(describe: "A light blue chair for the balcony")), "A light blue chair")
        XCTAssertEqual(Search.words(Thing()), "")
    }
    func testAddressesKeepSpecialLettersSafe() {
        XCTAssertEqual(Site.blocket.search("fåtölj & pall+1")?.absoluteString, "https://www.blocket.se/recommerce/forsale/search?q=f%C3%A5t%C3%B6lj%20%26%20pall%2B1")
        XCTAssertNil(Site.blocket.search("  "))
        XCTAssertNil(Web.url("javascript:alert(1)")); XCTAssertNil(Web.url("file:///etc/hosts")); XCTAssertNotNil(Web.url("mresell.se/x"))
    }
    func testAnOwnSiteIsMadeFromASearchAddress() {
        XCTAssertEqual(Site.address(from: "https://lampa.example.se/sok?q=lampa&sort=1", searchedFor: "Lampa"), "https://lampa.example.se/sok?q={words}&sort=1")
        XCTAssertNil(Site.address(from: "https://lampa.example.se/sok", searchedFor: "lampa"), "the site's own name does not count")
    }
    func testUsualPriceIsTheMiddleAndLeavesOutBrokenAndNew() {
        var sold = [100, 200, 300, 400, 5000].enumerated().map { SoldItem(id: $0.offset, title: "Lamp", price: $0.element) }
        XCTAssertEqual(Usual.from(sold), Usual(price: 300, sales: 5, low: 200, high: 400))
        sold.append(SoldItem(id: 9, title: "Lampa DEFEKT", price: 1)); sold.append(SoldItem(id: 10, title: "Lamp", price: 9999, condition: "New"))
        XCTAssertEqual(Usual.from(sold)?.sales, 5)
        XCTAssertNil(Usual.from(Array(sold.prefix(4))), "four sales say too little")
        XCTAssertEqual(Usual.compared(7900, to: 8800), "10% under usual"); XCTAssertEqual(Usual.compared(100, to: 100), "The usual price")
    }
    private func risk(_ f: Risk.Facts, _ level: Risk.Level, _ first: String? = nil, line: UInt = #line) {
        let r = Risk.of(f); XCTAssertEqual(r.level, level, "\(r.reasons)", line: line)
        if let first { XCTAssertEqual(r.reasons.first, first, line: line) }
        XCTAssertFalse(r.reasons.isEmpty, line: line); XCTAssertFalse(r.advice.isEmpty, line: line)
    }
    func testRiskSaysWhy() {
        risk(.init(price: 4500, usual: 8800, seller: .new, wantsPaymentFirst: true), .high, "Far under the usual price")
        risk(.init(price: 9490, usual: 8800, seller: .shop), .low); risk(.init(price: 7900, usual: 8800, rating: 4.9, good: 310, bad: 2), .low, "A little under the usual price"); risk(.init(price: 8800, usual: 8800, seller: .rated), .low, "Near the usual price")
        risk(.init(price: 6900, usual: 8800), .some, "No seller rating"); risk(.init(), .some)
        XCTAssertTrue(Risk.of(.init(price: 7900, usual: 8800, good: 200, bad: 10)).reasons.contains("200 good, 10 bad ratings this year"))
    }
    func testAPriceNobodyComparedIsNeverGreen() {
        risk(.init(price: 2500, seller: .rated), .some, "Price not compared"); risk(.init(price: 2500, newPrice: 15000, seller: .rated), .some, "Far under the price when new")
        risk(.init(price: 2500, newPrice: 15000), .high); risk(.init(price: 9000, newPrice: 15000, seller: .shop), .some); risk(.init(seller: .rated, canMeet: true), .some, "No price is given")
        risk(.init(isAuction: true, rating: 4.9, good: 50, bad: 0), .some, "The final price is not known yet")
    }
    func testNotEveryBargainIsAnAlarm() {
        risk(.init(price: 90, usual: 200, canMeet: true), .some, "Far under the usual price"); risk(.init(price: 90, usual: 200, wantsPaymentFirst: true), .some)
        risk(.init(price: 100, usual: 8800, wantsPaymentFirst: true), .high); risk(.init(price: 100, usual: 8800, canMeet: true), .some, "Far under the usual price")
        risk(.init(price: 100, usual: 8800, wantsPaymentFirst: true, canMeet: true), .high, nil)
    }
    func testBadRatingsCount() {
        risk(.init(price: 900, usual: 900, good: 0, bad: 3), .high, "Only bad ratings this year"); risk(.init(price: 900, usual: 900, good: 0, bad: 10), .high)
        risk(.init(price: 900, usual: 900, good: 0, bad: 1), .high); risk(.init(price: 900, usual: 900, seller: .shop, good: 0, bad: 40), .high); risk(.init(price: 900, usual: 900, seller: .shop, good: 900, bad: 9), .low); risk(.init(price: 900, usual: 900, good: 20, bad: 4), .some, "20 good, 4 bad ratings this year")
    }
    func testBrokenSaysBroken() {
        XCTAssertEqual(Fault.found(title: "iPhone 14 defekt"), .broken); XCTAssertEqual(Fault.found(title: "iPhone 14, iCloud-låst"), .locked); XCTAssertEqual(Fault.found(title: "iPad", about: "Fin. Skärmen är sprucken i hörnet"), .broken)
        XCTAssertEqual(Fault.found(title: "Volvo till reservdelar"), .broken); XCTAssertEqual(Fault.found(title: "iPhone", about: "Den är låst till ett iCloud konto"), .locked)
        for t in ["iPhone 14 olåst", "Lampa, inte trasig", "Cykel utan defekter", "Lastbil i trä", "Reservdelar finns", "Last chance lamp", "iPhone upplåst", "iPhone operatörsolåst", "Handblåst glas", "Sandblåst fälg", "Skåp med låst dörr", "Ny lampa, skadad kartong", "Laddare, fungerar ej med iPad"] { XCTAssertNil(Fault.found(title: t), t) }
        XCTAssertNil(Fault.found(title: "Cykel", about: "Har stått låst i förråd. Inga sprickor, inget trasigt"))
        for t in ["Om varan är defekt vid leverans kontakta oss", "Vi byter trasiga skärmar", "Byt ut din trasiga laddare mot denna", "Skåpet är låst, betalning till konto", "Den fungerar utmärkt", "Inget är trasigt eller defekt", "Har bytt trasig skärm mot ny", "Fungerar ej med iPad", "Fungerar inte till nyare modeller", "Ny, skadad kartong"] { XCTAssertNil(Fault.found(title: "Lampa", about: t), t) }
        for t in ["iPhone operatörlåst", "iPhone telialåst", "iPhone låst till Google-konto"] { XCTAssertEqual(Fault.found(title: t), .locked, t) }
        XCTAssertEqual(Fault.found(title: "Telefon", about: "Låst till Google-konto"), .locked)
        for t in ["Fungerar ej", "Datorn startar inte", "Spräckt skärm", "Defekt, du köper den i befintligt skick", "Skärmen är trasig vid hörnet", "Trasig, ingen aning om varför", "Skärmen fungerar inte på vänster sida"] { XCTAssertEqual(Fault.found(title: "Dator", about: t), .broken, t); XCTAssertEqual(Fault.found(title: "Dator, " + t), .broken, t) }
        let h = Results.hits(thing: Thing(model: "x"), finds: [], listings: [Listing(id: 1, title: "x defekt", fixedPrice: 900), Listing(id: 2, title: "x", fixedPrice: 8000)], ratings: [:], usual: Usual(price: 8000, sales: 9), order: .price)
        XCTAssertEqual(h.map(\.id), ["tradera-2", "tradera-1"]); XCTAssertNil(h[1].compared); XCTAssertEqual(h[1].risk.reasons.first, "The ad says broken")
        XCTAssertFalse(h[1].risk.reasons.contains("Far under the usual price"))
    }
    func testAnAddressThatOnlyPretends() {
        let d = ReuseData(sites: [Site(id: "mine", name: "Lampor", address: "https://sok.lampor.se/?q={words}")])
        for l in ["https://blocket-betalning.com/x", "https://www.blocket.se.pay.com/x", "https://blocket.se@evil.com/x"] { XCTAssertEqual(d.falseSite(link: l, site: "other"), FalseSite("Blocket", pretends: true), l) }
        // 0.1 saved unknown addresses as Blocket: unclear, not an alarm.
        XCTAssertEqual(d.falseSite(link: "https://loppis.example.se/x", site: "blocket"), FalseSite("Blocket", pretends: false))
        risk(.init(price: 90, usual: 100, seller: .rated, falseSite: FalseSite("Blocket", pretends: false)), .some, "This address is not Blocket’s")
        for (l, s) in [("https://www.blocket.se/item/1", "blocket"), ("https://m.facebook.com/x", "marketplace"), ("https://www.lampor.se/1", "mine"), ("https://loppis.example.se/1", "other"), ("", "blocket"), ("https://www.tradera.com/item/1/900001", "blocket")] { XCTAssertNil(d.falseSite(link: l, site: s), l) }
        risk(.init(price: 90, usual: 100, seller: .rated, canMeet: true, falseSite: FalseSite("Blocket", pretends: true)), .high, "This address is not Blocket’s")
    }
    func testASecondAdReplacesTheFirst() {
        let d = ReuseData(); var f = Find(thingID: "t"); f.title = "typed first"
        f.take(AdText.read("https://www.blocket.se/item/1"), sites: d); XCTAssertEqual(f.title, "typed first"); XCTAssertEqual(f.site, "blocket")
        f.take(AdText.read("Lampa\n300 kr\nhttps://www.blocket.se/item/1"), sites: d); f.canMeet = true; XCTAssertEqual(f.price, 300)
        f.take(AdText.read("https://www.tradera.com/item/1/900001"), sites: d); XCTAssertEqual(f.title, ""); XCTAssertNil(f.price); XCTAssertFalse(f.canMeet); XCTAssertEqual(f.site, "tradera")
        f.take(AdText.read("https://loppis.example.se/9"), sites: d); XCTAssertEqual(f.site, Site.other)
    }
    func testTheAskingPriceIsRead() {
        for (t, p) in [("Nypris 12 000 kr, säljes för 6 000 kr", 6000), ("New price 12 000 kr, now 6 000 kr", 6000), ("6 000 kr (nypris 12 000 kr)", 6000), ("Köptes för 9000 kr. Pris 4000 kr", 4000), ("Soffa 12 000 kr nypris, 3 000 kr", 3000), ("Lampa, ny kostar den 900 kr\n300 kr", 300), ("Säljer min nya cykel, 4 500 kr", 4500), ("Fri frakt! 700 kr", 700), ("SEK7,900", 7900), ("kr7,900", 7900), ("Nypris ca. 12 000 kr, säljes för 6 000 kr", 6000), ("Köpt 2023 för 12 000 kr. Säljer för 6 000 kr", 6000), ("Butikspris 12 000 kr, nu 6 000 kr", 6000), ("Tidigare pris 5 000 kr, nu 4 000 kr", 4000), ("Fraktfritt 500 kr", 500), ("iPhone 14 500 kr", 500), ("iPhone 14 5 500 kr", 5500), ("Soffa 14 500 kr", 14500),
                       ("Nypris (2023) 12 000 kr. Pris 6 000 kr", 6000), ("Ordinarie pris 12 000 kr, säljes för 6 000 kr", 6000), ("Fraktpris 69 kr. 500 kr", 500), ("Nypris enligt Prisjakt 12 000 kr. Säljes 6 000 kr", 6000),
                       ("Nypris är nu 12 000 kr, mitt pris 6 000 kr", 6000), ("Prisvärd soffa 500 kr", 500), ("Nypriset var 12 000 kr, säljes för 6 000 kr", 6000), ("Inköpspriset var 9 000 kr, nu 4 000 kr", 4000), ("Nypris nu 12 000 kr, säljes 6 000 kr", 6000), ("Betalade 12 000 kr, säljer för 6 000 kr", 6000), ("Rek pris 12 000 kr. Pris 6 000 kr", 6000), ("Pris nytt 12 000 kr, mitt pris 6 000 kr", 6000), ("Nyköpt cykel 4 000 kr", 4000), ("Finns i förråd 500 kr", 500), ("Fri frakt över 499 kr. Pris 200 kr", 200), ("Fri frakt 500 kr", 500), ("Köpt i våras säljes nu för 800 kr", 800)] { XCTAssertEqual(AdText.read(t).price, p, t) }
        XCTAssertNil(AdText.read("Nypris 12 000 kr").price)
    }
    func testBidsComeAfterFixedPricesAndTheListIsHeld() {
        let l = [Listing(id: 1, title: "a", bid: 1), Listing(id: 2, title: "b", fixedPrice: 500), Listing(id: 3, title: "c", fixedPrice: 300)]
        let h = Results.hits(thing: Thing(), finds: [], listings: l, ratings: [:], usual: nil, order: .price)
        XCTAssertEqual(h.map(\.id), ["tradera-3", "tradera-2", "tradera-1"]); XCTAssertEqual(Results.held(h, as: ["tradera-1", "tradera-2"]).map(\.id), ["tradera-1", "tradera-2", "tradera-3"])
    }
    func testANewItemStartsWithTheSitesUsedLast() {
        var a = Thing(model: "a", sites: ["tradera"], now: Date(timeIntervalSince1970: 1)); let b = Thing(model: "b", sites: ["blocket", "gone"], now: Date(timeIntervalSince1970: 2))
        XCTAssertEqual(ReuseData(things: [a, b]).lastSites, ["blocket"]); a.meta.modifiedAt = Date(timeIntervalSince1970: 3); XCTAssertEqual(ReuseData(things: [a, b]).lastSites, ["tradera"])
        XCTAssertEqual(ReuseData().lastSites.count, 4)
    }
    func testARunningAuctionIsNotComparedWithTheUsualPrice() {
        let hits = Results.hits(thing: Thing(model: "x"), finds: [], listings: [Listing(id: 1, title: "x", bid: 1, bids: 1, rating: 4.9)], ratings: [0: SellerRecord(good: 50, bad: 0)], usual: Usual(price: 5000, sales: 9), order: .risk)
        XCTAssertNil(hits[0].compared); XCTAssertEqual(hits[0].risk.level, .some)
    }
    func testWishesYearAndOrder() {
        let d = ReuseData.sample(); let t = d.thing("thing-mac")!
        let hits = Results.hits(thing: t, finds: d.finds(of: t.id), listings: ReuseData.sampleListings(), ratings: ReuseData.sampleRatings, usual: Usual.from(ReuseData.sampleSold()), order: .risk)
        XCTAssertEqual(hits.count, 5); XCTAssertEqual(hits.first?.id, "tradera-900001"); XCTAssertEqual(hits.first?.has, ["16 GB", "Swedish keyboard"]); XCTAssertEqual(hits.last?.risk.level, .high)
        XCTAssertEqual(Search.year(in: "Volvo 1999 år, 2600 mil", thisYear: 2026), 1999); XCTAssertNil(Search.year(in: "Model 9900"))
    }
    func testAnAdHeAddedShowsOnce() {
        let f = Find(thingID: "t", title: "x", link: "https://www.tradera.com/item/341571/900001/macbook")
        XCTAssertEqual(Results.hits(thing: Thing(id: "t"), finds: [f], listings: ReuseData.sampleListings(), ratings: [:], usual: nil, order: .price).count, 2)
    }
    func testASellersMissingRecordIsNotCountedAsNone() {
        let gone = "The seller’s ratings could not be read"
        risk(.init(price: 90, usual: 100, rating: 4.9, recordKnown: false), .some, gone); risk(.init(price: 90, usual: 100, seller: .shop, recordKnown: false), .low); risk(.init(price: 90, usual: 100, recordKnown: false), .some, gone)
        risk(.init(price: 90, usual: 100, rating: 3.5, good: 40, bad: 1), .low); risk(.init(price: 90, usual: 100, rating: 4.9, good: 0, bad: 0), .some)
    }
    func testModelsAndDecadesAreNotYears() {
        XCTAssertEqual(Search.year(in: "MacBook Pro 2019-2020", thisYear: 2026), 2020); XCTAssertNil(Search.year(in: "Sony XT-2000", thisYear: 2026))
        XCTAssertNil(Search.year(in: "Canon EOS 2000D", thisYear: 2026)); XCTAssertNil(Search.year(in: "Lego 1980-tal", thisYear: 2026)); XCTAssertEqual(Search.year(in: "Cykel (2021), blå", thisYear: 2026), 2021)
    }
    func testAnEnglishWishIsFoundInASwedishAd() {
        XCTAssertEqual(Search.fulfilled(["Swedish keyboard", "charger", "no box"], by: "Svenskt tangentbord, laddare och kartong"), ["Swedish keyboard", "charger"])
        func none(_ w: String, _ ad: String, line: UInt = #line) { XCTAssertEqual(Search.fulfilled([w], by: ad), [], line: line) }
        none("blue", "bland annat"); none("wood", "extra Tradera trasig transport"); none("oak", "Hifi ekvalizer"); none("leather", "Kläder")
        none("Swedish keyboard", "svensksåld. Engelskt tangentbord (US)"); none("charger", "utan laddare"); none("warranty", "Ingen garanti"); none("receipt", "kvitto saknas")
        none("screen", "Skärmen är sprucken"); none("battery", "Batteriet är dåligt"); none("black", "Svartvit skrivare")
        none("6 GB", "16 GB"); none("laddare", "Säljes utan laddare")
        XCTAssertEqual(Search.fulfilled(["blue", "wood", "16 GB", "charger"], by: "Blått bord i trä, 16GB. Originalladdare ingår"), ["blue", "wood", "16 GB", "charger"])
    }
    func testEndedAuctionsAreLeftOut() {
        let l = Listing(id: 1, title: "x", bid: 5, ends: Date(timeIntervalSince1970: 0))
        XCTAssertTrue(Results.hits(thing: Thing(), finds: [], listings: [l], ratings: [:], usual: nil, order: .risk).isEmpty)
    }
    func testReadingACopiedAd() {
        XCTAssertEqual(Money.read("7900,50"), 7900); XCTAssertEqual(Money.read("7900.00 kr"), 7900); XCTAssertEqual(Money.read("7.900"), 7900)
        XCTAssertEqual(AdText.read("Pris: 7 900,50 kr").price, 7900); XCTAssertEqual(AdText.read("0,50 kr frakt, pris 300 kr").price, 300)
        XCTAssertEqual(AdText.read("Frakt 69 kr. Pris 4 000 kr").price, 4000)
    }
    func testNoRiskIsShownWhileItIsStillBeingRead() {
        let l = Listing(id: 1, title: "x", fixedPrice: 500)
        func hit(_ sold: Bool, _ ratings: Bool) -> Bool? { Results.hits(thing: Thing(), finds: [], listings: [l], ratings: [:], usual: nil, order: .risk, readingSold: sold, readingRatings: ratings).first?.checking }
        XCTAssertEqual(hit(true, false), true); XCTAssertEqual(hit(false, true), true); XCTAssertEqual(hit(false, false), false)
        XCTAssertEqual(AdText.read("MacBook Air M3\n7 900 kr\nhttps://www.blocket.se/item/12?x=1."), .init(link: "https://www.blocket.se/item/12?x=1", price: 7900, title: "MacBook Air M3"))
        XCTAssertEqual(AdText.read("Pris 12.500:-").price, 12500); XCTAssertNil(AdText.read("Modell 2024").price); XCTAssertEqual(AdText.read(""), .init())
        XCTAssertEqual(ReuseData().site(ofLink: "https://m.facebook.com/marketplace/item/1")?.id, "marketplace")
        XCTAssertEqual(Money.read("7 900 kr"), 7900); XCTAssertNil(Money.read("")); XCTAssertNil(Money.read("99999999999999")); XCTAssertEqual(Money.text(1234567), "1\u{A0}234\u{A0}567\u{A0}kr")
    }
}

final class TraderaTests: XCTestCase {
    func testReadsASearchAnswerWithHoles() throws {
        let json = #"{"totalNumberOfItems":4,"totalNumberOfPages":1,"items":[{"id":1,"shortDescription":" Lamp ","buyItNowPrice":300,"itemType":"PureBuyItNow","sellerDsrAverage":0,"endDate":"2026-12-10T19:30:00+01:00"},{"id":2,"itemType":"AuctionWithBuyItNow","buyItNowPrice":900,"maxBid":50,"bidCount":2},{"id":"odd"},{"id":3,"isEnded":true},{"id":1}]}"#
        let p = try TraderaAPI.readSearch(Data(json.utf8))
        XCTAssertEqual(p.listings.map(\.id), [1, 2]); XCTAssertEqual(p.listings[0].price, 300); XCTAssertNil(p.listings[0].rating); XCTAssertNotNil(p.listings[0].ends)
        XCTAssertNil(p.listings[1].price, "a bid ends the fixed price"); XCTAssertEqual(p.listings[1].bid, 50)
        XCTAssertThrowsError(try TraderaAPI.readSearch(Data("<html>".utf8)))
    }
    func testSoldAndRatings() throws {
        let s = try TraderaAPI.readSold(Data(#"{"items":[{"itemId":5,"title":"Lamp","soldPrice":120,"endDate":"2026-12-01T10:00:00+01:00","url":"https://www.tradera.com/item/1/5","condition":"Used"},{"title":"x"}],"nextCursor":"n"}"#.utf8))
        XCTAssertEqual(s.items.count, 1); XCTAssertEqual(s.items[0].day, "2026-12-01"); XCTAssertEqual(s.next, "n")
        XCTAssertEqual(try TraderaAPI.readRatings(Data(#"{"lastTwelveMonth":{"totalPositive":9,"totalNegative":1}}"#.utf8)), SellerRecord(good: 9, bad: 1))
    }
    func testRequests() throws {
        let k = TraderaAPI.Key(appID: " 1 ", appKey: "test")
        let r = try TraderaAPI.search(words: "lamp", from: nil, to: 500, key: k)
        XCTAssertEqual(r.url?.absoluteString, "https://api.tradera.com/v4/search/advanced"); XCTAssertEqual(r.value(forHTTPHeaderField: "X-App-Id"), "1")
        let body = try XCTUnwrap(JSONSerialization.jsonObject(with: r.httpBody!) as? [String: Any]); XCTAssertEqual(body["orderBy"] as? String, "Relevance"); XCTAssertEqual(body["priceMaximum"] as? Int, 500); XCTAssertNil(body["priceMinimum"])
        // 23:30 UTC on 29 Dec is already 30 Dec in Sweden.
        let late = try Date("2026-12-29T23:30:00Z", strategy: .iso8601)
        XCTAssertTrue(TraderaAPI.sold(words: "lamp", days: 7, now: late, key: k)!.url!.absoluteString.contains("soldFrom=2026-12-23"))
        XCTAssertNil(TraderaAPI.sold(words: "ab", key: k)); XCTAssertTrue(TraderaAPI.sold(words: "c++ bok", key: k)!.url!.absoluteString.contains("c%2B%2B%20bok"))
    }
}

final class SafetyTests: XCTestCase {
    func testTheFileReadsBackTheSameAndKeepsWhatItCannotRead() throws {
        let d = ReuseData.sample(); let bytes = try JSONEncoder.app.encode(d)
        XCTAssertEqual(try JSONDecoder.app.decode(ReuseData.self, from: bytes), d); XCTAssertTrue(DataGuard.bytesHold(bytes, d))
        let odd = try JSONDecoder.app.decode(ReuseData.self, from: Data(#"{"format":1,"things":[{"id":"a"},{"id":7}],"finds":[]}"#.utf8))
        XCTAssertEqual(odd.things.count, 1); XCTAssertEqual(odd.unreadableThings.count, 1)
        XCTAssertEqual(try JSONDecoder.app.decode(ReuseData.self, from: JSONEncoder.app.encode(odd)).unreadableThings, odd.unreadableThings)
    }
    func testTwoDevicesMergeAndARemovalHolds() {
        var a = ReuseData.sample(), b = a
        a.things[0].model = "A"; a.things[0].meta.modifiedAt += 5; b.things[0].model = "B"; b.things[0].meta.modifiedAt += 9
        b.finds[0].meta.deletedAt = .stamp; b.finds[0].meta.modifiedAt += 1
        XCTAssertEqual(ReuseData.merged(a, b), ReuseData.merged(ReuseData.merged(a, b), a)); XCTAssertEqual(ReuseData.merged(a, b).things[0].model, "B"); XCTAssertNil(ReuseData.merged(a, b).find("find-1"))
    }
    /// A file from a later version that lets this one write: every unknown thing comes back out as it went in.
    func testWhatANewerVersionAddedIsKept() throws {
        let raw = #"{"format":2,"least":1,"sales":[{"id":"s1","meta":{"modifiedAt":"2026-12-30T10:00:00.000Z"},"kr":4}],"things":[{"id":"a","model":"x","kept":true,"meta":{"createdAt":"2026-12-30T10:00:00.000Z","modifiedAt":"2026-12-30T10:00:00.000Z","by":"Mac"}}],"finds":[{"id":"f","thingID":"a","stand":"asked"}],"sites":[]}"#
        var d = try JSONDecoder.app.decode(ReuseData.self, from: Data(raw.utf8))
        XCTAssertFalse(d.isFromNewerVersion)
        d.things[0].model = "y"
        let back = try JSONDecoder.app.decode(ReuseData.self, from: JSONEncoder.app.encode(ReuseData.merged(d, d)))
        XCTAssertEqual(back, d); XCTAssertEqual(back.format, 2); XCTAssertEqual(back.things[0].extra["kept"], .bool(true)); XCTAssertEqual(back.things[0].meta.extra["by"], .string("Mac"))
        XCTAssertEqual(back.finds[0].extra["stand"], .string("asked"))
        // Two devices changed the unknown list: the newest of each record stays, whichever side is asked first.
        var other = d
        other.extra["sales"] = .array([.object(["id": .string("s1"), "meta": .object(["modifiedAt": .string("2026-12-30T11:00:00.000Z")]), "kr": .number(9)]), .object(["id": .string("s2")])])
        let one = ReuseData.merged(d, other), two = ReuseData.merged(other, d)
        guard case .array(let list)? = one.extra["sales"] else { return XCTFail("the list is gone") }
        XCTAssertEqual(list.count, 2); XCTAssertEqual(list[0]["kr"], .number(9)); XCTAssertEqual(two.extra["sales"], one.extra["sales"])
        XCTAssertTrue(try JSONDecoder.app.decode(ReuseData.self, from: Data(#"{"format":2,"things":[]}"#.utf8)).isFromNewerVersion, "without permission it stays locked")
        XCTAssertTrue(try JSONDecoder.app.decode(ReuseData.self, from: Data(#"{"format":3,"least":2}"#.utf8)).isFromNewerVersion)
        XCTAssertFalse(String(decoding: try JSONEncoder.app.encode(ReuseData.sample()), as: UTF8.self).contains("least"), "0.2 writes nothing new")
    }
    func testRestoreHolds() {
        let copy = ReuseData.sample(now: Date(timeIntervalSince1970: 0)); var now = copy; now.things[0].model = "changed"; now.things[0].meta.modifiedAt += 100; now.sites.append(Site(name: "New", address: "https://a.se/{words}"))
        let r = DataGuard.restored(copy: copy, current: now)
        XCTAssertEqual(ReuseData.merged(now, r.data).thing("thing-mac")?.model, "MacBook Air M3"); XCTAssertEqual(r.removed, 1)
    }
    func testParagonLineIsReadableByParagon() throws {
        let l = ParagonLine(text: "Look at\nthis", link: "https://a.se/1", projectID: "p-0a1b2c3d4e5f", key: "reuse-1", now: Date(timeIntervalSince1970: 0))
        let o = try XCTUnwrap(JSONSerialization.jsonObject(with: l.bytes()) as? [String: Any])
        XCTAssertEqual(o["text"] as? String, "Look at this"); XCTAssertEqual(o["url"] as? String, "https://a.se/1"); XCTAssertEqual(o["targetID"] as? String, "p-0a1b2c3d4e5f")
        XCTAssertNotNil((o["target"] as? [String: Any])?["inbox"]); XCTAssertEqual(o["createdAt"] as? String, "1970-01-01T00:00:00Z"); XCTAssertEqual(o["asTask"] as? Bool, true)
        XCTAssertEqual(try l.bytes().last, 0x0A); XCTAssertNil(ParagonLine(text: "x", link: "", projectID: "odd", key: "k").targetID)
        XCTAssertEqual(ParagonProjects.read(Data(#"{"build":424,"projects":[{"id":"p-0a1b2c3d4e5f","title":"Trip"},{"id":"x","title":"bad"}]}"#.utf8)).map(\.title), ["Trip"])
        XCTAssertEqual(ParagonProjects.read(nil), [])
    }
}
