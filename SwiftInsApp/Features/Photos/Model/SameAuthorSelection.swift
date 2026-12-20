import Foundation

/// 「选中同作者」的判定规则：按作者名比较，忽略大小写与首尾空白，抽成纯函数便于单元测试。
enum SameAuthorSelection {

    /// 找出与 `photo` 同作者的全部图片 ID；作者名为空时把空作者的图片视为同一组。
    static func ids(sharingAuthorOf photo: Photo, in photos: [Photo]) -> Set<String> {
        let key = normalized(photo.author)
        return Set(
            photos
                .filter { normalized($0.author).localizedCaseInsensitiveCompare(key) == .orderedSame }
                .map(\.id)
        )
    }

    private static func normalized(_ author: String) -> String {
        author.trimmingCharacters(in: .whitespacesAndNewlines)
    }
}
