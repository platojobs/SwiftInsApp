import Combine
import XCTest
@testable import SwiftInsApp

/// 收藏夹列表的搜索与排序规则：名称过滤、按名称 / 图片数排序，以及排序偏好的持久化。
@MainActor
final class CollectionsQueryTests: XCTestCase {

    private let suiteName = "com.platojobs.SwiftInsApp.collectionsSortTests"

    override func tearDown() {
        UserDefaults(suiteName: suiteName)?.removePersistentDomain(forName: suiteName)
        super.tearDown()
    }

    func testFilterMatchesNameIgnoringCaseAndTrimsKeyword() {
        let collections = [
            Self.makeCollection(name: "Travel", photoCount: 0),
            Self.makeCollection(name: "城市", photoCount: 0),
            Self.makeCollection(name: "travel notes", photoCount: 0)
        ]

        XCTAssertEqual(
            CollectionsQuery.filter(collections, keyword: "  TRAVEL ").map(\.name),
            ["Travel", "travel notes"]
        )
        XCTAssertEqual(
            CollectionsQuery.filter(collections, keyword: "城市").map(\.name),
            ["城市"]
        )
        XCTAssertEqual(
            CollectionsQuery.filter(collections, keyword: "   ").count,
            3,
            "空关键字应原样返回"
        )
    }

    func testRecentOrderKeepsCreationOrder() {
        let collections = [
            Self.makeCollection(name: "Gamma", photoCount: 5),
            Self.makeCollection(name: "Alpha", photoCount: 1),
            Self.makeCollection(name: "Beta", photoCount: 3)
        ]

        XCTAssertEqual(
            CollectionsQuery.sort(collections, by: .recent).map(\.name),
            ["Gamma", "Alpha", "Beta"]
        )
    }

    func testSortByNameIsCaseInsensitiveAndStable() {
        let collections = [
            Self.makeCollection(name: "beta", photoCount: 0),
            Self.makeCollection(name: "Alpha", photoCount: 0),
            Self.makeCollection(name: "alpha", photoCount: 0),
            Self.makeCollection(name: "City", photoCount: 0)
        ]

        XCTAssertEqual(
            CollectionsQuery.sort(collections, by: .name).map(\.name),
            ["Alpha", "alpha", "beta", "City"],
            "按名称排序应忽略大小写，同名时保持创建顺序"
        )
    }

    func testSortByPhotoCountPutsLargestFirstAndKeepsTiesStable() {
        let collections = [
            Self.makeCollection(name: "Three", photoCount: 3),
            Self.makeCollection(name: "Zero", photoCount: 0),
            Self.makeCollection(name: "ThreeToo", photoCount: 3),
            Self.makeCollection(name: "One", photoCount: 1)
        ]

        XCTAssertEqual(
            CollectionsQuery.sort(collections, by: .photos).map(\.name),
            ["Three", "ThreeToo", "One", "Zero"],
            "图片多的排在前面，数量相同时保持创建顺序"
        )
    }

    func testSortStoreDefaultsToRecentAndPersistsSelection() {
        let defaults = makeDefaults()
        let store = CollectionsSortStore(defaults: defaults)
        XCTAssertEqual(store.order, .recent)

        store.set(.photos)
        XCTAssertEqual(
            CollectionsSortStore(defaults: defaults).order,
            .photos,
            "重新创建后应读取上次选择"
        )
    }

    func testSortStorePublishesOnlyWhenOrderChanges() {
        let defaults = makeDefaults()
        let store = CollectionsSortStore(defaults: defaults)
        var received: [CollectionsSortOrder] = []
        let cancellable = store.orderPublisher.sink { received.append($0) }

        store.set(.name)
        store.set(.name)

        XCTAssertEqual(received, [.recent, .name], "相同排序不应重复发布")
        cancellable.cancel()
    }

    private func makeDefaults() -> UserDefaults {
        let defaults = UserDefaults(suiteName: suiteName)!
        defaults.removePersistentDomain(forName: suiteName)
        return defaults
    }

    private static func makeCollection(name: String, photoCount: Int) -> PhotoCollection {
        PhotoCollection(
            id: UUID().uuidString,
            name: name,
            createdAt: Date(),
            photos: (0..<photoCount).map { index in
                let id = "\(name)-\(index)"
                let url = URL(string: "https://picsum.photos/id/\(index)/600/600")!
                return Photo(
                    id: id,
                    author: "Author \(index)",
                    width: 600,
                    height: 600,
                    url: url,
                    downloadUrl: url
                )
            }
        )
    }
}
