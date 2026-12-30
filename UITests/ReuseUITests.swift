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

    /// The main path: type a new item, search, see prices and risk, add a find, send a task to PARAGON.
    func testFromAnItemToATask() {
        let app = launch(["-empty"])
        let model = el(app, "item-model")
        XCTAssertTrue(model.waitForExistence(timeout: 30))
        model.tap(); model.typeText("Desk lamp")
        el(app, "item-search").tap()
        XCTAssertTrue(el(app, "tile-usual").waitForExistence(timeout: 10))
        XCTAssertTrue(el(app, "tile-usual").label.contains("8"), el(app, "tile-usual").label)
        el(app, "find-add").tap()
        let title = el(app, "find-title")
        XCTAssertTrue(title.waitForExistence(timeout: 10))
        title.tap(); title.typeText("Lamp from a neighbour")
        el(app, "find-price").tap(); el(app, "find-price").typeText("500")
        el(app, "find-save").tap()
        XCTAssertTrue(el(app, "results-count").waitForExistence(timeout: 10))
        XCTAssertTrue(el(app, "results-count").label.contains("3 results"), el(app, "results-count").label)
        let task = reach(app, "hit-task-tradera-900001")
        task.tap()
        XCTAssertTrue(el(app, "task-save").waitForExistence(timeout: 10))
        el(app, "task-save").tap()
        XCTAssertTrue(app.buttons["Task sent for MacBook Air 13 M3 16GB 2024"].waitForExistence(timeout: 10))
    }

    /// Without a key and without PARAGON the app still helps, and offers nothing that cannot work.
    func testWithoutKeyAndParagon() {
        let app = launch(["-noKey", "-noParagon", "-open", "results"])
        XCTAssertTrue(el(app, "connect-button").waitForExistence(timeout: 30))
        XCTAssertTrue(el(app, "open-blocket").exists)
        XCTAssertTrue(reach(app, "hit-open-find-find-1").exists)
        XCTAssertFalse(el(app, "hit-task-find-find-1").exists)
    }
}
