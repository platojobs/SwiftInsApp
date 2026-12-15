import XCTest
@testable import SwiftInsApp

/// 浏览历史的日期分组：分区顺序、同日内顺序与「今天 / 昨天」标题。
final class BrowsingHistoryGroupingTests: XCTestCase {

    private let calendar: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Asia/Shanghai")!
        return calendar
    }()

    func testGroupsEntriesByDayKeepingRecentFirst() {
        let entries = [
            Self.makeEntry(id: "1", day: 15, hour: 10, calendar: calendar),
            Self.makeEntry(id: "2", day: 15, hour: 9, calendar: calendar),
            Self.makeEntry(id: "3", day: 14, hour: 20, calendar: calendar)
        ]

        let days = BrowsingHistoryGrouping.group(entries, calendar: calendar)

        XCTAssertEqual(days.count, 2, "两个自然日应分为两个分区")
        XCTAssertEqual(days[0].entries.map(\.photo.id), ["1", "2"], "同一天内保持最近浏览在前")
        XCTAssertEqual(days[1].entries.map(\.photo.id), ["3"])
    }

    func testTitlesUseTodayAndYesterday() {
        let now = Self.makeDate(day: 15, hour: 12, calendar: calendar)
        let today = Self.makeDate(day: 15, hour: 8, calendar: calendar)
        let yesterday = Self.makeDate(day: 14, hour: 23, calendar: calendar)
        let earlier = Self.makeDate(day: 10, hour: 8, calendar: calendar)
        let locale = Locale(identifier: "zh_CN")

        XCTAssertEqual(
            BrowsingHistoryGrouping.title(for: today, calendar: calendar, now: now, locale: locale),
            localized("history.today")
        )
        XCTAssertEqual(
            BrowsingHistoryGrouping.title(for: yesterday, calendar: calendar, now: now, locale: locale),
            localized("history.yesterday")
        )
        XCTAssertEqual(
            BrowsingHistoryGrouping.title(for: earlier, calendar: calendar, now: now, locale: locale),
            "2026年12月10日",
            "更早的日期应展示本地化日期"
        )
    }

    private static func makeEntry(id: String, day: Int, hour: Int, calendar: Calendar) -> BrowsingHistoryEntry {
        let url = URL(string: "https://picsum.photos/id/\(id)/600/600")!
        let photo = Photo(
            id: id,
            author: "Alejandro Escamilla",
            width: 600,
            height: 600,
            url: url,
            downloadUrl: url
        )
        return BrowsingHistoryEntry(photo: photo, viewedAt: makeDate(day: day, hour: hour, calendar: calendar))
    }

    private static func makeDate(day: Int, hour: Int, calendar: Calendar) -> Date {
        calendar.date(from: DateComponents(year: 2026, month: 12, day: day, hour: hour))!
    }
}
