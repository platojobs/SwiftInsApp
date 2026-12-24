import XCTest
@testable import SwiftInsApp

/// 浏览历史按作者分组：分组顺序与组内顺序沿用输入顺序，作者名忽略大小写与首尾空白。
final class BrowsingHistoryAuthorGroupingTests: XCTestCase {

    private let now = Date(timeIntervalSince1970: 1_736_400_000)

    func testGroupsByAuthorKeepingOrder() {
        let entries = [
            makeEntry(id: "1", author: "Alejandro Escamilla", minutesAgo: 5),
            makeEntry(id: "2", author: "Sam Farrington", minutesAgo: 20),
            makeEntry(id: "3", author: "Alejandro Escamilla", minutesAgo: 40)
        ]

        let groups = BrowsingHistoryGrouping.groupByAuthor(entries, unknownAuthor: "未知作者")

        XCTAssertEqual(groups.map(\.author), ["Alejandro Escamilla", "Sam Farrington"])
        XCTAssertEqual(groups[0].entries.map(\.photo.id), ["1", "3"], "同作者记录应聚在一起并保持原有顺序")
        XCTAssertEqual(groups[1].entries.map(\.photo.id), ["2"])
    }

    func testAuthorMatchingIgnoresCaseAndWhitespace() {
        let entries = [
            makeEntry(id: "1", author: " Alejandro Escamilla ", minutesAgo: 5),
            makeEntry(id: "2", author: "alejandro escamilla", minutesAgo: 10)
        ]

        let groups = BrowsingHistoryGrouping.groupByAuthor(entries, unknownAuthor: "未知作者")

        XCTAssertEqual(groups.count, 1, "大小写与首尾空白不同的同一作者应合并")
        XCTAssertEqual(groups[0].author, "Alejandro Escamilla", "分组标题使用首次出现的作者名")
        XCTAssertEqual(groups[0].entries.map(\.photo.id), ["1", "2"])
    }

    func testBlankAuthorsUseUnknownTitle() {
        let entries = [
            makeEntry(id: "1", author: "", minutesAgo: 5),
            makeEntry(id: "2", author: "   ", minutesAgo: 10)
        ]

        let groups = BrowsingHistoryGrouping.groupByAuthor(entries, unknownAuthor: "未知作者")

        XCTAssertEqual(groups.count, 1, "空作者应归为同一组")
        XCTAssertEqual(groups[0].author, "未知作者")
        XCTAssertEqual(groups[0].entries.map(\.photo.id), ["1", "2"])
    }

    func testEmptyInputProducesNoGroups() {
        XCTAssertTrue(
            BrowsingHistoryGrouping.groupByAuthor([], unknownAuthor: "未知作者").isEmpty,
            "没有记录时不应有分区"
        )
    }

    private func makeEntry(id: String, author: String, minutesAgo: Int) -> BrowsingHistoryEntry {
        let url = URL(string: "https://picsum.photos/id/\(id)/600/600")!
        let photo = Photo(
            id: id,
            author: author,
            width: 600,
            height: 600,
            url: url,
            downloadUrl: url
        )
        return BrowsingHistoryEntry(
            photo: photo,
            viewedAt: now.addingTimeInterval(TimeInterval(-minutesAgo * 60))
        )
    }
}
