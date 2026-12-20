import XCTest
@testable import SwiftInsApp

/// 收藏夹本地存储：创建、重命名、删除、去重添加与持久化。
@MainActor
final class CollectionsStoreTests: XCTestCase {

    func testCreateRenameAndDeleteCollection() {
        let store = CollectionsStore(fileURL: Self.makeTempFileURL())
        XCTAssertTrue(store.collections.isEmpty)

        let collection = store.create(name: "  旅行  ")
        XCTAssertEqual(collection.name, "旅行", "创建时应去除首尾空格")
        XCTAssertEqual(store.collections.count, 1)

        store.rename(id: collection.id, to: "城市")
        XCTAssertEqual(store.collections.first?.name, "城市")

        store.delete(id: collection.id)
        XCTAssertTrue(store.collections.isEmpty)
    }

    func testAddPhotoDeduplicatesAndRemove() {
        let store = CollectionsStore(fileURL: Self.makeTempFileURL())
        let collection = store.create(name: "旅行")
        let photo = Self.makePhoto(id: "1")

        store.add(photo, to: collection.id)
        store.add(photo, to: collection.id)

        XCTAssertEqual(store.collections.first?.photos.count, 1, "同一张图片不应重复加入")
        XCTAssertTrue(store.contains(photoID: photo.id, in: collection.id))

        store.remove(photoID: photo.id, from: collection.id)
        XCTAssertEqual(store.collections.first?.photos.count, 0)
        XCTAssertFalse(store.contains(photoID: photo.id, in: collection.id))
    }

    func testRemoveMultiplePhotosAtOnce() {
        let store = CollectionsStore(fileURL: Self.makeTempFileURL())
        let collection = store.create(name: "旅行")
        let first = Self.makePhoto(id: "1")
        let second = Self.makePhoto(id: "2")
        let third = Self.makePhoto(id: "3")

        [first, second, third].forEach { store.add($0, to: collection.id) }
        XCTAssertEqual(store.collections.first?.photos.count, 3)

        store.remove(photoIDs: [first.id, third.id], from: collection.id)

        XCTAssertEqual(store.collections.first?.photos.map(\.id), [second.id])
        XCTAssertFalse(store.contains(photoID: first.id, in: collection.id))
        XCTAssertTrue(store.contains(photoID: second.id, in: collection.id))
    }

    func testReplacePhotosRestoresSnapshot() {
        let store = CollectionsStore(fileURL: Self.makeTempFileURL())
        let collection = store.create(name: "旅行")
        let photos = ["1", "2"].map { Self.makePhoto(id: $0) }
        photos.forEach { store.add($0, to: collection.id) }
        let snapshot = photos

        store.remove(photoIDs: Set(snapshot.map(\.id)), from: collection.id)
        XCTAssertTrue(store.collections.first?.photos.isEmpty == true)

        store.replacePhotos(snapshot, in: collection.id)
        XCTAssertEqual(store.collections.first?.photos.map(\.id), snapshot.map(\.id), "撤销后应恢复移除前的图片")
    }

    func testNewestCollectionComesFirst() {
        let store = CollectionsStore(fileURL: Self.makeTempFileURL())
        store.create(name: "第一个")
        store.create(name: "第二个")

        XCTAssertEqual(store.collections.map(\.name), ["第二个", "第一个"])
    }

    func testCollectionsPersistAcrossRelaunch() async {
        let fileURL = Self.makeTempFileURL()
        let store = CollectionsStore(fileURL: fileURL)
        let collection = store.create(name: "旅行")
        store.add(Self.makePhoto(id: "7"), to: collection.id)

        var reloaded: CollectionsStore?
        let deadline = Date().addingTimeInterval(3)
        while Date() < deadline {
            let candidate = CollectionsStore(fileURL: fileURL)
            // 创建收藏夹与加入图片是两次异步写入，需等到图片也落盘后再断言。
            if candidate.collections.first?.photos.first?.id == "7" {
                reloaded = candidate
                break
            }
            try? await Task.sleep(nanoseconds: 50_000_000)
        }

        XCTAssertEqual(reloaded?.collections.first?.name, "旅行")
        XCTAssertEqual(reloaded?.collections.first?.photos.first?.id, "7")
    }

