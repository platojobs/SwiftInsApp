import Foundation

/// 搜索页的「匹配作者」快捷入口：按关键词在目录作者里挑选，抽成纯函数便于单元测试。
enum PhotoAuthorSuggestions {

    /// 忽略大小写包含匹配作者名；作品数多的在前，同数量按名称排序，最多返回 `limit` 个。
    static func matching(
        keyword: String,
        authors: [PhotoAuthorSummary],
        limit: Int = 6
    ) -> [PhotoAuthorSummary] {
        let trimmed = keyword.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, limit > 0 else { return [] }

        return authors
            .filter { $0.name.localizedCaseInsensitiveContains(trimmed) }
            .sorted { lhs, rhs in
                lhs.photoCount == rhs.photoCount ? lhs.name < rhs.name : lhs.photoCount > rhs.photoCount
            }
            .prefix(limit)
            .map { $0 }
    }
}
