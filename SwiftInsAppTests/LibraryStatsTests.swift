import XCTest
@testable import SwiftInsApp

/// 数据概览：计数、作者排行、比例分类与百分比计算。
final class LibraryStatsTests: XCTestCase {

    func testCountsFavoritesCollectionsAndHistory() {
        let stats = LibraryStats(
            favorites: [makePhoto(id: "1"), makePhoto(id: "2")],
            collections: [makeCollection(id: "a", name: "A"), makeCollection(id: "b", name: "B")],
            history: [makeEntry(id: "1")]
        )

        XCTAssertEqual(stats.favoriteCount, 2)
        XCTAssertEqual(stats.collectionCount, 2)
        XCTAssertEqual(stats.historyCount, 1)
        XCTAssertFalse(stats.isEmpty)
    }

    func testCollectionPhotoCountSumsEveryCollection() {
        let first = makeCollection(id: "a", name: "A", photos: [makePhoto(id: "1"), makePhoto(id: "2")])
        let second = makeCollection(id: "b", name: "B", photos: [makePhoto(id: "2")])

        let stats = LibraryStats(favorites: [], collections: [first, second], history: [])

        XCTAssertEqual(stats.collectionPhotoCount, 3, "同一张图出现在多个收藏夹里应分别计入")
    }

    func testTopAuthorsSortedByCountThenAuthorName() {
        let favorites = [
            makePhoto(id: "1", author: "Bob"),
            makePhoto(id: "2", author: "Ann"),
            makePhoto(id: "3", author: "Ann"),
            makePhoto(id: "4", author: "Cid"),
            makePhoto(id: "5", author: "Cid"),
            makePhoto(id: "6", author: "Cid")
        ]

        let stats = LibraryStats(favorites: favorites, collections: [], history: [])

        XCTAssertEqual(stats.authorCount, 3)
        XCTAssertEqual(
            stats.topAuthors,
            [
                LibraryStats.AuthorCount(author: "Cid", count: 3),
                LibraryStats.AuthorCount(author: "Ann", count: 2),
                LibraryStats.AuthorCount(author: "Bob", count: 1)
            ]
        )
    }

    func testTopAuthorsLimitKeepsOnlyMostFavorited() {
        let favorites = ["Ann", "Ann", "Bob", "Bob", "Cid"].map { makePhoto(id: $0, author: $0) }

        let stats = LibraryStats(favorites: favorites, collections: [], history: [], topAuthorLimit: 2)

        XCTAssertEqual(stats.topAuthors.map(\.author), ["Ann", "Bob"])
    }

    func testRatioBucketsAreExclusiveAndCoverEveryFavorite() {
        let favorites: [Photo] = [
            makePhoto(id: "1", width: 1_200, height: 800),
            makePhoto(id: "2", width: 800, height: 1_200),
            makePhoto(id: "3", width: 600, height: 600),
            // 接近正方形（相差约 2%）按方形处理，口径与搜索页比例筛选一致。
            makePhoto(id: "4", width: 1_000, height: 980)
        ]

        let stats = LibraryStats(favorites: favorites, collections: [], history: [])

        XCTAssertEqual(stats.count(for: .landscape), 1)
        XCTAssertEqual(stats.count(for: .portrait), 1)
        XCTAssertEqual(stats.count(for: .square), 2)
        XCTAssertEqual(
            LibraryStats.Ratio.allCases.reduce(0) { $0 + stats.count(for: $1) },
            stats.favoriteCount,
            "三类比例相加应等于收藏总数"
        )
    }

    func testPercentRoundsToNearestInt() {
        let favorites = [
            makePhoto(id: "1", width: 1_200, height: 800),
            makePhoto(id: "2", width: 1_200, height: 800),
            makePhoto(id: "3", width: 800, height: 1_200)
        ]

        let stats = LibraryStats(favorites: favorites, collections: [], history: [])

        XCTAssertEqual(stats.percent(for: .landscape), 67)
        XCTAssertEqual(stats.percent(for: .portrait), 33)
        XCTAssertEqual(stats.percent(for: .square), 0)
    }

    func testEmptyStatsHasZeroPercentsAndIsEmpty() {
        let stats = LibraryStats(favorites: [], collections: [], history: [])

        XCTAssertTrue(stats.isEmpty)
        XCTAssertTrue(stats.topAuthors.isEmpty)
        XCTAssertEqual(stats.authorCount, 0)
        XCTAssertEqual(stats.percent(for: .landscape), 0)
    }

    // MARK: - Helpers

    private func makePhoto(
        id: String,
        author: String = "Alejandro Escamilla",
        width: Int = 600,
        height: Int = 600
    ) -> Photo {
        let url = URL(string: "https://picsum.photos/id/\(id)/600/600")!
        return Photo(
            id: id,
            author: author,
            width: width,
            height: height,
            url: url,
            downloadUrl: url
        )
    }

    private func makeCollection(id: String, name: String, photos: [Photo] = []) -> PhotoCollection {
        PhotoCollection(id: id, name: name, createdAt: Date(), photos: photos)
    }

    private func makeEntry(id: String) -> BrowsingHistoryEntry {
        BrowsingHistoryEntry(photo: makePhoto(id: id), viewedAt: Date())
    }
}
