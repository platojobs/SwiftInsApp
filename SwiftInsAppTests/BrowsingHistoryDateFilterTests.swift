import XCTest
@testable import SwiftInsApp

/// 历史页时间范围筛选：今天 / 近 7 天 / 近 30 天的边界与顺序。
final class BrowsingHistoryDateFilterTests: XCTestCase {

    private var calendar: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0)!
        return calendar
    }()

    /// 固定「现在」为 2025-01-08 12:00:00 UTC，避免用例结果随运行时间变化。
    private let now = Date(timeIntervalSince1970: 1_736_337_600)

    func testTodayKeepsOnlyEntriesFromToday() {
        let entries = [
            makeEntry(id: "0", date: date(daysAgo: 0, hour: 9)),
            makeEntry(id: "1", date: date(daysAgo: 1, hour: 23)),
            makeEntry(id: "2", date: date(daysAgo: 3, hour: 8))
        ]

        let result = BrowsingHistoryDateFilter.today.filter(entries, now: now, calendar: calendar)

        XCTAssertEqual(result.map(\.photo.id), ["0"])
    }

    func testTodayIncludesEntryAtStartOfDay() {
        let startOfToday = calendar.startOfDay(for: now)
        let entries = [
            makeEntry(id: "0", date: startOfToday),
            makeEntry(id: "1", date: startOfToday.addingTimeInterval(-1))
        ]

        let result = BrowsingHistoryDateFilter.today.filter(entries, now: now, calendar: calendar)

        XCTAssertEqual(result.map(\.photo.id), ["0"], "昨天最后一秒的记录不应计入今天")
    }

    func testLast7DaysIncludesSixDaysAgoButNotSeven() {
        let entries = [
            makeEntry(id: "0", date: date(daysAgo: 0, hour: 1)),
            makeEntry(id: "1", date: date(daysAgo: 6, hour: 0)),
            makeEntry(id: "2", date: date(daysAgo: 7, hour: 23))
        ]

        let result = BrowsingHistoryDateFilter.last7Days.filter(entries, now: now, calendar: calendar)

        XCTAssertEqual(result.map(\.photo.id), ["0", "1"], "近 7 天包含今天与前 6 个自然日")
    }

    func testLast30DaysIncludesTwentyNineDaysAgoButNotThirty() {
        let entries = [
            makeEntry(id: "0", date: date(daysAgo: 29, hour: 0)),
            makeEntry(id: "1", date: date(daysAgo: 30, hour: 23))
        ]

        let result = BrowsingHistoryDateFilter.last30Days.filter(entries, now: now, calendar: calendar)

        XCTAssertEqual(result.map(\.photo.id), ["0"])
    }

    func testAllKeepsEveryEntryInOrder() {
        let entries = [
            makeEntry(id: "0", date: date(daysAgo: 0, hour: 9)),
            makeEntry(id: "1", date: date(daysAgo: 40, hour: 9))
        ]

        let result = BrowsingHistoryDateFilter.all.filter(entries, now: now, calendar: calendar)

        XCTAssertEqual(result.map(\.photo.id), ["0", "1"], "全部记录不筛选也不重排")
    }

    func testFilteringKeepsNewestFirstOrder() {
        let entries = [
            makeEntry(id: "0", date: date(daysAgo: 0, hour: 10)),
            makeEntry(id: "1", date: date(daysAgo: 2, hour: 10)),
            makeEntry(id: "2", date: date(daysAgo: 1, hour: 10))
        ]

        let result = BrowsingHistoryDateFilter.last7Days.filter(entries, now: now, calendar: calendar)

        XCTAssertEqual(result.map(\.photo.id), ["0", "1", "2"], "筛选保持原有顺序")
    }

    // MARK: - Helpers

    private func date(daysAgo: Int, hour: Int) -> Date {
        let day = calendar.date(byAdding: .day, value: -daysAgo, to: now) ?? now
        return calendar.date(bySettingHour: hour, minute: 0, second: 0, of: day) ?? day
    }

    private func makeEntry(id: String, date: Date) -> BrowsingHistoryEntry {
        let url = URL(string: "https://picsum.photos/id/\(id)/600/600")!
        let photo = Photo(
            id: id,
            author: "Alejandro Escamilla",
            width: 600,
            height: 600,
            url: url,
            downloadUrl: url
        )
        return BrowsingHistoryEntry(photo: photo, viewedAt: date)
    }
}