    func testCoverFallsBackToFirstPhoto() {
        let store = CollectionsStore(fileURL: Self.makeTempFileURL())
        let collection = store.create(name: "旅行")

        XCTAssertNil(store.collections.first?.coverPhoto, "空收藏夹没有封面")
        XCTAssertNil(store.collections.first?.coverPhotoID, "新建收藏夹使用自动封面")

        ["1", "2"].forEach { store.add(Self.makePhoto(id: $0), to: collection.id) }

        XCTAssertEqual(store.collections.first?.coverPhoto?.id, "1", "未设置封面时取第一张")
    }

    func testSetCustomCoverAndResetToAutomatic() {
        let store = CollectionsStore(fileURL: Self.makeTempFileURL())
        let collection = store.create(name: "旅行")
        ["1", "2"].forEach { store.add(Self.makePhoto(id: $0), to: collection.id) }

        store.setCover(photoID: "2", in: collection.id)
        XCTAssertEqual(store.collections.first?.coverPhotoID, "2")
        XCTAssertEqual(store.collections.first?.coverPhoto?.id, "2")

        store.setCover(photoID: nil, in: collection.id)
        XCTAssertNil(store.collections.first?.coverPhotoID)
        XCTAssertEqual(store.collections.first?.coverPhoto?.id, "1", "恢复自动后回到第一张")
    }

    func testSetCoverIgnoresPhotoOutsideCollection() {
        let store = CollectionsStore(fileURL: Self.makeTempFileURL())
        let collection = store.create(name: "旅行")
        ["1", "2"].forEach { store.add(Self.makePhoto(id: $0), to: collection.id) }

        store.setCover(photoID: "99", in: collection.id)
        XCTAssertNil(store.collections.first?.coverPhotoID, "不在收藏夹里的图片不能当封面")

        // 自定义封面被移出收藏夹后，列表退回第一张，避免出现空白封面。
        store.setCover(photoID: "2", in: collection.id)
        store.remove(photoID: "2", from: collection.id)
        XCTAssertEqual(store.collections.first?.coverPhoto?.id, "1")
    }

    func testLegacyJSONWithoutCoverPhotoIDDecodesAsAutomatic() throws {
        let legacy = """
        [{
          "id": "legacy",
          "name": "旅行",
          "createdAt": 0,
          "photos": []
        }]
        """

        let collections = try JSONDecoder().decode(
            [PhotoCollection].self,
            from: Data(legacy.utf8)
        )

        XCTAssertEqual(collections.first?.id, "legacy")
        XCTAssertNil(collections.first?.coverPhotoID, "旧版本 JSON 缺少封面字段时应视为自动封面")
        XCTAssertNil(collections.first?.coverPhoto)
    }

    func testMergeAppendsUniquePhotosAndDeletesSource() {
        let store = CollectionsStore(fileURL: Self.makeTempFileURL())
        let target = store.create(name: "目标")
        let source = store.create(name: "来源")
        let shared = Self.makePhoto(id: "1")

        store.add(shared, to: target.id)
        [shared, Self.makePhoto(id: "2")].forEach { store.add($0, to: source.id) }

        store.merge(id: source.id, into: target.id)

        XCTAssertEqual(store.collections.count, 1)
        XCTAssertEqual(store.collections.first?.name, "目标")
        XCTAssertEqual(
            store.collections.first?.photos.map(\.id),
            ["1", "2"],
            "重复图片只保留一份，新图片按来源顺序追加"
        )
        XCTAssertFalse(store.collections.contains { $0.id == source.id }, "来源收藏夹应被删除")
    }

    func testMergeIntoItselfAndUnknownIDsKeepCollections() {
        let store = CollectionsStore(fileURL: Self.makeTempFileURL())
        let collection = store.create(name: "旅行")
        store.add(Self.makePhoto(id: "1"), to: collection.id)

        store.merge(id: collection.id, into: collection.id)
        XCTAssertEqual(store.collections.count, 1, "不能把收藏夹合并到自己")

        store.merge(id: "missing", into: collection.id)
        store.merge(id: collection.id, into: "missing")
        XCTAssertEqual(store.collections.count, 1, "未知收藏夹不应改变现有数据")
        XCTAssertEqual(store.collections.first?.photos.map(\.id), ["1"])
    }

    private static func makeTempFileURL() -> URL {
        FileManager.default.temporaryDirectory
            .appendingPathComponent("collections-tests-\(UUID().uuidString)", isDirectory: true)
            .appendingPathComponent("collections.json")
    }

    private static func makePhoto(id: String) -> Photo {
        let url = URL(string: "https://picsum.photos/id/\(id)/600/600")!
        return Photo(
            id: id,
            author: "Author \(id)",
            width: 600,
            height: 600,
            url: url,
            downloadUrl: url
        )
    }
}
