import Foundation

/// 历史页中的一个日期分区，同一自然日的浏览记录放在一起。
struct BrowsingHistoryDay {
    let date: Date
    let entries: [BrowsingHistoryEntry]
}

/// 浏览历史的分组与日期标题规则，抽成纯函数便于单元测试。
enum BrowsingHistoryGrouping {

    /// 按自然日分组：最近浏览的日期在前，同一天内保持最近浏览在前。
    static func group(
        _ entries: [BrowsingHistoryEntry],
        calendar: Calendar = .current
    ) -> [BrowsingHistoryDay] {
        var days: [BrowsingHistoryDay] = []
        var indexByDay: [Date: Int] = [:]

        for entry in entries {
            let day = calendar.startOfDay(for: entry.viewedAt)
            if let index = indexByDay[day] {
                days[index] = BrowsingHistoryDay(
                    date: days[index].date,
                    entries: days[index].entries + [entry]
                )
            } else {
                indexByDay[day] = days.count
                days.append(BrowsingHistoryDay(date: day, entries: [entry]))
            }
        }

        return days
    }

    /// 分区标题：今天、昨天，其余按本地化的日期展示。
    static func title(
        for date: Date,
        calendar: Calendar = .current,
        now: Date = Date(),
        locale: Locale = .current
    ) -> String {
        if calendar.isDate(date, inSameDayAs: now) {
            return localized("history.today")
        }

        if let yesterday = calendar.date(byAdding: .day, value: -1, to: now),
           calendar.isDate(date, inSameDayAs: yesterday) {
            return localized("history.yesterday")
        }

        let formatter = DateFormatter()
        formatter.locale = locale
        formatter.calendar = calendar
        formatter.dateStyle = .medium
        formatter.timeStyle = .none
        return formatter.string(from: date)
    }
}
