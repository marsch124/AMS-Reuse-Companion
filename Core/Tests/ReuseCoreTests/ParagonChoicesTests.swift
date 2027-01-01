import XCTest
@testable import ReuseCore

final class ParagonChoicesTests: XCTestCase {
    func testNoneFirstAndAnOldProjectIsKept() {
        let live = [ParagonProjects.Project(id: "p-a", title: "Garage"), .init(id: "p-b", title: "Balcony")]
        XCTAssertEqual(ParagonProjects.choices(live, chosen: nil, title: "").map(\.id), ["", "p-a", "p-b"])
        XCTAssertEqual(ParagonProjects.choices(live, chosen: "p-b", title: "Balcony").map(\.id), ["", "p-a", "p-b"])
        XCTAssertEqual(ParagonProjects.choices(live, chosen: "p-old", title: "Finished one").map(\.title), ["None, tasks go to the Inbox", "Finished one", "Garage", "Balcony"])
        XCTAssertEqual(ParagonProjects.choices([], chosen: "p-old", title: "")[1].title, "Chosen earlier")
    }
}
