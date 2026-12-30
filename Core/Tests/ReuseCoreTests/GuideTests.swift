import XCTest
@testable import ReuseCore
final class GuideTests: XCTestCase {
    func testGuideIsShortAndUpToDate() {
        XCTAssertEqual(Guide.appVersion, ChangeLog.newest.version)
        for p in Guide.parts { XCTAssertTrue((2...5).contains(p.lines.count), p.id); for l in p.lines { XCTAssertLessThan(l.count, 100, l) } }
        XCTAssertEqual(Set(Guide.signs.map(\.symbol)).count, Guide.signs.count, "a sign means one thing")
    }
}
