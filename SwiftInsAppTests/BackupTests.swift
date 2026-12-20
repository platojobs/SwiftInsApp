import XCTest
@testable import SwiftInsApp

/// 备份与恢复：编解码校验、合并策略，以及写回各类本地存储后的结果。
@MainActor
final class BackupTests: XCTestCase {

    func testEncodeDecodeRoundTrip() throws {
        let snapshot = Self.makeSnapshot()
        let data = try BackupCodec.encode(snapshot)
        let decoded = try BackupCodec.decode(data)

        XCTAssertEqual(decoded, snapshot, "备份编码后应能原样解码")
        XCTAssertEqual(decoded.version, AppBackupSnapshot.currentVersion)
        XCTAssertEqual(decoded.collectionPhotoCount, 2, "收藏夹图片总数应统计正确")
        XCTAssertFalse(decoded.isEmpty)
    }

    func testEmptySnapshotIsReportedAsEmpty() {
        let snapshot = AppBackupSnapshot(favorites: [], collections: [], history: [])
        XCTAssertTrue(snapshot.isEmpty)
    }

    func testDecodeRejectsEmptyData() {
        XCTAssertThrowsError(try BackupCodec.decode(Data())) { error in
            XCTAssertEqual(error as? BackupError, .emptyFile)
        }
    }

    func testDecodeRejectsCorruptedData() {
        let data = Data("not a backup".utf8)
        XCTAssertThrowsError(try BackupCodec.decode(data)) { error in
            XCTAssertEqual(error as? BackupError, .corrupted)
        }
    }

    func testDecodeRejectsUnsupportedVersion() throws {
        var json = try XCTUnwrap(
            JSONSerialization.jsonObject(with: BackupCodec.encode(Self.makeSnapshot())) as? [String: Any]
        )
        json["version"] = AppBackupSnapshot.currentVersion + 1
        let data = try JSONSerialization.data(withJSONObject: json)

        XCTAssertThrowsError(try BackupCodec.decode(data)) { error in
            XCTAssertEqual(
                error as? BackupError,
                .unsupportedVersion(AppBackupSnapshot.currentVersion + 1)
            )
        }
    }

    func testWriteFileProducesDecodableJSON() throws {
        let snapshot = Self.makeSnapshot()
        let url = try BackupCodec.writeFile(snapshot)

        XCTAssertTrue(FileManager.default.fileExists(atPath: url.path))
        XCTAssertEqual(url.pathExtension, "json")
        XCTAssertTrue(url.lastPathComponent.hasPrefix("SwiftIns-Backup-"))

        let decoded = try BackupCodec.decode(try Data(contentsOf: url))
        XCTAssertEqual(decoded, snapshot)
    }

    func testMergeFavoritesKeepsOrderAndSkipsDuplicates() {
        let existing = [Self.makePhoto(id: "1"), Self.makePhoto(id: "2")]
        let incoming = [Self.makePhoto(id: "2"), Self.makePhoto(id: "3")]

        let merged = BackupRestorer.mergedFavorites(existing: existing, incoming: incoming)

        XCTAssertEqual(merged.map(\.id), ["1", "2", "3"], "已有收藏保持在前，只追加新图片")
    }

    func testMergeCollectionsMatchesByIdOrName() {
        let existing = [
            PhotoCollection(id: "a", name: "旅行", createdAt: Date(), photos: [Self.makePhoto(id: "1")]),
            PhotoCollection(id: "b", name: "城市", createdAt: Date(), photos: [])
        ]
        let incoming = [
            // 同名不同 id：并入已有的「旅行」。
            PhotoCollection(id: "x", name: "旅行", createdAt: Date(), photos: [Self.makePhoto(id: "1"), Self.makePhoto(id: "2")]),
            // 同 id 不同名：仍视为同一个收藏夹。
            PhotoCollection(id: "b", name: "城市改名", createdAt: Date(), photos: [Self.makePhoto(id: "3")]),
            // 全新的收藏夹：追加到末尾。
            PhotoCollection(id: "c", name: "动物", createdAt: Date(), photos: [Self.makePhoto(id: "4")])
        ]

        let merged = BackupRestorer.mergedCollections(existing: existing, incoming: incoming)

        XCTAssertEqual(merged.map(\.name), ["旅行", "城市", "动物"], "同名收藏夹应合并，不应重复")
        XCTAssertEqual(merged[0].photos.map(\.id), ["1", "2"])
        XCTAssertEqual(merged[1].photos.map(\.id), ["3"])
        XCTAssertEqual(merged[2].photos.map(\.id), ["4"])
    }

