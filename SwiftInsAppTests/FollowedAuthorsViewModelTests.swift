import XCTest
@testable import SwiftInsApp

/// 关注作者页 ViewModel：把关注列表与作者目录合并，取消关注后即时更新，目录失败有明确状态。
@MainActor
final class FollowedAuthorsViewModelTests: XCTestCase {

    func testLoadMergesFollowedAuthorsWithCatalog() async {
        let store = FollowedAuthorsStore(fileURL: Self.makeTempFileURL())
        store.toggle("Ann")
        store.toggle("Bob")

        let viewModel = FollowedAuthorsViewModel(
            store: store,
            catalog: AuthorCatalogStore(service: StubAuthorCatalogService())
        )
        viewModel.load()
        await waitUntil { viewModel.state == .loaded }

        XCTAssertEqual(viewModel.rows.map(\.name), ["Bob", "Ann"], "最近关注的排在前面")
        XCTAssertEqual(viewModel.rows.map(\.photoCount), [2, 3], "作品数来自作者目录")
        XCTAssertNotNil(viewModel.rows.first?.coverPhoto, "有关目录数据时应带上封面")
        XCTAssertEqual(viewModel.photos(forAuthor: "Ann").count, 3, "应能取到该作者的全部作品")
    }

    func testUnfollowRemovesRowAndEndsInEmptyState() async {
        let store = FollowedAuthorsStore(fileURL: Self.makeTempFileURL())
        store.toggle("Ann")

        let viewModel = FollowedAuthorsViewModel(
            store: store,
            catalog: AuthorCatalogStore(service: StubAuthorCatalogService())
        )
        viewModel.load()
        await waitUntil { viewModel.state == .loaded }
        XCTAssertEqual(viewModel.rows.count, 1)

        viewModel.unfollow("Ann")
        await waitUntil { viewModel.state == .empty }

        XCTAssertTrue(viewModel.rows.isEmpty)
        XCTAssertFalse(store.isFollowing("Ann"))
    }

    func testEmptyStateWhenNothingIsFollowed() async {
        let viewModel = FollowedAuthorsViewModel(
            store: FollowedAuthorsStore(fileURL: Self.makeTempFileURL()),
            catalog: AuthorCatalogStore(service: StubAuthorCatalogService())
        )

        viewModel.load()
        await waitUntil { viewModel.state == .empty }

        XCTAssertTrue(viewModel.rows.isEmpty, "没有关注时不必加载作者目录")
    }

    func testCatalogFailureSurfacesError() async {
        let store = FollowedAuthorsStore(fileURL: Self.makeTempFileURL())
        store.toggle("Ann")

        let viewModel = FollowedAuthorsViewModel(
            store: store,
            catalog: AuthorCatalogStore(service: StubAuthorCatalogService(fails: true))
        )
        viewModel.load()
        await waitUntil { viewModel.state == .failed("网络异常") }

        XCTAssertTrue(viewModel.rows.isEmpty)
    }

    // MARK: - Helpers

    private func waitUntil(
        timeout: TimeInterval = 5,
        _ condition: () -> Bool,
        file: StaticString = #filePath,
        line: UInt = #line
    ) async {
        let deadline = Date().addingTimeInterval(timeout)
        while !condition(), Date() < deadline {
            try? await Task.sleep(nanoseconds: 10_000_000)
        }
        XCTAssertTrue(condition(), "等待条件超时", file: file, line: line)
    }

    private static func makeTempFileURL() -> URL {
        FileManager.default.temporaryDirectory
            .appendingPathComponent("followed-authors-vm-\(UUID().uuidString)", isDirectory: true)
            .appendingPathComponent("followedAuthors.json")
    }
}

/// 固定作者目录：Ann 3 张、Bob 2 张，可切换为请求失败。
private final class StubAuthorCatalogService: PhotoServiceProtocol {

    private let fails: Bool

    init(fails: Bool = false) {
        self.fails = fails
    }

    func fetchPhotos(page: Int, limit: Int) async throws -> [Photo] {
        guard !fails else { throw StubAuthorCatalogError() }
        guard page == 1 else { return [] }
        return [
            Self.makePhoto(id: "1", author: "Ann"),
            Self.makePhoto(id: "2", author: "Ann"),
            Self.makePhoto(id: "3", author: "Ann"),
            Self.makePhoto(id: "4", author: "Bob"),
            Self.makePhoto(id: "5", author: "Bob")
        ]
    }

    func fetchPhotoDetail(id: String) async throws -> Photo {
        throw StubAuthorCatalogError()
    }

    private static func makePhoto(id: String, author: String) -> Photo {
        let url = URL(string: "https://picsum.photos/id/\(id)/600/600")!
        return Photo(
            id: id,
            author: author,
            width: 600,
            height: 600,
            url: url,
            downloadUrl: url
        )
    }
}

private struct StubAuthorCatalogError: LocalizedError {
    var errorDescription: String? { "网络异常" }
}
