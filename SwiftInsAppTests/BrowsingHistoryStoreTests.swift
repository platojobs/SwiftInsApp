import XCTest
@testable import SwiftInsApp

/// 浏览历史本地存储：记录去重、单条与批量移除。
@MainActor
final class BrowsingHistoryStoreTests: XCTestCase {

    func testRecordingKeepsNewestFirstAndDeduplicates() {
        let store = BrowsingHistoryStore(fileURL: Self.makeTempFileURL())
        let first = Self.makePhoto(id: "1")
        let second = Self.makePhoto(id: "2")

        store.record(first)
        store.record(second)
        store.record(first)

        XCTAssertEqual(store.entries.map(\.photo.id), ["1", "2"], "重复浏览应去重并置顶")
        XCTAssertGreaterThanOrEqual(
            store.entries[0].viewedAt,
            store.entries[1].viewedAt,
            "最近浏览应排在最前"
        )
    }

    func testRemovingMultipleIDsInOneUpdate() {
        let store = BrowsingHistoryStore(fileURL: Self.makeTempFileURL())
        ["1", "2", "3"].forEach { store.record(Self.makePhoto(id: $0)) }

        store.remove(ids: ["1", "3"])

        XCTAssertEqual(store.entries.map(\.photo.id), ["2"])
    }

    func testRemovingUnknownIDsKeepsHistory() {
        let store = BrowsingHistoryStore(fileURL: Self.makeTempFileURL())
        store.record(Self.makePhoto(id: "1"))

        store.remove(ids: ["404"])

        XCTAssertEqual(store.entries.map(\.photo.id), ["1"])
    }

    func testRestoreBringsBackDeletedEntries() {
        let store = BrowsingHistoryStore(fileURL: Self.makeTempFileURL())
        ["1", "2", "3"].forEach { store.record(Self.makePhoto(id: $0)) }
        let snapshot = store.entries

        store.remove(ids: ["2", "3"])
        XCTAssertEqual(store.entries.map(\.photo.id), ["1"])

        store.restore(snapshot)
        XCTAssertEqual(store.entries.map(\.photo.id), snapshot.map(\.photo.id), "撤销后应恢复删除前的顺序")
        XCTAssertEqual(store.entries.map(\.viewedAt), snapshot.map(\.viewedAt), "撤销后应保留原浏览时间")
    }

    private static func makePhoto(id: String) -> Photo {
        let url = URL(string: "https://picsum.photos/id/\(id)/600/600")!
        return Photo(
            id: id,
            author: "Alejandro Escamilla",
            width: 600,
            height: 600,
            url: url,
            downloadUrl: url
        )
    }

    private static func makeTempFileURL() -> URL {
        FileManager.default.temporaryDirectory
            .appendingPathComponent("browsing-history-\(UUID().uuidString)")
            .appendingPathExtension("json")
    }
}
