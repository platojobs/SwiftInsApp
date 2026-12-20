import Foundation

/// 收藏页按作者分组后的一个分区。
struct FavoritesAuthorSection: Equatable {

    let author: String
    let photos: [Photo]
}

/// 收藏页「按作者分组」的规则，抽成纯函数便于单元测试。
enum FavoritesGrouping {

    /// 按作者分组：组内保持传入顺序（沿用当前排序），分区按作者名升序排列；
    /// 作者名为空的图片统一归入 unknownAuthor 分区。
    static func sections(
        for photos: [Photo],
        unknownAuthor: String
    ) -> [FavoritesAuthorSection] {
        guard !photos.isEmpty else { return [] }

        var order: [String] = []
        var grouped: [String: [Photo]] = [:]

        for photo in photos {
            let trimmed = photo.author.trimmingCharacters(in: .whitespacesAndNewlines)
            let key = trimmed.isEmpty ? unknownAuthor : trimmed
            if grouped[key] == nil {
                order.append(key)
            }
            grouped[key, default: []].append(photo)
        }

        return order
            .sorted { lhs, rhs in
                let result = lhs.localizedCaseInsensitiveCompare(rhs)
                if result == .orderedSame {
                    return lhs < rhs
                }
                return result == .orderedAscending
            }
            .map { author in
                FavoritesAuthorSection(author: author, photos: grouped[author] ?? [])
            }
    }
}
