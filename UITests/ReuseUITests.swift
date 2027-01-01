import XCTest

// Screen tests, by identifier, on invented data in a temporary folder (never iCloud, never Tradera).
final class ReuseUITests: XCTestCase {
    override func setUp() { continueAfterFailure = false }
    private func launch(_ extra: [String] = []) -> XCUIApplication {
        let app = XCUIApplication(); app.launchArguments = ["-demo"] + extra; app.launch(); return app
    }
    private func el(_ app: XCUIApplication, _ id: String) -> XCUIElement { app.descendants(matching: .any)[id].firstMatch }
    private func reach(_ app: XCUIApplication, _ id: String) -> XCUIElement {
        let e = el(app, id)
        for _ in 0..<8 where !(e.exists && e.isHittable) { app.swipeUp(velocity: .slow) }
        return e
    }

    private func reach(_ e: XCUIElement, _ app: XCUIApplication) -> XCUIElement {
        for _ in 0..<8 where !(e.exists && e.isHittable) { app.swipeUp(velocity: .slow) }
        return e
    }

    /// The main path: type a new item, search, see prices and risk, add a find, send a task to PARAGON.
    func testFromAnItemToATask() {
        let app = launch(["-empty"])
        let words = el(app, "item-describe")
        XCTAssertTrue(words.waitForExistence(timeout: 30))
        words.tap(); words.typeText("Desk lamp")
        el(app, "item-search").tap()
        XCTAssertTrue(el(app, "tile-usual").waitForExistence(timeout: 10))
        XCTAssertTrue(el(app, "tile-usual").label.contains("8"), el(app, "tile-usual").label)
        el(app, "find-add").tap()
        let title = el(app, "find-title")
        XCTAssertTrue(title.waitForExistence(timeout: 10))
        title.tap(); title.typeText("Lamp from a neighbour")
        el(app, "find-price").tap(); el(app, "find-price").typeText("8500")
        el(app, "find-save").tap()
        XCTAssertTrue(el(app, "results-count").waitForExistence(timeout: 10))
        XCTAssertTrue(el(app, "results-count").label.contains("3 results"), el(app, "results-count").label)
        // Its questions, one tap each; then the ad has its risk.
        for answer in ["Good ratings", "When we meet"] {
            let b = app.buttons["\(answer), Lamp from a neighbour"]
            XCTAssertTrue(reach(b, app).waitForExistence(timeout: 5), answer); b.tap()
        }
        XCTAssertFalse(app.buttons["1 answer missing"].waitForExistence(timeout: 2))
        #if os(macOS)
        reach(app, "hit-task-tradera-900001").tap()
        #else
        if el(app, "hit-task-tradera-900001").exists { reach(app, "hit-task-tradera-900001").tap() }
        else { reach(app, "hit-more-tradera-900001").tap(); app.buttons["Task in PARAGON…"].tap() }
        #endif
        XCTAssertTrue(el(app, "task-save").waitForExistence(timeout: 10))
        el(app, "task-save").tap()
        XCTAssertTrue(app.descendants(matching: .any).matching(NSPredicate(format: "label BEGINSWITH %@", "Task sent")).firstMatch.waitForExistence(timeout: 10))
    }

    /// Without a key and without PARAGON the app still helps, and offers nothing that cannot work.
    func testWithoutKeyAndParagon() {
        let app = launch(["-noKey", "-noParagon", "-open", "results"])
        XCTAssertTrue(el(app, "connect-button").waitForExistence(timeout: 30))
        XCTAssertTrue(el(app, "open-blocket").exists)
        XCTAssertTrue(reach(app, "hit-open-find-find-1").exists)
        XCTAssertFalse(el(app, "hit-task-find-find-1").exists)
    }

