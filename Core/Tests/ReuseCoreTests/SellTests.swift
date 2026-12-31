import XCTest
@testable import ReuseCore

/// The rules that came with 0.4: selling. Every value is invented.
final class SellTests: XCTestCase {
    private func at(_ s: Double) -> Date { Date(timeIntervalSince1970: 1_800_000_000 + s) }
    private func full() -> ReuseData {
        var d = ReuseData.sample(now: at(0))
        var s = Sale(id: "s", title: "road bike, size 56", sites: ["tradera", "blocket"], now: at(0)); s.price = 5200; s.up = ["blocket"]; s.fees = ["blocket": 40]; s.ownAd = ["title": "Fin cykel"]; s.ownAdFor = ["title": "x"]; s.boughtAt = at(-9)
        var b = Buyer(id: "b", saleID: "s", name: "Kim", site: "blocket", offer: 5000, now: at(1)); b.answer = "reserved"; b.answerAt = at(2)
        var p = Photo(id: "p", saleID: "s", shot: .whole, now: at(1)); p.reads = []
        d.sales = [s]; d.buyers = [b]; d.photos = [p]
        return d
    }

    // MARK: The file

    func testTheFileHoldsEverythingAndOlderDevicesMayWriteIt() throws {
        let d = full(), back = try JSONDecoder.app.decode(ReuseData.self, from: JSONEncoder.app.encode(d))
        XCTAssertEqual(back, d); XCTAssertEqual(back.format, 3); XCTAssertEqual(back.least, 1); XCTAssertTrue(DataGuard.bytesHold(try JSONEncoder.app.encode(d), d))
        // A file of 0.2 and one of 0.3 are read, and taken in without losing the sales.
        for raw in [#"{"format":1,"things":[],"finds":[],"sites":[]}"#, #"{"format":2,"least":1,"things":[],"finds":[],"sites":[],"marks":[]}"#] {
            let old = try JSONDecoder.app.decode(ReuseData.self, from: Data(raw.utf8)); XCTAssertEqual(old.sales, [])
            let both = ReuseData.merged(old, d); XCTAssertEqual(both.sales, d.sales); XCTAssertEqual(both.buyers.count, 1); XCTAssertEqual(both.photos.count, 1); XCTAssertEqual(both.format, 3); XCTAssertFalse(both.isFromNewerVersion)
        }
        XCTAssertFalse(ReuseData(sales: [Sale(id: "x")]).holdsNothing)
        // What cannot be read is kept as it is.
        let odd = try JSONDecoder.app.decode(ReuseData.self, from: Data(#"{"format":3,"least":1,"sales":[{"id":"s","price":"many"}],"buyers":[{"id":"b"}],"photos":[7]}"#.utf8))
        XCTAssertEqual(odd.counts.unreadable, 3); XCTAssertEqual(try JSONDecoder.app.decode(ReuseData.self, from: JSONEncoder.app.encode(odd)), odd)
    }
    func testTwoDevicesOnOneSale() {
        let d = full(); var a = d, b = d
        var x = a.sales[0]; x.price = 4900; a.sales[0] = x.stamped(from: d.sales[0], now: at(10))
        var y = b.sales[0]; y.serial = "TEST-1"; b.sales[0] = y.stamped(from: d.sales[0], now: at(20)); b.buyers.append(Buyer(id: "b2", saleID: "s", name: "Robin", now: at(20)))
        let one = ReuseData.merged(a, b); XCTAssertEqual(one, ReuseData.merged(one, a)); XCTAssertEqual(one.sales[0].price, 4900); XCTAssertEqual(one.sales[0].serial, "TEST-1"); XCTAssertEqual(one.buyers.count, 2)
        // Both reserved it for somebody else: the later one counts, on both.
        var c = one; c.buyers[1].answer = "reserved"; c.buyers[1].answerAt = at(30); XCTAssertEqual(c.reserved("s")?.name, "Robin"); XCTAssertEqual(c.buyers(of: "s").map(\.name), ["Robin", "Kim"])
    }
    func testASaleGoesAndComesBackWithItsBuyersAndPhotos() {
        var d = full(); d.remove(photos: ["p"], now: at(50)); d.remove(sales: ["s"], now: at(60))
        XCTAssertEqual(d.liveSales, []); XCTAssertEqual(d.buyers(of: "s"), []); XCTAssertEqual(d.removals.map(\.title), ["road bike, size 56", "Photo: Whole"]); XCTAssertEqual(d.removals[0].buyers, 1)
        var e = d; e.putBack(at(60), now: at(70)); XCTAssertNotNil(e.sale("s")); XCTAssertEqual(e.buyers(of: "s").count, 1); XCTAssertEqual(e.photos(of: "s"), [])
        d.putBack(at(50), now: at(70)); XCTAssertNotNil(d.sale("s"), "a photo brings its sale with it"); XCTAssertEqual(d.photos(of: "s").count, 1)
        // A safety copy from before selling: the sale is removed with a mark, never silently.
        let r = DataGuard.restored(copy: .sample(now: at(0)), current: full(), now: at(90)); XCTAssertEqual(r.data.sales.count, 1); XCTAssertTrue(r.data.sales[0].isRemoved); XCTAssertGreaterThanOrEqual(r.removed, 3)
    }

    // MARK: Price and what is left

    func testThreePrices() {
        XCTAssertNil(ThreePrices(nil)); let p = ThreePrices(Usual(price: 5230, sales: 23, low: 4512, high: 5949))!
        XCTAssertEqual(p.all.map(\.price), [4500, 5200, 5900]); XCTAssertEqual(p.sales, 23); XCTAssertEqual(ThreePrices(Usual(price: 1, sales: 5, low: 0, high: 2))?.quick, 1)
    }
    func testWhatIsLeft() {
        XCTAssertEqual([0, 10, 25, 500, 1999, 2000, 90_000].map(Net.traderaFee), [0, 3, 3, 50, 200, 200, 200])
        var s = Sale(id: "s", title: "x"); XCTAssertNil(Net.of(s, on: "tradera")); s.price = 5200; s.freight = 99
        XCTAssertEqual(Net.of(s, on: "tradera")?.left, 5000, "freight counts only when it is sent"); s.sends = true; XCTAssertEqual(Net.of(s, on: "tradera")?.left, 4901)
        XCTAssertNil(Net.of(s, on: "blocket")?.fee); XCTAssertEqual(Net.of(s, on: "blocket")?.line, "Fee not known, freight 99\u{00A0}kr"); s.fees["blocket"] = 40; XCTAssertEqual(Net.of(s, on: "blocket")?.left, 5061)
        s.sell(for: 5000, on: "tradera", to: "b", at: at(0)); XCTAssertEqual(s.got?.left, 4701); s.unsell(); XCTAssertNil(s.got); XCTAssertNil(s.soldAt)
        s.sends = false; s.pickup = true; XCTAssertTrue(WhereToSell.advice(s, sales: 30)!.contains("Blocket")); s.sends = true; XCTAssertTrue(WhereToSell.advice(s, sales: 30)!.contains("Tradera")); XCTAssertNil(WhereToSell.advice(s, sales: 2))
    }

    // MARK: The ad

    func testTheAdInSwedish() {
        var s = Sale(id: "s", title: "road bike, size 56", model: "Nordvind R2"); XCTAssertEqual(s.open, 5)
        s.condition = "good"; s.works = "yes"; s.faults = ["scratches"]; s.faultWords = "dent on the frame"; s.comes = ["receipt"]; s.comesWords = "two bottle holders"; s.pickup = true; s.place = "Exempelstad"; s.price = 5200; s.newPrice = 12990
        XCTAssertEqual(s.open, 0); XCTAssertEqual(AdWriter.title(s), "Racercykel, storlek 56, Nordvind R2")
        let b = AdWriter.text(s, site: "blocket")
        XCTAssertEqual(b, "Säljer racercykel, storlek 56, Nordvind R2.\nSkick: gott skick.\nAllt fungerar som det ska.\nAtt känna till: små repor, märke på ram. Se bilderna.\nIngår: kvitto, två flaskställ.\nKan hämtas i Exempelstad. Betalning med Swish när vi ses.\nNypris: 12\u{00A0}990\u{00A0}kr.\nPris: 5\u{00A0}200\u{00A0}kr.")
        let t = AdWriter.text(s, site: "tradera"); XCTAssertFalse(t.contains("Swish")); XCTAssertFalse(t.contains("Pris:"))
        XCTAssertFalse(AdWriter.text(Sale(id: "e"), site: "blocket").contains("Skick")); XCTAssertEqual(AdWriter.swedish("Canon On One, blå lampa"), "Canon On One, blå lampa")
    }
    func testHisOwnWordsStayAndAreToldWhenOld() {
        var s = Sale(id: "s", title: "lamp"); s.price = 300; AdWriter.change(&s, "blocket", to: "Min egen text")
        XCTAssertEqual(AdWriter.now(s, site: "blocket").text, "Min egen text"); XCTAssertFalse(AdWriter.now(s, site: "blocket").isOld); XCTAssertFalse(AdWriter.now(s, site: "tradera").isOwn)
        s.price = 250; XCTAssertTrue(AdWriter.now(s, site: "blocket").isOld); AdWriter.change(&s, "blocket", to: "Min egen text!"); XCTAssertTrue(AdWriter.now(s, site: "blocket").isOld, "typing on does not hide the new price")
        AdWriter.keep(&s, site: "blocket"); XCTAssertFalse(AdWriter.now(s, site: "blocket").isOld); AdWriter.again(&s, site: "blocket"); XCTAssertTrue(AdWriter.now(s, site: "blocket").text.contains("250"))
    }
    func testAnswersPutEachOtherOut() {
        XCTAssertEqual(Sale.toggled(["dent"], "none", none: "none"), ["none"]); XCTAssertEqual(Sale.toggled(["none"], "dent", none: "none"), ["dent"]); XCTAssertEqual(Sale.toggled(["dent"], "dent", none: "none"), [])
    }

    // MARK: Photos

    func testWhatMustNotBeOnAPhoto() {
        for (l, r) in [("Serial No: C02XK1ABCD", Readable.serial), ("IMEI 35 123456 123456 1", .serial), ("Storgatan 12", .address), ("123 45 Exempelstad", .address), ("070-123 45 67", .phone), ("kim@example.com", .mail), ("19800101-1234", .person), ("ABC 12D", .plate)] { XCTAssertTrue(Readable.found([l]).contains(r), l) }
        XCTAssertEqual(Readable.found(["Serial number", "C02XK1ABCD"]), [.serial])
        for l in ["MacBook Air", "16 GB 512 GB", "Shimano 105", "Made in 2024", "5 200 kr", "Size 56 cm", "KitchenAid 5KSM", "Serial"] { XCTAssertEqual(Readable.found([l]), [], l) }
        var p = Photo(saleID: "s", shot: .whole); XCTAssertFalse(p.goesInAd, "nobody has looked at it"); p.reads = []; XCTAssertTrue(p.goesInAd); p.reads = ["address"]; XCTAssertFalse(p.goesInAd); p.inAd = true; XCTAssertTrue(p.goesInAd)
        var q = Photo(saleID: "s", shot: .serial); q.reads = []; XCTAssertFalse(q.goesInAd); XCTAssertNil(Photo(id: "../x", saleID: "s", shot: .whole).file); XCTAssertNotNil(p.file)
        for k in SaleKind.allCases { XCTAssertEqual(k.shots.first, .whole); XCTAssertEqual(Set(k.shots).count, k.shots.count) }
    }

    // MARK: Bought, buyers, replies

    func testWhatHeBoughtBecomesASale() {
        var d = ReuseData.sample(now: at(0)); XCTAssertEqual(d.boughtToSell, [])
        d.marks[0].stand = "bought"; d.marks[0].agreed = 6500; d.marks[0].standAt = at(5)
        let m = d.boughtToSell[0], s = d.sale(from: m); XCTAssertEqual(s.paid, 6500); XCTAssertEqual(s.model, "MacBook Air M3"); XCTAssertEqual(s.newPrice, 14990); XCTAssertEqual(s.boughtAt, at(5)); XCTAssertTrue(s.boughtFrom.contains("blocket.se")); XCTAssertEqual(s.id, d.sale(from: m).id)
        d.sales = [s]; XCTAssertEqual(d.boughtToSell, []); d.remove(sales: [s.id], now: at(9)); XCTAssertEqual(d.boughtToSell.count, 1); XCTAssertNotEqual(d.sale(from: m).id, s.id)
        XCTAssertFalse(d.sellSites.contains { $0.id == "mresell" }); XCTAssertEqual(d.lastSellSites, ["tradera", "blocket", "marketplace"])
    }
    func testStagesRepliesAndWarnings() {
        var d = full(); d.buyers.append(Buyer(id: "c", saleID: "s", name: "Alex", offer: 5100, now: at(3))); var s = d.sales[0]; s.pickup = true
        XCTAssertEqual(d.stage(s), .reserved); XCTAssertEqual(d.buyers(of: "s").map(\.name), ["Kim", "Alex"]); XCTAssertTrue(SellerGuard.line(s, stage: .reserved, reserved: d.reserved("s"))!.contains("your own Swish"))
        var t = d.reserved("s")!; t.site = "tradera"; XCTAssertTrue(SellerGuard.line(s, stage: .reserved, reserved: t)!.contains("Tradera")); XCTAssertNil(SellerGuard.line(s, stage: .draft, reserved: nil))
        XCTAssertEqual(Reply.fitting(.reserved, buyer: d.buyers[1], isReserved: false), .reserved); XCTAssertEqual(Reply.fitting(.forSale, buyer: nil, isReserved: false), .here); XCTAssertEqual(Reply.fitting(.sold, buyer: d.buyers[0], isReserved: true), .gone)
        s.lowest = 4800; XCTAssertEqual(Reply.lowest.text(s, buyer: d.buyers[1]), "Hej Alex! Mitt lägsta pris är 4\u{00A0}800\u{00A0}kr."); XCTAssertTrue(Reply.agreed.text(s, buyer: d.buyers[0]).contains("5\u{00A0}000")); XCTAssertEqual(Reply.no.text(s, buyer: nil).prefix(4), "Hej!")
        s.setUp("tradera", true); XCTAssertEqual(s.up, ["blocket", "tradera"]); s.setUp("blocket", false); XCTAssertEqual(s.up, ["tradera"]); XCTAssertEqual(s.down, ["blocket"])
        s.serial = "TEST-1"; s.sell(for: 5000, on: "blocket", to: "b", at: at(100)); let f = SaleProof.facts(s, buyer: d.buyers[0], photos: d.photos, siteName: "Blocket", zone: .gmt); for w in ["TEST-1", "Kim", "Blocket", "Annonsens text enligt appen", "5\u{00A0}000", "Bilder: 1"] { XCTAssertTrue(f.contains(w), f) }
    }

    // MARK: What the review of 0.4 found

    func testNamesStayNames() {
        for w in ["sony a7 iii", "paper a4", "xbox one controller", "new balance shoes", "apple watch", "27 in monitor", "box spring bed"] {
            var s = Sale(id: "s", title: w); s.price = 1
            let t = AdWriter.title(s).lowercased()
            for keep in ["a7", "a4", "xbox one", "new balance", "apple watch", "27 in", "box spring"] where w.contains(keep) { XCTAssertTrue(t.contains(keep), "\(w) → \(t)") }
        }
        for (w, t) in [("new bike", "Ny cykel"), ("bike from 2019", "Cykel från 2019"), ("lamp with a shade", "Lampa med shade"), ("iPhone 15", "iPhone 15"), ("The Witcher 3", "The Witcher 3"), ("house of the dragon", "House of the dragon"), ("new road bike", "Ny racercykel")] { XCTAssertEqual(AdWriter.title(Sale(id: "s", title: w)), t) }
        XCTAssertEqual(AdWriter.title(Sale(id: "s", title: "a road bike")), "Racercykel"); XCTAssertEqual(AdWriter.swedish("dent on the frame"), "märke på ram")
    }
    func testWhatHeGotWhenBothWaysWereOffered() {
        var s = Sale(id: "s", title: "x"); s.pickup = true; s.sends = true; s.freight = 99
        s.sell(for: 1000, on: "blocket", to: ""); XCTAssertEqual(s.got?.left, 1000); XCTAssertNil(s.got?.fee); s.sell(for: 1000, on: "blocket", to: "", fee: 40, sent: true); XCTAssertEqual(s.got?.left, 861)
        s.freight = 500; s.sends = false; XCTAssertEqual(s.got?.left, 861, "what he got does not change afterwards"); s.sell(for: 1000, on: "", to: "", sent: false); XCTAssertEqual(s.got?.fee, 0); XCTAssertEqual(s.got?.left, 1000)
    }
    func testMorePrivateWords() {
        for (l, r) in [("Norra vägen 3", Readable.address), ("08-123 456 78", .phone), ("0510-123 45", .phone), ("08 123 456 78", .phone), ("0812345678", .phone), ("0046 8 123 456 78", .phone), ("Tel 02-2024 08-123 456 78", .phone), ("+46(0)70 123 45 67", .phone), ("8501011236", .person), ("198501011236", .person)] { XCTAssertEqual(Readable.found([l]), [r], l) }
        for l in ["8501011234", "2024-05-12", "0-100 km", "10-12 år", "02-2024", "Mfg 03 - 2022", "01-12 2023", "045-1234", "7312345678901"] { XCTAssertEqual(Readable.found([l]), [], l) }
    }
}
