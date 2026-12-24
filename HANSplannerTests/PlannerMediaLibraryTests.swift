import XCTest
@testable import HANSplanner

final class PlannerMediaLibraryTests: XCTestCase {
    func testDecodesMediaLibraryPageAndFolderNavigation() throws {
        let json = """
        {
          "items": [
            {
              "id": "41",
              "display_title": "Winter poster",
              "filename": "poster.png",
              "original_filename": "winter-poster.png",
              "extension": "png",
              "mime_type": "image/png",
              "media_type": "image",
              "size": "128",
              "size_human": "128 B",
              "folder_path": "Campaign/Artwork",
              "description": "Approved artwork",
              "project_nr": 2026007,
              "uploaded_by": "Hans",
              "uploaded_at": "2026-12-15T12:30:00+00:00"
            }
          ],
          "folders": [
            {
              "id": 8,
              "parent_id": "3",
              "name": "Artwork",
              "path": "Campaign/Artwork"
            }
          ],
          "current_folder": {
            "id": "3",
            "parent_id": null,
            "name": "Campaign",
            "path": "Campaign"
          },
          "pagination": {
            "current_page": "1",
            "last_page": 2
          }
        }
        """.data(using: .utf8)!

        let page = try JSONDecoder().decode(PlannerMediaLibraryPage.self, from: json)

        XCTAssertEqual(page.items.count, 1)
        XCTAssertEqual(page.items[0].id, 41)
        XCTAssertEqual(page.items[0].title, "Winter poster")
        XCTAssertEqual(page.items[0].downloadFilename, "winter-poster.png")
        XCTAssertEqual(page.items[0].sizeBytes, 128)
        XCTAssertEqual(page.items[0].projectNumber, "2026007")
        XCTAssertEqual(page.folders.first?.parentID, 3)
        XCTAssertEqual(page.currentFolder?.id, 3)
        XCTAssertNil(page.currentFolder?.parentID)
        XCTAssertEqual(page.currentPage, 1)
        XCTAssertEqual(page.lastPage, 2)
    }

    func testBroadcastRefreshMergesOnlyChangedVersionCards() throws {
        let unchanged = try version(id: 1, number: 3, isLatest: false)
        let changed = try version(id: 2, number: 2, isLatest: false)
        let refreshedUnchanged = try version(id: 1, number: 3, isLatest: true)
        let refreshedChanged = try version(id: 2, number: 2, isLatest: true)
        let added = try version(id: 3, number: 1, isLatest: false)

        let merged = mergeChangedMediaLibraryVersions(
            current: [unchanged, changed],
            refreshed: [refreshedUnchanged, refreshedChanged, added],
            changedIDs: [2, 3]
        )

        XCTAssertEqual(merged.map(\.id), [1, 2, 3])
        XCTAssertFalse(merged[0].isLatest)
        XCTAssertTrue(merged[1].isLatest)
        XCTAssertEqual(merged[2].id, 3)
    }

    private func version(id: Int, number: Int, isLatest: Bool) throws -> PlannerMediaLibraryVersion {
        let data = try JSONSerialization.data(withJSONObject: [
            "id": id,
            "version": number,
            "is_latest": isLatest,
            "display_title": "Version \(number)"
        ])
        return try JSONDecoder().decode(PlannerMediaLibraryVersion.self, from: data)
    }
}
