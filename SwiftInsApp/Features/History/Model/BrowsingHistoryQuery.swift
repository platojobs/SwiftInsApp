import Foundation

/// 历史页的筛选规则：时间范围、关键词与「只看已收藏」可叠加生效，抽成纯函数便于单元测试。
enum BrowsingHistoryQuery {

    /// 依次应用时间范围、已收藏与关键词筛选，始终保持原有顺序。
    static func filter(
        _ entries: [BrowsingHistoryEntry],
        dateFilter: BrowsingHistoryDateFilter = .all,
        keyword: String = "",
        favoritesOnly: Bool = false,
        favoriteIDs: Set<String> = [],
        now: Date = Date(),
        calendar: Calendar = .current
    ) -> [BrowsingHistoryEntry] {
        var result = dateFilter.filter(entries, now: now, calendar: calendar)

        if favoritesOnly {
            result = result.filter { favoriteIDs.contains($0.photo.id) }
        }

        let trimmed = keyword.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return result }

        return result.filter { entry in
            entry.photo.author.localizedCaseInsensitiveContains(trimmed)
                || entry.photo.id.localizedCaseInsensitiveContains(trimmed)
        }
    }
}