    /// The risk opens with its reasons; a site says when it was opened; one tap widens a search that found nothing.
    func testRiskOpensAndASearchIsWidened() {
        let app = launch(["-none", "-notRecalled", "-open", "results"])
        let wider = el(app, "wider-price")
        XCTAssertTrue(wider.waitForExistence(timeout: 30)); wider.tap()
        XCTAssertTrue(el(app, "results-widened").waitForExistence(timeout: 10))
        XCTAssertFalse(el(app, "results-none").exists)
        reach(app, "hit-sign-tradera-900001").tap()
        XCTAssertTrue(el(app, "risk-done").waitForExistence(timeout: 10)); el(app, "risk-done").tap()
    }
    /// The key, step by step, to "It works".
    func testTheKeyStepByStep() {
        let app = launch(["-noKey", "-sheet", "key"])
        for _ in 0..<2 { XCTAssertTrue(el(app, "key-next").waitForExistence(timeout: 30)); el(app, "key-next").tap() }
        let id = el(app, "key-id"); XCTAssertTrue(id.waitForExistence(timeout: 10)); id.tap(); id.typeText("12345"); el(app, "key-next").tap()
        let k = el(app, "key-key"); XCTAssertTrue(k.waitForExistence(timeout: 10)); k.tap(); k.typeText("test-value"); el(app, "key-next").tap()
        XCTAssertTrue(el(app, "key-works").waitForExistence(timeout: 10)); el(app, "key-done").tap()
        XCTAssertTrue(el(app, "item-describe").waitForExistence(timeout: 10)); XCTAssertFalse(el(app, "site-connect").exists)
    }
    /// The bar above the keys leads from field to field and searches.
    func testTheBarAboveTheKeys() throws {
        #if os(macOS)
        throw XCTSkip("Only the iPhone and iPad have it.")
        #else
        let app = launch(["-empty"])
        let words = el(app, "item-describe"); XCTAssertTrue(words.waitForExistence(timeout: 30)); words.tap(); words.typeText("Lamp")
        el(app, "keys-next").tap(); el(app, "item-from").typeText("100")
        el(app, "keys-next").tap(); el(app, "item-to").typeText("900")
        el(app, "keys-search").tap()
        XCTAssertTrue(el(app, "results-count").waitForExistence(timeout: 10))
        #endif
    }

    /// An ad opens inside the app; it is kept, hidden, and comes back with Undo.
    func testKeepHideAndUndo() {
        let app = launch(["-open", "results"])
        let ad = el(app, "hit-ad-tradera-900001"); XCTAssertTrue(ad.waitForExistence(timeout: 30)); reach(app, "hit-ad-tradera-900001").tap()
        XCTAssertTrue(el(app, "ad-text").waitForExistence(timeout: 10)); el(app, "ad-done").tap()
        let keep = reach(app, "hit-keep-tradera-900001"); keep.tap()
        XCTAssertTrue(app.buttons["Kept: MacBook Air 13 M3 16GB 2024"].waitForExistence(timeout: 10))
        reach(app, "hit-more-tradera-900001").tap(); app.buttons["Not for me"].tap()
        XCTAssertTrue(el(app, "undo").waitForExistence(timeout: 5)); XCTAssertFalse(el(app, "hit-ad-tradera-900001").exists)
        el(app, "undo").tap(); XCTAssertTrue(el(app, "hit-ad-tradera-900001").waitForExistence(timeout: 10))
    }
    /// My list checks every item; one is removed and put back.
    func testMyListChecksAndPutsBack() {
        let app = launch(["-sheet", "list"])
        XCTAssertTrue(el(app, "list-check").waitForExistence(timeout: 30)); el(app, "list-check").tap()
        XCTAssertTrue(el(app, "list-item-thing-mac").waitForExistence(timeout: 10))
        el(app, "list-remove-thing-bike").tap(); app.buttons["Remove"].firstMatch.tap()
        XCTAssertTrue(el(app, "undo").waitForExistence(timeout: 5)); XCTAssertFalse(el(app, "list-item-thing-bike").exists)
        el(app, "undo").tap(); XCTAssertTrue(el(app, "list-item-thing-bike").waitForExistence(timeout: 10))
    }
    /// Two ads side by side, a message with an offer, and the first start's pictures.
    func testCompareWriteAndWelcome() {
        var app = launch(["-open", "results", "-sheet", "compare"])
        XCTAssertTrue(el(app, "compare-table").waitForExistence(timeout: 30)); app.terminate()
        app = launch(["-open", "results", "-sheet", "letter", "-hit", "find-find-2"])
        let copy = el(app, "letter-copy"); XCTAssertTrue(copy.waitForExistence(timeout: 30)); copy.tap()
        XCTAssertTrue(el(app, "letter-asked").waitForExistence(timeout: 5)); app.terminate()
        app = launch(["-empty", "-welcome"])
        XCTAssertTrue(el(app, "welcome-next").waitForExistence(timeout: 30)); for _ in 0..<3 { el(app, "welcome-next").tap() }
        XCTAssertTrue(el(app, "item-describe").waitForExistence(timeout: 10))
    }

