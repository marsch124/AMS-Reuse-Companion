import XCTest
@testable import ReuseCore

/// The rules that came with 0.3.
final class V3Tests: XCTestCase {
    // MARK: The file

    /// A 0.2 device and a 0.3 device share the file: both go on saving and nothing is lost.
    func testA02FileAndA03FileLiveTogether() throws {
        let raw02 = #"{"format":1,"things":[{"id":"t","describe":"","model":"Lamp","other":"","projectTitle":"","sites":["tradera"],"meta":{"createdAt":"2026-12-30T10:00:00.000Z","modifiedAt":"2026-12-30T10:00:00.000Z"}}],"finds":[{"id":"f","thingID":"t","title":"Lamp","link":"","site":"blocket","seller":"unknown","wantsPaymentFirst":true,"canMeet":false,"meta":{"createdAt":"2026-12-30T10:00:00.000Z","modifiedAt":"2026-12-30T10:00:00.000Z"}}],"sites":[]}"#
        let old = try JSONDecoder.app.decode(ReuseData.self, from: Data(raw02.utf8))
        XCTAssertEqual(old.finds[0].payment, .first); XCTAssertNil(old.finds[0].meets)
        var mine = ReuseData.merged(ReuseData(), old)
        XCTAssertEqual(mine.format, 3); XCTAssertEqual(mine.least, 1); XCTAssertFalse(mine.isFromNewerVersion)
        mine.marks = [Mark(thingID: "t", ad: "find-f")]
        var t = mine.things[0]; t.priceTo = 900; mine.things[0] = t.stamped(from: mine.things[0], now: Date("2026-12-30T11:00:00Z", strategyISO: ()))
        let written = try JSONEncoder.app.encode(mine)
        let o = try XCTUnwrap(JSONSerialization.jsonObject(with: written) as? [String: Any])
        // What 0.2 checks before it writes: `least` is not above its own format, 1.
        XCTAssertEqual(o["format"] as? Int, 3); XCTAssertEqual(o["least"] as? Int, 1)
        // 0.2 changes the model later. It keeps what it does not know and gives only the record a new time.
        var things = o["things"] as! [[String: Any]]; things[0]["model"] = "Desk lamp"
        var meta = things[0]["meta"] as! [String: Any]; meta["modifiedAt"] = "2026-12-30T12:00:00.000Z"; things[0]["meta"] = meta
        var o2 = o; o2["things"] = things
        let from02 = try JSONDecoder.app.decode(ReuseData.self, from: JSONSerialization.data(withJSONObject: o2))
        // Meanwhile the 0.3 device changed the price again. 0.2 cannot say what it changed, so its newer version stays whole.
        var again = mine; var u = again.things[0]; u.priceTo = 800; again.things[0] = u.stamped(from: again.things[0], now: Date("2026-12-30T11:30:00Z", strategyISO: ()))
        let both = ReuseData.merged(again, from02)
        XCTAssertEqual(both.things[0].model, "Desk lamp"); XCTAssertEqual(both.things[0].priceTo, 900); XCTAssertEqual(both.marks.count, 1)
        XCTAssertEqual(ReuseData.merged(from02, again), both); XCTAssertEqual(ReuseData.merged(both, from02), both); XCTAssertEqual(ReuseData.merged(both, again), both)
    }
    func testTwoDevicesChangingOneItemKeepBothChanges() {
        let start = Thing(id: "t", model: "Lamp", priceTo: 500, newPrice: 900, now: Date(timeIntervalSince1970: 100))
        var a = start, b = start
        a.priceTo = nil; a = a.stamped(from: start, now: Date(timeIntervalSince1970: 200))
        b.model = "Desk lamp"; b = b.stamped(from: start, now: Date(timeIntervalSince1970: 300))
        let one = mergeRecords([a], [b])[0], two = mergeRecords([b], [a])[0]
        XCTAssertEqual(one, two); XCTAssertEqual(one.model, "Desk lamp"); XCTAssertNil(one.priceTo); XCTAssertEqual(one.newPrice, 900)
        XCTAssertGreaterThan(one.meta.modifiedAt, b.meta.modifiedAt, "newer than both, also for a device on 0.2")
        XCTAssertEqual(mergeRecords([one], [a])[0], one); XCTAssertEqual(mergeRecords([one], [b])[0], one)
        // The same field: the later one. A removal holds against an older change, a later change brings it back.
        var c = start; c.model = "Old"; c = c.stamped(from: start, now: Date(timeIntervalSince1970: 250)); XCTAssertEqual(mergeRecords([c], [b])[0].model, "Desk lamp")
        var gone = start; gone.meta.deletedAt = Date(timeIntervalSince1970: 400); gone = gone.stamped(from: start, now: Date(timeIntervalSince1970: 400))
        XCTAssertTrue(mergeRecords([b], [gone])[0].isRemoved); XCTAssertEqual(mergeRecords([b], [gone])[0].model, "Desk lamp")
        // A clock that runs behind does not lose his change.
        var late = b; late.model = "Third"; late = late.stamped(from: b, now: Date(timeIntervalSince1970: 1)); XCTAssertEqual(mergeRecords([b], [late])[0].model, "Third")
    }
    func testASafetyCopyHoldsAgainstLaterFields() {
        let copy = ReuseData(things: [Thing(id: "t", model: "Lamp", now: Date(timeIntervalSince1970: 0))])
        var now = copy; var t = now.things[0]; t.model = "Changed"; t.priceTo = 5; now.things[0] = t.stamped(from: now.things[0], now: Date(timeIntervalSince1970: 50))
        let r = DataGuard.restored(copy: copy, current: now, now: Date(timeIntervalSince1970: 90)).data
        XCTAssertEqual(ReuseData.merged(now, r).things[0].model, "Lamp"); XCTAssertNil(ReuseData.merged(now, r).things[0].priceTo)
    }

