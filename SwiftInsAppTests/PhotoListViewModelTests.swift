import XCTest
@testable import SwiftInsApp

/// 图库列表 ViewModel：分页失败保留内容并暴露重试，刷新失败不覆盖已有内容。
@MainActor
final class PhotoListViewModelTests: XCTestCase {

    func testLoadMoreFailureKeepsPhotosAndExposesRetry() async {
        let service = StubPhotoService(responses: [
            1: [.success(Self.makePhotos(count: 20, offset: 0))],
            2: [.failure(StubError())]
        ])
        let viewModel = PhotoListViewModel(service: service, pageSize: 20)

        viewModel.loadInitial()
        await waitUntil { viewModel.state == .loaded }
        XCTAssertEqual(viewModel.photos.count, 20)

        viewModel.loadMoreIfNeeded(at: 19)
        await waitUntil { viewModel.loadMoreErrorMessage != nil }

        XCTAssertEqual(viewModel.photos.count, 20, "加载更多失败时应保留已有图片")
        XCTAssertEqual(viewModel.state, .loaded, "加载更多失败不应把已有内容切换为失败态")
        XCTAssertNotNil(viewModel.loadMoreErrorMessage, "加载更多失败应暴露底部重试入口")
    }

    func testRetryLoadMoreRecoversAfterFailure() async {
        let service = StubPhotoService(responses: [
            1: [.success(Self.makePhotos(count: 20, offset: 0))],
            2: [.failure(StubError()), .success(Self.makePhotos(count: 20, offset: 20))]
        ])
        let viewModel = PhotoListViewModel(service: service, pageSize: 20)

        viewModel.loadInitial()
        await waitUntil { viewModel.state == .loaded }
        viewModel.loadMoreIfNeeded(at: 19)
        await waitUntil { viewModel.loadMoreErrorMessage != nil }

        viewModel.retryLoadMore()
        await waitUntil { viewModel.photos.count == 40 }

        XCTAssertEqual(viewModel.photos.count, 40, "点击重试后应成功加载下一页")
        XCTAssertNil(viewModel.loadMoreErrorMessage, "重试成功后应清除失败提示")
    }

    func testRefreshFailureKeepsExistingPhotosAndExposesMessage() async {
        let service = StubPhotoService(responses: [
            1: [.success(Self.makePhotos(count: 20, offset: 0)), .failure(StubError())]
        ])
        let viewModel = PhotoListViewModel(service: service, pageSize: 20)

        viewModel.loadInitial()
        await waitUntil { viewModel.state == .loaded }
        XCTAssertEqual(viewModel.photos.count, 20)

        await viewModel.refresh()

        XCTAssertEqual(viewModel.photos.count, 20, "刷新失败时应保留已有图片")
        XCTAssertEqual(viewModel.state, .loaded, "刷新失败不应把已有内容切换为失败态")
        XCTAssertNotNil(viewModel.refreshErrorMessage, "刷新失败应提示用户")

        viewModel.clearRefreshError()
        XCTAssertNil(viewModel.refreshErrorMessage)
    }

    /// 等待异步请求在后台 Task 中完成后满足条件。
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

    private static func makePhotos(count: Int, offset: Int) -> [Photo] {
        (0..<count).map { index in
            let id = String(offset + index)
            let url = URL(string: "https://picsum.photos/id/\(id)/1000/800")!
            return Photo(
                id: id,
                author: "Author \(id)",
                width: 1000,
                height: 800,
                url: url,
                downloadUrl: url
            )
        }
    }
}

/// 按页码依次返回预设结果，用来模拟请求成功与失败。
private final class StubPhotoService: PhotoServiceProtocol {

    private var responses: [Int: [Result<[Photo], Error>]]

    init(responses: [Int: [Result<[Photo], Error>]]) {
        self.responses = responses
    }

    func fetchPhotos(page: Int, limit: Int) async throws -> [Photo] {
        var queue = responses[page] ?? []
        guard !queue.isEmpty else { return [] }
        let result = queue.removeFirst()
        responses[page] = queue
        return try result.get()
    }

    func fetchPhotoDetail(id: String) async throws -> Photo {
        throw StubError()
    }
}

private struct StubError: LocalizedError {
    var errorDescription: String? { "网络异常" }
}
