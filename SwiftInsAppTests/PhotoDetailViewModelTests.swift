import XCTest
@testable import SwiftInsApp

/// 详情 ViewModel：加载成功替换为最新信息，失败保留列表数据并暴露错误与重试能力。
@MainActor
final class PhotoDetailViewModelTests: XCTestCase {

    func testLoadReplacesPhotoWithDetailedResponse() async {
        let initial = Self.makePhoto(id: "1", author: "Initial", width: 600)
        let detailed = Self.makePhoto(id: "1", author: "Detailed", width: 2000)
        let viewModel = PhotoDetailViewModel(
            photo: initial,
            service: StubDetailService(results: [.success(detailed)])
        )

        await viewModel.load()

        XCTAssertEqual(viewModel.photo.author, "Detailed")
        XCTAssertEqual(viewModel.photo.width, 2000)
        XCTAssertNil(viewModel.errorMessage)
    }

    func testLoadFailureKeepsOriginalPhotoAndExposesError() async {
        let initial = Self.makePhoto(id: "1", author: "Initial", width: 600)
        let viewModel = PhotoDetailViewModel(
            photo: initial,
            service: StubDetailService(results: [.failure(StubDetailError())])
        )

        await viewModel.load()

        XCTAssertEqual(viewModel.photo.id, "1", "加载失败应继续展示列表中的图片")
        XCTAssertEqual(viewModel.photo.author, "Initial")
        XCTAssertEqual(viewModel.errorMessage, localized("detail.loadFallback"))
    }

    func testRetryAfterFailureSucceeds() async {
        let initial = Self.makePhoto(id: "1", author: "Initial", width: 600)
        let detailed = Self.makePhoto(id: "1", author: "Detailed", width: 2000)
        let viewModel = PhotoDetailViewModel(
            photo: initial,
            service: StubDetailService(results: [
                .failure(StubDetailError()),
                .success(detailed)
            ])
        )

        await viewModel.load()
        XCTAssertNotNil(viewModel.errorMessage)

        await viewModel.load()

        XCTAssertEqual(viewModel.photo.author, "Detailed", "重试成功后应更新为最新信息")
        XCTAssertNil(viewModel.errorMessage, "重试成功后应清除错误提示")
    }

    private static func makePhoto(id: String, author: String, width: Int) -> Photo {
        let url = URL(string: "https://picsum.photos/id/\(id)/\(width)/800")!
        return Photo(
            id: id,
            author: author,
            width: width,
            height: 800,
            url: url,
            downloadUrl: url
        )
    }
}

/// 按顺序返回预设的详情结果，用来模拟失败后重试成功。
private final class StubDetailService: PhotoServiceProtocol {

    private var results: [Result<Photo, Error>]

    init(results: [Result<Photo, Error>]) {
        self.results = results
    }

    func fetchPhotos(page: Int, limit: Int) async throws -> [Photo] {
        []
    }

    func fetchPhotoDetail(id: String) async throws -> Photo {
        guard !results.isEmpty else { throw StubDetailError() }
        return try results.removeFirst().get()
    }
}

private struct StubDetailError: LocalizedError {
    var errorDescription: String? { "网络异常" }
}