    func testRemovedThingsComeBackTogether() {
        var d = ReuseData.sample(); d.remove(finds: ["find-2"], now: Date(timeIntervalSince1970: 4_000_000_000)); d.remove(things: ["thing-mac"], now: Date(timeIntervalSince1970: 4_000_000_100))
        XCTAssertEqual(d.removals.map(\.title), ["MacBook Air M3", "MacBook Air 2024, as new"]); XCTAssertEqual(d.removals[0].finds, 2); XCTAssertEqual(d.marks(of: "thing-mac").count, 0)
        var back = d; back.putBack(d.removals[0].at)
        XCTAssertEqual(back.finds(of: "thing-mac").count, 2); XCTAssertEqual(back.marks(of: "thing-mac").count, 1); XCTAssertEqual(ReuseData.merged(d, back).thing("thing-mac")?.model, "MacBook Air M3", "it stays back on the other devices")
        // An ad alone brings its item with it.
        var ad = d; ad.putBack(d.removals[1].at); XCTAssertNotNil(ad.thing("thing-mac")); XCTAssertEqual(ad.finds(of: "thing-mac").map(\.id), ["find-2"])
    }
    func testSaveWritesOnlyWhatChangedOnThePage() {
        let start = Find(id: "f", thingID: "t", title: "Lamp", price: 500); var page = start, now = start
        page.price = 400; now.title = "Desk lamp"; now.seller = "rated"
        let out = Find.adopting(page, since: start, onto: now); XCTAssertEqual(out.price, 400); XCTAssertEqual(out.title, "Desk lamp"); XCTAssertEqual(out.seller, "rated")
        page.price = nil; XCTAssertNil(Find.adopting(page, since: start, onto: now).price)
    }

    // MARK: What the second reviewer found

