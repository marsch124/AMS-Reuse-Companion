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
        XCTAssertEqual(Usual.from(sold), Usual(price: 300, sales: 5))
        sold.append(SoldItem(id: 9, title: "Lampa DEFEKT", price: 1)); sold.append(SoldItem(id: 10, title: "Lamp", price: 9999, condition: "New"))
        XCTAssertEqual(Usual.from(sold)?.sales, 5)
        XCTAssertNil(Usual.from(Array(sold.prefix(4))), "four sales say too little")
        XCTAssertEqual(Usual.compared(7900, to: 8800), "10% under usual"); XCTAssertEqual(Usual.compared(100, to: 100), "The usual price")
    }
    func testRiskSaysWhy() {
        let bad = Risk.of(.init(price: 4500, usual: 8800, seller: .new, wantsPaymentFirst: true))
        XCTAssertEqual(bad.level, .high); XCTAssertEqual(bad.reasons.first, "Far under the usual price")
        XCTAssertEqual(Risk.of(.init(price: 9490, usual: 8800, seller: .shop)).level, .low)
        XCTAssertEqual(Risk.of(.init(price: 7900, usual: 8800, rating: 4.9, good: 310, bad: 2)).level, .low)
        XCTAssertEqual(Risk.of(.init(price: 6900, usual: 8800)), Risk(level: .some, reasons: ["No seller rating"]))
        XCTAssertEqual(Risk.of(.init()).level, .some, "nothing known is never low")
        XCTAssertEqual(Risk.of(.init(price: 100, usual: 8800, seller: .rated, canMeet: true)).level, .high, "meeting never hides a price far too good")
        XCTAssertEqual(Risk.of(.init(canMeet: true)).level, .low)
    }
    func testARunningAuctionIsNotComparedWithTheUsualPrice() {
        let hits = Results.hits(thing: Thing(model: "x"), finds: [], listings: [Listing(id: 1, title: "x", bid: 1, bids: 1, rating: 4.9)], ratings: [0: SellerRecord(good: 50, bad: 0)], usual: Usual(price: 5000, sales: 9), order: .risk)
        XCTAssertNil(hits[0].compared); XCTAssertEqual(hits[0].risk.level, .low)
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
        XCTAssertEqual(Risk.of(.init(rating: 4.9, recordKnown: false)), Risk(level: .some, reasons: ["The seller's ratings could not be read"]))
        XCTAssertEqual(Risk.of(.init(seller: .shop, recordKnown: false)).level, .low)
        XCTAssertEqual(Risk.of(.init(recordKnown: false)).reasons, ["The seller's ratings could not be read"])
        XCTAssertEqual(Risk.of(.init(rating: 3.5, good: 40, bad: 1)).level, .low, "a good record of the year outweighs an old average")
        XCTAssertEqual(Risk.of(.init(rating: 4.9, good: 0, bad: 0)).level, .some)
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
        let body = try XCTUnwrap(JSONSerialization.jsonObject(with: r.httpBody!) as? [String: Any]); XCTAssertEqual(body["priceMaximum"] as? Int, 500); XCTAssertNil(body["priceMinimum"])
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
