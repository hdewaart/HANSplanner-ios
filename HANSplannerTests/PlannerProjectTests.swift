import XCTest
@testable import HANSplanner

final class PlannerProjectTests: XCTestCase {
    func testDecodesProjectListUsingLaravelFieldNames() throws {
        let json = """
        {
          "data": [
            {
              "id": 42,
              "project_nr": "2026007",
              "created": "2026-12-01",
              "due_date": "2026-12-31",
              "product": "Studio booking",
              "title": "Winter campaign",
              "account": { "name": "Example client" },
              "status": 1
            }
          ],
          "current_page": 1,
          "last_page": 3
        }
        """.data(using: .utf8)!

        let page = try JSONDecoder().decode(PlannerProjectPage.self, from: json)

        XCTAssertEqual(page.currentPage, 1)
        XCTAssertEqual(page.lastPage, 3)
        XCTAssertEqual(page.data.count, 1)
        XCTAssertEqual(page.data[0].id, 42)
        XCTAssertEqual(page.data[0].projectNumber, 2026007)
        XCTAssertEqual(page.data[0].displayTitle, "Winter campaign")
        XCTAssertEqual(page.data[0].accountName, "Example client")
        XCTAssertTrue(page.data[0].isConfirmed)
    }

    func testDecodesProjectWithArrayAccountAsNoAccount() throws {
        let json = """
        {
          "data": [
            {
              "id": 43,
              "project_nr": 2026008,
              "account": []
            }
          ],
          "current_page": 1,
          "last_page": 1
        }
        """.data(using: .utf8)!

        let page = try JSONDecoder().decode(PlannerProjectPage.self, from: json)

        XCTAssertEqual(page.data.count, 1)
        XCTAssertNil(page.data[0].accountName)
    }
}
