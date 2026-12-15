import XCTest
@testable import SwiftInsApp

/// 收藏页搜索与排序规则：覆盖作者 / Picsum ID 过滤与排序稳定性。
final class FavoritesQueryTests: XCTestCase {

    func testFilterMatchesAuthorAndIDIgnoringCase() {
        let photos = [
            Self.makePhoto(id: "10", author: "Alejandro Escamilla"),
            Self.makePhoto(id: "20", author: "Bob Dylan"),
            Self.makePhoto(id: "30", author: "Carol Shaw")
        ]

        XCTAssertEqual(FavoritesQuery.filter(photos, keyword: " alejandro ").map(\.id), ["10"])
        XCTAssertEqual(FavoritesQuery.filter(photos, keyword: "2").map(\.id), ["20"])
        XCTAssertTrue(FavoritesQuery.filter(photos, keyword: "zzz").isEmpty)
    }

    func testEmptyKeywordKeepsAllFavorites() {
        let photos = [
            Self.makePhoto(id: "1", author: "Zoe"),
            Self.makePhoto(id: "2", author: "Amy")
        ]

        XCTAssertEqual(FavoritesQuery.filter(photos, keyword: "").count, 2)
        XCTAssertEqual(FavoritesQuery.filter(photos, keyword: "   ").count, 2)
    }

    func testSortByAuthorKeepsRecentOrderForSameAuthor() {
        let photos = [
            Self.makePhoto(id: "1", author: "Zoe"),
            Self.makePhoto(id: "2", author: "Amy"),
            Self.makePhoto(id: "3", author: "Amy")
        ]

        XCTAssertEqual(FavoritesQuery.sort(photos, by: .recent).map(\.id), ["1", "2", "3"])
        XCTAssertEqual(
            FavoritesQuery.sort(photos, by: .author).map(\.id),
            ["2", "3", "1"],
            "按作者名排序时，同作者应保持最近收藏在前的顺序"
        )
    }

    private static func makePhoto(id: String, author: String) -> Photo {
        let url = URL(string: "https://picsum.photos/id/\(id)/600/600")!
        return Photo(
            id: id,
            author: author,
            width: 600,
            height: 600,
            url: url,
            downloadUrl: url
        )
    }
}
