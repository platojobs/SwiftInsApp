import XCTest
@testable import SwiftInsApp

/// 搜索页「匹配作者」：按关键词忽略大小写匹配作者名，作品数多的优先，并限制数量。
final class PhotoAuthorSuggestionsTests: XCTestCase {

    func testMatchesAuthorNamesIgnoringCase() {
        let authors = [
            makeSummary(name: "Alejandro Escamilla", count: 3),
            makeSummary(name: "Sam Farrington", count: 5),
            makeSummary(name: "ALEJANDRO Lopez", count: 1)
        ]

        let matched = PhotoAuthorSuggestions.matching(keyword: "alejandro", authors: authors)

        XCTAssertEqual(matched.map(\.name), ["Alejandro Escamilla", "ALEJANDRO Lopez"])
    }

    func testSortsByPhotoCountThenName() {
        let authors = [
            makeSummary(name: "Ana", count: 2),
            makeSummary(name: "Alba", count: 4),
            makeSummary(name: "Alicia", count: 2)
        ]

        let matched = PhotoAuthorSuggestions.matching(keyword: "a", authors: authors)

        XCTAssertEqual(matched.map(\.name), ["Alba", "Alicia", "Ana"], "作品数多的在前，同数量按名称排序")
    }

    func testRespectsLimit() {
        let authors = (1...5).map { makeSummary(name: "Author \($0)", count: $0) }

        let matched = PhotoAuthorSuggestions.matching(keyword: "author", authors: authors, limit: 2)

        XCTAssertEqual(matched.count, 2)
        XCTAssertEqual(matched.map(\.name), ["Author 5", "Author 4"])
    }

    func testBlankKeywordOrNoMatchReturnsEmpty() {
        let authors = [makeSummary(name: "Alejandro Escamilla", count: 3)]

        XCTAssertTrue(PhotoAuthorSuggestions.matching(keyword: "   ", authors: authors).isEmpty)
        XCTAssertTrue(PhotoAuthorSuggestions.matching(keyword: "nobody", authors: authors).isEmpty)
    }

    private func makeSummary(name: String, count: Int) -> PhotoAuthorSummary {
        let url = URL(string: "https://picsum.photos/id/1/600/600")!
        let cover = Photo(
            id: "1",
            author: name,
            width: 600,
            height: 600,
            url: url,
            downloadUrl: url
        )
        return PhotoAuthorSummary(name: name, photoCount: count, coverPhoto: cover)
    }
}
