import XCTest
@testable import SwiftInsApp

/// 关注作者的本地存储：关注 / 取消关注、去重、顺序与持久化。
@MainActor
final class FollowedAuthorsStoreTests: XCTestCase {

    func testToggleFollowsThenUnfollows() {
        let store = FollowedAuthorsStore(fileURL: Self.makeTempFileURL())

        XCTAssertTrue(store.authors.isEmpty)
        XCTAssertFalse(store.isFollowing("Ann"))

        store.toggle("Ann")
        XCTAssertTrue(store.isFollowing("Ann"))

        store.toggle("Ann")
        XCTAssertFalse(store.isFollowing("Ann"), "再次点按应取消关注")
        XCTAssertTrue(store.authors.isEmpty)
    }

    func testMostRecentFollowComesFirst() {
        let store = FollowedAuthorsStore(fileURL: Self.makeTempFileURL())

        store.toggle("Ann")
        store.toggle("Bob")

        XCTAssertEqual(store.authors, ["Bob", "Ann"], "最近关注的作者排在前面")
    }

    func testUnfollowUnknownAuthorKeepsList() {
        let store = FollowedAuthorsStore(fileURL: Self.makeTempFileURL())
        store.toggle("Ann")

        store.unfollow("Bob")

        XCTAssertEqual(store.authors, ["Ann"])
    }

    func testFollowedAuthorsPersistAcrossLaunches() {
        let url = Self.makeTempFileURL()
        let store = FollowedAuthorsStore(fileURL: url)
        store.toggle("Ann")
        store.toggle("Bob")

        let restored = waitForPersistedAuthors(["Bob", "Ann"], url: url)
        XCTAssertEqual(restored, ["Bob", "Ann"], "关注的作者应写入本地并在重启后恢复")
    }

    // MARK: - Helpers

    /// 写盘在后台队列进行，这里轮询等待文件落盘后重新读取。
    private func waitForPersistedAuthors(
        _ expected: [String],
        url: URL,
        timeout: TimeInterval = 3
    ) -> [String] {
        let deadline = Date().addingTimeInterval(timeout)
        var latest = FollowedAuthorsStore(fileURL: url).authors

        while latest != expected, Date() < deadline {
            Thread.sleep(forTimeInterval: 0.02)
            latest = FollowedAuthorsStore(fileURL: url).authors
        }
        return latest
    }

    private static func makeTempFileURL() -> URL {
        FileManager.default.temporaryDirectory
            .appendingPathComponent("followed-authors-tests-\(UUID().uuidString)", isDirectory: true)
            .appendingPathComponent("followedAuthors.json")
    }
}
