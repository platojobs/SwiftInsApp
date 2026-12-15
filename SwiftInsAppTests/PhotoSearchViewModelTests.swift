import XCTest
@testable import SwiftInsApp

/// 搜索页目录索引：热门作者聚合与作者作品查询。
@MainActor
final class PhotoSearchViewModelTests: XCTestCase {

    func testCatalogAggregatesAuthorsByPhotoCount() async {
        let service = StubCatalogService(pages: [
            1: [
                Self.makePhoto(id: "1", author: "Alice"),
                Self.makePhoto(id: "2", author: "Alice"),
                Self.makePhoto(id: "3", author: "Alice"),
                Self.makePhoto(id: "4", author: "Bob")
            ]
        ])
        let viewModel = PhotoSearchViewModel(service: service)

        viewModel.prepareCatalog()
        await waitUntil { viewModel.authors.count == 2 }

        XCTAssertEqual(viewModel.authors[0].name, "Alice")
        XCTAssertEqual(viewModel.authors[0].photoCount, 3)
        XCTAssertEqual(viewModel.authors[1].name, "Bob")
        XCTAssertEqual(viewModel.authors[1].photoCount, 1)
        XCTAssertEqual(viewModel.photos(forAuthor: "Alice").count, 3)
    }

    func testAuthorsAreLimitedToDisplayCap() async {
        let photos = (0..<15).map { index in
            Self.makePhoto(id: String(index), author: String(format: "Author %02d", index))
        }
        let viewModel = PhotoSearchViewModel(
            service: StubCatalogService(pages: [1: photos])
        )

        viewModel.prepareCatalog()
        await waitUntil { viewModel.authors.count == 12 }

        XCTAssertEqual(viewModel.authors.count, 12, "热门作者最多展示 12 位")
        XCTAssertEqual(
            viewModel.photos(forAuthor: "Author 00").count,
            1,
            "作者作品查询应覆盖完整目录"
        )
    }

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

private final class StubCatalogService: PhotoServiceProtocol {

    private let pages: [Int: [Photo]]

    init(pages: [Int: [Photo]]) {
        self.pages = pages
    }

    func fetchPhotos(page: Int, limit: Int) async throws -> [Photo] {
        pages[page] ?? []
    }

    func fetchPhotoDetail(id: String) async throws -> Photo {
        throw StubCatalogError()
    }
}

private struct StubCatalogError: LocalizedError {
    var errorDescription: String? { "网络异常" }
}