    /// Selling, from its name to the money: answers, price, the Swedish ad, a buyer, reserved, sold.
    func testSellingFromNameToSold() {
        let app = launch(["-empty", "-open", "sell"])
        XCTAssertTrue(el(app, "sell-new").waitForExistence(timeout: 30)); el(app, "sell-new").tap()
        let name = el(app, "sale-title"); XCTAssertTrue(name.waitForExistence(timeout: 10)); name.tap(); name.typeText("road bike")
        #if os(iOS)
        el(app, "sale-keys-done").tap()
        #endif
        reach(app, "condition-good").tap(); reach(app, "how-pickup").tap()
        XCTAssertTrue(reach(app, "price-Fair").waitForExistence(timeout: 10)); el(app, "price-Fair").tap()
        XCTAssertTrue(reach(app, "net-tradera").label.contains("You get"))
        let text = reach(app, "ad-text"); XCTAssertTrue((text.value as? String ?? "").contains("Säljer racercykel"), "\(String(describing: text.value))")
        let up = reach(app, "ad-up")
        #if os(iOS)
        up.switches.firstMatch.exists ? up.switches.firstMatch.tap() : up.tap()
        #else
        up.tap()
        #endif
        reach(app, "buyer-add").tap()
        let who = el(app, "buyer-name"); XCTAssertTrue(who.waitForExistence(timeout: 10)); who.tap(); who.typeText("Kim"); el(app, "buyer-save").tap()
        let reserve = app.buttons["Reserve for Kim"]; XCTAssertTrue(reserve.waitForExistence(timeout: 10)); reach(reserve, app).tap()
        XCTAssertTrue(el(app, "sale-guard").waitForExistence(timeout: 5)); XCTAssertTrue(el(app, "sale-guard").label.hasPrefix("Hand it over only when Tradera itself"), el(app, "sale-guard").label)
        reach(app, "sale-sold").tap()
        XCTAssertTrue(el(app, "soldfor-save").waitForExistence(timeout: 10)); el(app, "soldfor-save").tap()
        XCTAssertTrue(el(app, "sale-got").waitForExistence(timeout: 10))
    }
}

extension ReuseUITests {
    /// The project is found by typing in the list, and then stands on the item.
    func testFindingAProject() {
        let app = XCUIApplication(); app.launchArguments = ["-demo"]; app.launch()
        let q = { (id: String) in app.descendants(matching: .any)[id].firstMatch }
        XCTAssertTrue(q("item-more").waitForExistence(timeout: 30)); q("item-more").tap()
        let button = app.buttons["item-project"]
        for _ in 0..<8 where !(button.exists && button.isHittable) { app.swipeUp(velocity: .slow) }
        button.tap()
        let search = q("item-project-search")
        XCTAssertTrue(search.waitForExistence(timeout: 10)); search.typeText("gara")
        XCTAssertFalse(q("item-project-row-Summer on the balcony").exists)
        let shot = XCTAttachment(screenshot: app.screenshot()); shot.name = "project-list"; shot.lifetime = .keepAlways; add(shot)
        q("item-project-row-Empty the garage").tap()
        XCTAssertTrue(app.buttons.matching(NSPredicate(format: "identifier == %@ AND label CONTAINS %@", "item-project", "Empty the garage")).firstMatch.waitForExistence(timeout: 10))
    }
}
