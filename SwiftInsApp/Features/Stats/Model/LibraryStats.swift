import Foundation

/// 本地数据概览：把收藏、收藏夹与浏览历史汇总成可直接展示的数字。
///
/// 计算保持为纯逻辑，不读存储也不依赖 UIKit，便于单独写单测。
struct LibraryStats: Equatable {

    /// 单个作者的收藏数量。
    struct AuthorCount: Equatable {
        let author: String
        let count: Int
    }

    /// 收藏图片的比例分类：每张图只会归入其中一类，三类数量相加等于收藏总数。
    enum Ratio: CaseIterable {
        case landscape
        case portrait
        case square

        var titleKey: String {
            switch self {
            case .landscape:
                return "search.filter.landscape"
            case .portrait:
                return "search.filter.portrait"
            case .square:
                return "search.filter.square"
            }
        }

        /// 方形沿用搜索页比例筛选的 5% 误差，接近正方形的图片归入方形，
        /// 保证与筛选结果口径一致且不重复计数。
        init(photo: Photo) {
            if PhotoOrientationFilter.square.matches(photo) {
                self = .square
            } else if photo.width > photo.height {
                self = .landscape
            } else {
                self = .portrait
            }
        }
    }

    let favoriteCount: Int
    let collectionCount: Int
    /// 收藏夹里的图片总数；同一张图出现在多个收藏夹里会重复计入。
    let collectionPhotoCount: Int
    let historyCount: Int
    /// 收藏涉及的去重作者数。
    let authorCount: Int
    /// 收藏最多的作者，按数量降序、同数量按作者名升序，最多 `topAuthorLimit` 位。
    let topAuthors: [AuthorCount]
    /// 与 `Ratio.allCases` 一一对应的数量。
    let ratioCounts: [Int]

    /// 三类数据都为空时展示空态引导。
    var isEmpty: Bool {
        favoriteCount == 0 && collectionCount == 0 && historyCount == 0
    }

    func count(for ratio: Ratio) -> Int {
        let index = Ratio.allCases.firstIndex(of: ratio) ?? 0
        return ratioCounts.indices.contains(index) ? ratioCounts[index] : 0
    }

    /// 某个比例占收藏的百分比，四舍五入到整数；没有收藏时为 0。
    func percent(for ratio: Ratio) -> Int {
        guard favoriteCount > 0 else { return 0 }
        let value = Double(count(for: ratio)) / Double(favoriteCount) * 100
        return Int(value.rounded())
    }

    init(
        favorites: [Photo],
        collections: [PhotoCollection],
        history: [BrowsingHistoryEntry],
        topAuthorLimit: Int = 3
    ) {
        favoriteCount = favorites.count
        collectionCount = collections.count
        collectionPhotoCount = collections.reduce(0) { $0 + $1.photos.count }
        historyCount = history.count

        var countsByAuthor: [String: Int] = [:]
        for photo in favorites {
            countsByAuthor[photo.author, default: 0] += 1
        }
        authorCount = countsByAuthor.count
        topAuthors = countsByAuthor
            .map { AuthorCount(author: $0.key, count: $0.value) }
            .sorted { lhs, rhs in
                lhs.count == rhs.count ? lhs.author < rhs.author : lhs.count > rhs.count
            }
            .prefix(max(topAuthorLimit, 0))
            .map { $0 }

        var counts = [Int](repeating: 0, count: Ratio.allCases.count)
        for photo in favorites {
            counts[Ratio.allCases.firstIndex(of: Ratio(photo: photo)) ?? 0] += 1
        }
        ratioCounts = counts
    }
}
