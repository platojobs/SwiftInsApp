import Foundation

/// 历史页的时间范围筛选：只看今天、近 7 天或近 30 天。
///
/// 范围按自然日计算并包含今天，例如「近 7 天」指今天与之前 6 天。
enum BrowsingHistoryDateFilter: CaseIterable {

    case all
    case today
    case last7Days
    case last30Days

    var titleKey: String {
        switch self {
        case .all:
            return "history.filter.all"
        case .today:
            return "history.filter.today"
        case .last7Days:
            return "history.filter.last7Days"
        case .last30Days:
            return "history.filter.last30Days"
        }
    }

    /// 范围包含的天数；`.all` 不限时间，返回 nil。
    var dayCount: Int? {
        switch self {
        case .all:
            return nil
        case .today:
            return 1
        case .last7Days:
            return 7
        case .last30Days:
            return 30
        }
    }

    /// 按浏览时间筛选，保持原有顺序；`.all` 原样返回。
    func filter(
        _ entries: [BrowsingHistoryEntry],
        now: Date = Date(),
        calendar: Calendar = .current
    ) -> [BrowsingHistoryEntry] {
        guard let dayCount else { return entries }

        let startOfToday = calendar.startOfDay(for: now)
        guard let lowerBound = calendar.date(
            byAdding: .day,
            value: -(dayCount - 1),
            to: startOfToday
        ) else {
            return entries
        }

        return entries.filter { $0.viewedAt >= lowerBound }
    }
}