    /// A device on 0.2 knows no field times: its newer change must win, and must not come back later.
    func testANewerChangeOnAnOldDeviceWins() throws {
        func at(_ s: Double) -> Date { Date(timeIntervalSince1970: 1_800_000_000 + s) }
        func old(_ t: Thing, _ s: Double, _ body: (inout Thing) -> Void) -> Thing { var r = t; body(&r); r.meta.modifiedAt = at(s); return r }
        func both(_ a: Thing, _ b: Thing) -> Thing { ReuseData.merged(ReuseData(things: [a]), ReuseData(things: [b])).things[0] }
        var base = Thing(id: "t", model: "Lamp"); base.meta = Meta(now: at(0))
        var p = base; p.priceTo = 5000; let phone = p.stamped(from: base, now: at(100))
        let pad = old(base, 400) { $0.priceTo = 6000 }
        let one = both(phone, pad); XCTAssertEqual(one.priceTo, 6000)
        // The next change on a new device keeps it, also against the phone's old version.
        var w = one; w.other = "blue"; let next = w.stamped(from: one, now: at(500))
        XCTAssertEqual(both(next, phone).priceTo, 6000); XCTAssertEqual(both(phone, next).other, "blue")
        // 0.2 emptied the field: it stays empty.
        let gone = old(phone, 600) { $0.priceTo = nil }; var g = gone; g.other = "red"; let after = g.stamped(from: gone, now: at(700))
        XCTAssertNil(both(after, phone).priceTo); XCTAssertEqual(both(after, phone).other, "red")
        // Two new devices on an item from 0.2: both changes stay.
        var raw = base; raw.meta.stampedAt = nil
        var x = raw, y = raw; x.priceTo = 1; y.model = "Desk"; let z = both(x.stamped(from: raw, now: at(10)), y.stamped(from: raw, now: at(20)))
        XCTAssertEqual(z.priceTo, 1); XCTAssertEqual(z.model, "Desk")
        let back = try JSONDecoder.app.decode(Thing.self, from: JSONEncoder.line.encode(next)); XCTAssertEqual(back, next); XCTAssertFalse(back.meta.isOldChange)
    }
    func testWarningsInRealSwedish() {
        for t in ["Kan inte mötas, swish i förväg gäller", "Ej avhämtning, betalning i förskott", "Ingen frakt, swisha handpenning så håller jag den", "Deposition krävs", "Skicka pengarna först"] { XCTAssertEqual(Alarm.found(t).first?.kind, .payFirst, t) }
        XCTAssertEqual(Alarm.found("Jag bor utomlands").first?.kind, .away)
        for t in ["Skicka sms innan du ringer", "Skicka ett meddelande först", "Verifierad med BankID", "Legitimerar mig gärna med BankID", "Tar ingen handpenning"] { XCTAssertEqual(Alarm.found(t), [], t) }
        XCTAssertEqual(Alarm.found("Logga in med BankID via länken").first?.kind, .oddMoney)
        for t in ["Skärmen är sönder", "Glaset är krossat", "har en spricka", "funkar tyvärr inte längre", "Går inte att starta"] { XCTAssertEqual(Fault.found(title: "Lampa", about: t), .broken, t) }
        XCTAssertEqual(Fault.found(title: "iPhone vattenskadad"), .broken)
        for t in ["Inga sprickor", "Skärmskyddet har en spricka", "Funkar bra, ej repad", "Går inte att skicka"] { XCTAssertNil(Fault.found(title: "Lampa", about: t), t) }
    }
    func testWarningsTheSecondTime() {
        for t in ["Du måste verifiera dig med BankID via länken", "Köparen legitimerar sig med BankID innan köp", "Inloggning med BankID via länken jag skickar", "Identifiera dig med BankID så skickar jag varan", "Ingen frakt, handpenning krävs", "Ingen frakt, deposition 500 kr"] { XCTAssertFalse(Alarm.found(t).isEmpty, t) }
        for t in ["Inget förskott, handpenning eller liknande", "Jag tar inte emot swish i förskott, handpenning eller deposition", "Ingen handpenning, förskott eller swish innan", "Perfekt för dig som reser utomlands"] { XCTAssertEqual(Alarm.found(t), [], t) }
        for t in ["Soffa i krossad sammet", "Väggfäste, säljes då min tv gick sönder", "Går inte att ladda ner appen till den"] { XCTAssertNil(Fault.found(title: "Lampa", about: t), t) }
    }
    /// A field typed and typed back leaves only a time: the mixture must still be newer than both.
    func testAMixtureIsAlwaysNewer() {
        let base = Thing(id: "t", model: "Lamp", now: Date(timeIntervalSince1970: 100))
        var a = base; a.priceTo = 1; a = a.stamped(from: base, now: Date(timeIntervalSince1970: 200)); var a2 = a; a2.priceTo = nil; a2 = a2.stamped(from: a, now: Date(timeIntervalSince1970: 201))
        var b = base; b.other = "x"; b = b.stamped(from: base, now: Date(timeIntervalSince1970: 300))
        let one = ReuseData.merged(ReuseData(things: [a2]), ReuseData(things: [b])).things[0]
        XCTAssertGreaterThan(one.meta.modifiedAt, b.meta.modifiedAt); XCTAssertEqual(ReuseData.merged(ReuseData(things: [one]), ReuseData(things: [b])).things[0], one)
    }
    func testAnAdThatLeftTheSearchKeepsItsRisk() {
        var m = Mark(thingID: "t", ad: "tradera-9"); m.kept = true; m.title = "Lamp"; m.price = 900; m.risk = Risk.Level.high.rawValue
        let hit = Results.hits(thing: Thing(id: "t", model: "Lamp"), finds: [], listings: [], ratings: [:], usual: nil, marks: [m.ad: m], order: .risk)[0]
        XCTAssertEqual(hit.risk.level, .high); XCTAssertTrue(hit.risk.reasons.contains("It was high risk when you saw it"))
    }
    func testOddDigitsSumsAndFreight() {
        XCTAssertNil(Told.read("lamp from 19\u{0663}\u{0664}").year)
        let r = Told.read("camera from 3000 kr to 5000 kr"); XCTAssertEqual(r.from, 3000); XCTAssertEqual(r.to, 5000)
        XCTAssertEqual(Cost.of(1000, shop: false, detail: nil).line, "About 1\u{00A0}052\u{00A0}kr with fee, before freight")
    }
    func testTheUsualPriceOfManySalesIsQuick() {
        let sales = (0..<1500).map { SoldItem(id: $0, title: "MacBook Air 13 M3 16GB nr \($0)", price: 8000 + $0 % 900, day: "2026-12-01", link: "", condition: "") }, t = Thing(model: "MacBook Air 16 GB")
        XCTAssertNotNil(Usual.from(sales, for: t)); let start = Date(); for _ in 0..<5 { _ = Usual.from(sales, for: t) }
        XCTAssertLessThan(Date().timeIntervalSince(start), 1.5)
    }

