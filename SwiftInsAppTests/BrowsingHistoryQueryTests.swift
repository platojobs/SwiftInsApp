import XCTest
@testable import SwiftInsApp

/// 历史页筛选规则：时间范围、关键词与「只看已收藏」叠加时的结果与顺序。
final class BrowsingHistoryQueryTests: XCTestCase {

    private var calendar: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0)!
        return calendar
    }()

    /// 固定「现在」为 2025-01-08 12:00:00 UTC，避免用例结果随运行时间变化。
    private let now = Date(timeIntervalSince1970: 1_736_337_600)

    func testFavoritesOnlyKeepsFavoritedEntriesInOrder() {
        let entries = [
            makeEntry(id: "1", daysAgo: 0, author: "Alejandro Escamilla"),
            makeEntry(id: "2", daysAgo: 1, author: "Sam Farrington"),
            makeEntry(id: "3", daysAgo: 2, author: "Alejandro Escamilla")
        ]

        let result = BrowsingHistoryQuery.filter(
            entries,
            favoriteIDs: ["1", "3"],
            now: now,
            calendar: calendar
        )

        XCTAssertEqual(result.map(\.photo.id), ["1", "2", "3"], "关闭只看已收藏时不按收藏过滤")
    }

    func testFavoritesOnlyDropsUnfavoritedEntries() {
        let entries = [
            makeEntry(id: "1", daysAgo: 0, author: "Alejandro Escamilla"),
            makeEntry(id: "2", daysAgo: 1, author: "Sam Farrington"),
            makeEntry(id: "3", daysAgo: 2, author: "Alejandro Escamilla")
        ]

        let result = BrowsingHistoryQuery.filter(
            entries,
            favoritesOnly: true,
            favoriteIDs: ["2"],
            now: now,
            calendar: calendar
        )

        XCTAssertEqual(result.map(\.photo.id), ["2"], "只保留已收藏的记录")
    }

    func testFavoritesOnlyWithoutMatchesReturnsEmpty() {
        let entries = [
            makeEntry(id: "1", daysAgo: 0, author: "Alejandro Escamilla"),
            makeEntry(id: "2", daysAgo: 1, author: "Sam Farrington")
        ]

        let result = BrowsingHistoryQuery.filter(
            entries,
            favoritesOnly: true,
            favoriteIDs: [],
            now: now,
            calendar: calendar
        )

        XCTAssertTrue(result.isEmpty, "没有任何收藏时筛选结果应为空")
    }

    func testDateRangeAndKeywordAndFavoritesCombine() {
        let entries = [
            makeEntry(id: "1", daysAgo: 0, author: "Alejandro Escamilla"),
            makeEntry(id: "2", daysAgo: 1, author: "Alejandro Escamilla"),
            makeEntry(id: "3", daysAgo: 20, author: "Alejandro Escamilla"),
            makeEntry(id: "4", daysAgo: 0, author: "Sam Farrington")
        ]

        let result = BrowsingHistoryQuery.filter(
            entries,
            dateFilter: .last7Days,
            keyword: "  alejandro  ",
            favoritesOnly: true,
            favoriteIDs: ["1", "2", "3"],
            now: now,
            calendar: calendar
        )

        XCTAssertEqual(result.map(\.photo.id), ["1", "2"], "时间范围、作者关键词与只看已收藏应同时生效")
    }

    func testKeywordMatchesPhotoIDCaseInsensitively() {
        let entries = [
            makeEntry(id: "10", daysAgo: 0, author: "Alejandro Escamilla"),
            makeEntry(id: "21", daysAgo: 1, author: "Alejandro Escamilla")
        ]

        let result = BrowsingHistoryQuery.filter(
            entries,
            keyword: "10",
            now: now,
            calendar: calendar
        )

        XCTAssertEqual(result.map(\.photo.id), ["10"], "关键词应能按 Picsum ID 匹配")
    }

    // MARK: - Helpers

    private func makeEntry(id: String, daysAgo: Int, author: String) -> BrowsingHistoryEntry {
        let day = calendar.date(byAdding: .day, value: -daysAgo, to: now) ?? now
        let viewedAt = calendar.date(bySettingHour: 9, minute: 0, second: 0, of: day) ?? day
        let url = URL(string: "https://picsum.photos/id/\(id)/600/600")!
        let photo = Photo(
            id: id,
            author: author,
            width: 600,
            height: 600,
            url: url,
            downloadUrl: url
        )
        return BrowsingHistoryEntry(photo: photo, viewedAt: viewedAt)
    }
}
