import Foundation

/// 收藏页排序方式。
enum FavoritesSortOrder: CaseIterable {

    /// 按收藏时间，最近收藏的排在最前（即存储中的原始顺序）。
    case recent

    /// 按作者名升序排列，同名时保持收藏时间顺序。
    case author

    var titleKey: String {
        switch self {
        case .recent:
            return "favorites.sort.recent"
        case .author:
            return "favorites.sort.author"
        }
    }
}

/// 收藏页的搜索与排序规则，抽成纯函数便于单元测试。
enum FavoritesQuery {

    /// 按作者名或 Picsum ID 过滤，关键字为空时原样返回。
    static func filter(_ photos: [Photo], keyword: String) -> [Photo] {
        let trimmed = keyword.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return photos }

        return photos.filter { photo in
            photo.author.localizedCaseInsensitiveContains(trimmed)
                || photo.id.localizedCaseInsensitiveContains(trimmed)
        }
    }

    static func sort(_ photos: [Photo], by order: FavoritesSortOrder) -> [Photo] {
        switch order {
        case .recent:
            return photos
        case .author:
            return photos.enumerated()
                .sorted { lhs, rhs in
                    let result = lhs.element.author
                        .localizedCaseInsensitiveCompare(rhs.element.author)
                    if result == .orderedSame {
                        return lhs.offset < rhs.offset
                    }
                    return result == .orderedAscending
                }
                .map(\.element)
        }
    }
}