    // MARK: Words

    func testOneSentenceIsRead() {
        func told(_ s: String, _ from: Int?, _ to: Int?, _ year: Int?, line: UInt = #line) { let t = Told.read(s, thisYear: 2026); XCTAssertEqual([t.from, t.to, t.year], [from, to, year], s, line: line) }
        told("MacBook Air M3 from 2023, at most 10 000 kr", nil, 10000, 2023); told("Soffa, högst 3 000 kr", nil, 3000, nil); told("Bike between 2 000 and 4 000 kr", 2000, 4000, nil)
        told("Lamp under 500", nil, 500, nil); told("Phone under 13 inches", nil, nil, nil); told("Car from 2019 or newer, max 90 000 kr", nil, 90000, 2019); told("Camera newer than 2020", nil, nil, 2021)
        told("Cykel från 2 000 kr", 2000, nil, nil); told("Lampa 300 kr", nil, 300, nil); told("Something from under 2023", nil, nil, nil); told("Canon EOS 2000D", nil, nil, nil); told("4000-8000 kr skrivbord", 4000, 8000, nil); told("disk up to 512 GB", nil, nil, nil)
    }
    func testFillerWordsAreDropped() {
        func words(_ s: String) -> String { Search.words(Thing(describe: s)) }
        XCTAssertEqual(words("A light laptop for travelling, in good shape"), "light laptop"); XCTAssertEqual(words("I am looking for a sofa, at most 3 000 kr"), "sofa"); XCTAssertEqual(words("Jag söker en blå fåtölj till balkongen"), "blå fåtölj")
        XCTAssertEqual(words("MacBook Air M3 from 2023, at most 10 000 kr"), "MacBook Air M3"); XCTAssertEqual(words("the"), "")
        var t = Thing(describe: "A blue lamp"); t.ownWords = "lampa"; t.ownWordsFor = "blue lamp"
        XCTAssertEqual(Search.words(t), "lampa"); t.describe = "A red lamp"; XCTAssertEqual(Search.words(t), "red lamp", "the item changed: his words are out of date")
        XCTAssertEqual(Search.swedishWord(for: "Lamp"), "lampa")
    }

    // MARK: Prices

    func testOnlyTheRightSalesCount() {
        func why(_ title: String, _ words: String = "MacBook Air M3") -> LeftOut? { LeftOut.reason(SoldItem(id: 1, title: title, price: 100), words: words) }
        for t in ["Laddare till MacBook Air M3", "MacBook Air fodral", "Skal MacBook Air", "Datorväska MacBook"] { XCTAssertEqual(why(t), .extra, t) }
        for t in ["MacBook Air M3 med laddare", "MacBook Air M3 + laddare", "MacBook Air M3, laddare och fodral", "MacBook Air M3 laddare ingår", "MacBook Air M3"] { XCTAssertNil(why(t), t) }
        XCTAssertNil(why("Fjällräven väska", "Fjällräven väska")); XCTAssertEqual(why("iPhone 14 128GB", "iPhone 14 256 GB"), .size); XCTAssertNil(why("iPhone 14 256GB", "iPhone 14 256 GB")); XCTAssertNil(why("iPhone 14", "iPhone 14 256 GB"))
        var t = Thing(model: "Lamp"); let sold = (1...5).map { SoldItem(id: $0, title: "Lamp", price: $0 * 100) }
        XCTAssertEqual(Usual.from(sold, for: t)?.price, 300); t.salesOut = [1]; XCTAssertNil(Usual.from(sold, for: t)); t.salesOut = []; t.salesIn = [9]
        XCTAssertEqual(Usual.from(sold + [SoldItem(id: 9, title: "Lamp", price: 900, condition: "New")], for: t)?.sales, 6)
    }
    func testWhatItReallyCosts() {
        let d = ItemDetail(freight: [129, 89])
        XCTAssertEqual(Cost.of(4000, shop: false, detail: d), Cost(price: 4000, fee: 202, freight: 89)); XCTAssertEqual(Cost.of(4000, shop: false, detail: d).total, 4291)
        XCTAssertEqual(Cost.fee(100, shop: false), 0); XCTAssertEqual(Cost.fee(50000, shop: false), 499); XCTAssertEqual(Cost.fee(4000, shop: true), 0)
        XCTAssertTrue(Cost.of(4000, shop: false, detail: ItemDetail()).line.contains("freight not given")); XCTAssertTrue(Cost.of(4000, shop: false, detail: ItemDetail(pickup: true)).pickupOnly)
        XCTAssertEqual(Bid.most(usual: Usual(price: 6250, sales: 9), limit: nil, shop: false, detail: d), 5600)
        let capped = Bid.most(usual: Usual(price: 6250, sales: 9), limit: 3000, shop: false, detail: d)!
        XCTAssertLessThanOrEqual(Cost.of(capped, shop: false, detail: d).total, 3000); XCTAssertGreaterThan(capped, 2600)
        XCTAssertNil(Bid.most(usual: nil, limit: 3000, shop: false, detail: nil)); XCTAssertNil(Bid.most(usual: Usual(price: 6250, sales: 9), limit: 20, shop: false, detail: d))
    }

    // MARK: The risk

    func testHowHePaysDecides() {
        func level(_ change: (inout Find) -> Void) -> Risk.Level {
            var f = Find(thingID: "t", title: "x", price: 8800, seller: .rated); change(&f)
            return Results.hits(thing: Thing(id: "t"), finds: [f], listings: [], ratings: [:], usual: Usual(price: 8800, sales: 9), order: .risk)[0].risk.level
        }
        XCTAssertEqual(level { $0.payment = .protected }, .low); XCTAssertEqual(level { $0.payment = .meet }, .low); XCTAssertEqual(level { $0.payment = .unsaid }, .some); XCTAssertEqual(level { $0.payment = .first }, .high)
        XCTAssertEqual(level { $0.payment = .protected; $0.text = "Swisha handpenning så är den din" }, .high)
        // A shop is not green until it has shown who it is.
        XCTAssertEqual(level { $0.seller = "shop" }, .some); XCTAssertEqual(level { $0.seller = "shop"; $0.shopNumber = true; $0.shopAddress = true; $0.shopCard = true }, .low); XCTAssertEqual(level { $0.seller = "shop"; $0.shopCard = false }, .high)
        XCTAssertEqual(level { $0.seller = "shop"; $0.link = "https://mresell.se/product/1"; $0.site = "mresell" }, .low)
    }
    func testQuestionsAreAskedOneByOne() {
        var f = Find(thingID: "t", title: "x"); XCTAssertEqual(f.questions, [.seller, .pay, .meet])
        f.answer(.seller, 1); XCTAssertEqual(f.knownSeller, .unrated); f.answer(.pay, 1); XCTAssertEqual(f.meets, true); XCTAssertEqual(f.questions, [])
        f.answer(.pay, 3); XCTAssertTrue(f.wantsPaymentFirst, "0.2 reads this one"); f.wantsPaymentFirst = false; XCTAssertEqual(f.payment, .open, "0.2 switched it off")
        f.answer(.seller, 3); XCTAssertEqual(f.questions, [.shopNumber, .shopAddress, .shopCard])
    }
    func testWarningWordsAreQuoted() {
        XCTAssertEqual(Alarm.found("Fin cykel. Swisha handpenning så är den din.").first?.quote, "Swisha handpenning"); XCTAssertEqual(Alarm.found("Skriv på WhatsApp").first?.kind, .outside)
        for t in ["Ingen handpenning behövs", "Jag tar inte förskott", "No deposit needed", "Betalning med Swish när vi ses", "Fin lampa", "", "Handpenning behövs inte"] { XCTAssertEqual(Alarm.found(t), [], t) }
    }

    // MARK: The list

    func testKeptHiddenAndNew() {
        let t = Thing(id: "t", model: "x"), l = [Listing(id: 1, title: "x", fixedPrice: 100), Listing(id: 2, title: "x", fixedPrice: 300), Listing(id: 3, title: "x", fixedPrice: 200)]
        var keep = Mark(thingID: "t", ad: "tradera-2"), hide = Mark(thingID: "t", ad: "tradera-1"), away = Mark(thingID: "t", ad: "tradera-9")
        keep.kept = true; hide.hidden = true; away.kept = true; away.title = "x away"; away.price = 50
        let marks = [keep.ad: keep, hide.ad: hide, away.ad: away]
        let before = Before(seen: [1: 100, 2: 400], at: Date(timeIntervalSince1970: 1000), whole: true)
        let h = Results.hits(thing: t, finds: [], listings: l, ratings: [:], usual: nil, marks: marks, before: before, order: .price)
        XCTAssertEqual(h.map(\.id), ["tradera-9", "tradera-2", "tradera-3"]); XCTAssertTrue(h[0].isAway); XCTAssertEqual(h[1].was, 400); XCTAssertFalse(h[1].isNew); XCTAssertTrue(h[2].isNew)
        XCTAssertEqual(Results.hits(thing: t, finds: [], listings: l, ratings: [:], usual: nil, marks: marks, hidden: true, order: .price).map(\.id), ["tradera-1"])
        // Started long before he last looked: it only came up from a later page.
        XCTAssertFalse(before.isNew(l[2], ItemDetail(started: Date(timeIntervalSince1970: 5)))); XCTAssertFalse(Before(seen: [:], at: .distantPast, whole: false).isNew(l[2], nil))
    }
    func testTheLetterAsksOnlyWhatIsMissing() {
        let s = Letter.questions(title: "Lampa", missing: [.meet], pays: true, wishes: ["Swedish keyboard", "16 GB", "very shiny"], hasPrice: true, fault: nil, cheap: false, year: false)
        XCTAssertTrue(s.contains("svenskt tangentbord och 16 GB")); XCTAssertFalse(s.contains("shiny")); XCTAssertTrue(s.contains("titta på den")); XCTAssertFalse(s.contains("organisationsnummer"))
        XCTAssertEqual(Letter.fair(asked: 7000, usual: 6000), 6000); XCTAssertEqual(Letter.fair(asked: 5000, usual: 6000), 4500)
    }
    func testReadsOneItem() throws {
        let d = try TraderaAPI.readItem(Data(#"{"id":1,"startDate":"2026-12-10T19:30:00","longDescription":"Fin","acceptsPickup":true,"shippingOptions":[{"cost":89},{}],"detailedImageLinks":[{"url":"https://img.example.se/a.jpg","format":"normal"},{"url":"https://img.example.se/b.jpg","format":"thumb"}],"status":{"ended":false},"seller":{"city":"Exempelstad"}}"#.utf8))
        XCTAssertEqual(d.freight, [89]); XCTAssertTrue(d.pickup); XCTAssertEqual(d.pictures, ["https://img.example.se/a.jpg"]); XCTAssertEqual(d.city, "Exempelstad"); XCTAssertEqual(d.started, Date("2026-12-10T18:30:00Z", strategyISO: ()))
        XCTAssertEqual(try TraderaAPI.readItem(Data("{}".utf8)), ItemDetail())
    }
}
private extension Date { init(_ s: String, strategyISO: Void) { self = try! Date(s, strategy: .iso8601) } }