    func testMergeHistoryKeepsNewestPerPhotoInDescendingOrder() {
        let older = Self.makeEntry(id: "1", viewedAt: Date(timeIntervalSince1970: 100))
        let newer = Self.makeEntry(id: "1", viewedAt: Date(timeIntervalSince1970: 300))
        let other = Self.makeEntry(id: "2", viewedAt: Date(timeIntervalSince1970: 200))

        let merged = BackupRestorer.mergedHistory(existing: [older, other], incoming: [newer])

        XCTAssertEqual(merged.map(\.photo.id), ["1", "2"])
        XCTAssertEqual(merged[0].viewedAt, newer.viewedAt, "同一张图应保留较新的浏览时间")
    }

    func testApplyMergeWritesToAllStores() {
        let favoritesStore = FavoritesStore(fileURL: Self.makeTempFileURL("favorites"))
        let collectionsStore = CollectionsStore(fileURL: Self.makeTempFileURL("collections"))
        let historyStore = BrowsingHistoryStore(fileURL: Self.makeTempFileURL("history"))

        favoritesStore.restore([Self.makePhoto(id: "1")])
        let collection = collectionsStore.create(name: "旅行")
        collectionsStore.add(Self.makePhoto(id: "1"), to: collection.id)
        historyStore.restore([Self.makeEntry(id: "1", viewedAt: Date(timeIntervalSince1970: 100))])

        let snapshot = AppBackupSnapshot(
            favorites: [Self.makePhoto(id: "1"), Self.makePhoto(id: "2")],
            collections: [
                PhotoCollection(
                    id: "imported",
                    name: "旅行",
                    createdAt: Date(),
                    photos: [Self.makePhoto(id: "2")]
                )
            ],
            history: [Self.makeEntry(id: "1", viewedAt: Date(timeIntervalSince1970: 300))]
        )

        let summary = BackupRestorer.apply(
            snapshot,
            strategy: .merge,
            favoritesStore: favoritesStore,
            collectionsStore: collectionsStore,
            historyStore: historyStore
        )

        XCTAssertEqual(favoritesStore.favorites.map(\.id), ["1", "2"], "合并应保留现有收藏并追加新图片")
        XCTAssertEqual(collectionsStore.collections.count, 1, "同名收藏夹应合并为一个")
        XCTAssertEqual(collectionsStore.collections.first?.photos.map(\.id), ["1", "2"])
        XCTAssertEqual(historyStore.entries.first?.viewedAt, snapshot.history.first?.viewedAt)
        XCTAssertEqual(summary, BackupRestorer.Summary(favorites: 2, collections: 1, history: 1))
    }

    func testApplyReplaceOverwritesExistingData() {
        let favoritesStore = FavoritesStore(fileURL: Self.makeTempFileURL("favorites"))
        let collectionsStore = CollectionsStore(fileURL: Self.makeTempFileURL("collections"))
        let historyStore = BrowsingHistoryStore(fileURL: Self.makeTempFileURL("history"))

        favoritesStore.restore([Self.makePhoto(id: "old")])
        collectionsStore.create(name: "旧收藏夹")
        historyStore.restore([Self.makeEntry(id: "old", viewedAt: Date(timeIntervalSince1970: 100))])

        let snapshot = AppBackupSnapshot(
            favorites: [Self.makePhoto(id: "new")],
            collections: [],
            history: []
        )

        let summary = BackupRestorer.apply(
            snapshot,
            strategy: .replace,
            favoritesStore: favoritesStore,
            collectionsStore: collectionsStore,
            historyStore: historyStore
        )

        XCTAssertEqual(favoritesStore.favorites.map(\.id), ["new"])
        XCTAssertTrue(collectionsStore.collections.isEmpty)
        XCTAssertTrue(historyStore.entries.isEmpty)
        XCTAssertEqual(summary, BackupRestorer.Summary(favorites: 1, collections: 0, history: 0))
    }

    // MARK: - Helpers

    private static func makeSnapshot() -> AppBackupSnapshot {
        AppBackupSnapshot(
            favorites: [makePhoto(id: "1"), makePhoto(id: "2")],
            collections: [
                PhotoCollection(
                    id: "c1",
                    name: "旅行",
                    createdAt: Date(timeIntervalSince1970: 1_700_000_000),
                    photos: [makePhoto(id: "1"), makePhoto(id: "2")]
                )
            ],
            history: [
                makeEntry(id: "1", viewedAt: Date(timeIntervalSince1970: 1_700_000_100)),
                makeEntry(id: "2", viewedAt: Date(timeIntervalSince1970: 1_700_000_200))
            ],
            exportedAt: Date(timeIntervalSince1970: 1_700_000_300)
        )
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

    private static func makeEntry(id: String, viewedAt: Date) -> BrowsingHistoryEntry {
        BrowsingHistoryEntry(photo: makePhoto(id: id), viewedAt: viewedAt)
    }

    private static func makeTempFileURL(_ name: String) -> URL {
        FileManager.default.temporaryDirectory
            .appendingPathComponent("backup-tests-\(UUID().uuidString)", isDirectory: true)
            .appendingPathComponent("\(name).json")
    }
}
