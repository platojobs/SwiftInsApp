import XCTest
@testable import SwiftInsApp

/// 今日精选 ViewModel：同日确定性选页、换一批换页、失败与空态都有明确状态。
@MainActor
final class DailyPicksViewModelTests: XCTestCase {

    private let fixedDate = Date(timeIntervalSince1970: 1_700_000_000)
    private let calendar: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Asia/Shanghai")!
        return calendar
    }()

    func testSameDayAlwaysUsesTheSamePage() {
        let first = DailyPicksViewModel.page(for: fixedDate, calendar: calendar)
        let second = DailyPicksViewModel.page(for: fixedDate, calendar: calendar)

        XCTAssertEqual(first, second, "同一天应落到同一页，推荐可复现")
        XCTAssertTrue((1...DailyPicksViewModel.pagePool).contains(first), "页码应落在页池内")

        let viewModel = DailyPicksViewModel(
            service: StubDailyPicksService(),
            date: fixedDate,
            calendar: calendar
        )
        XCTAssertEqual(viewModel.currentPage, first, "初始批次应使用当天页码")
    }

    func testConsecutiveDaysUseDifferentPages() {
        let today = DailyPicksViewModel.page(for: fixedDate, calendar: calendar)
        let tomorrow = DailyPicksViewModel.page(
            for: fixedDate.addingTimeInterval(86_400),
            calendar: calendar
        )

        XCTAssertNotEqual(today, tomorrow, "换一天应换一批推荐")
    }

    func testBatchesCoverDistinctPages() {
        let pages = (0..<DailyPicksViewModel.pagePool).map { batch in
            DailyPicksViewModel.page(for: fixedDate, batch: batch, calendar: calendar)
        }

        XCTAssertEqual(
            Set(pages).count,
            DailyPicksViewModel.pagePool,
            "连续换一批应逐页轮转，不重复同一页"
        )
    }

    func testLoadFillsBatchAndShuffleMovesToAnotherPage() async {
        let service = StubDailyPicksService()
        let viewModel = DailyPicksViewModel(
            service: service,
            date: fixedDate,
            calendar: calendar
        )
        let firstPage = viewModel.currentPage

        viewModel.load()
        await waitUntil { viewModel.state == .loaded }

        XCTAssertEqual(viewModel.photos.count, DailyPicksViewModel.batchSize, "应展示一整批推荐")
        XCTAssertEqual(service.requestedPages, [firstPage])

        viewModel.shuffle()
        await waitUntil { viewModel.currentPage != firstPage && viewModel.state == .loaded }

        XCTAssertEqual(service.requestedPages, [firstPage, viewModel.currentPage], "换一批应请求新页码")
        XCTAssertEqual(viewModel.photos.first?.id, "\(viewModel.currentPage)-0", "应展示新页码下的图片")
    }

    func testEmptyPageReportsEmptyState() async {
        let page = DailyPicksViewModel.page(for: fixedDate, calendar: calendar)
        let service = StubDailyPicksService(emptyPages: [page])
        let viewModel = DailyPicksViewModel(
            service: service,
            date: fixedDate,
            calendar: calendar
        )

        viewModel.load()
        await waitUntil { viewModel.state == .empty }

        XCTAssertTrue(viewModel.photos.isEmpty, "空页应保持空列表")
    }

    func testFailureSurfacesMessageAndRetryRecovers() async {
        let page = DailyPicksViewModel.page(for: fixedDate, calendar: calendar)
        let service = StubDailyPicksService(failingPages: [page])
        let viewModel = DailyPicksViewModel(
            service: service,
            date: fixedDate,
            calendar: calendar
        )

        viewModel.load()
        await waitUntil { viewModel.state == .failed("网络异常") }
        XCTAssertTrue(viewModel.photos.isEmpty, "加载失败时不应留下残留图片")

        service.clearFailures()
        viewModel.retry()
        await waitUntil { viewModel.state == .loaded }

        XCTAssertEqual(viewModel.photos.count, DailyPicksViewModel.batchSize, "重试成功后应展示推荐")
    }

    /// 等待后台 Task 完成请求后满足条件。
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
}

/// 按页码生成图片，并记录请求过的页码；可指定空页与失败页。
private final class StubDailyPicksService: PhotoServiceProtocol {

    private(set) var requestedPages: [Int] = []
    private var failedPages: Set<Int>
    private let emptyPages: Set<Int>

    init(failingPages: Set<Int> = [], emptyPages: Set<Int> = []) {
        self.failedPages = failingPages
        self.emptyPages = emptyPages
    }

    func clearFailures() {
        failedPages = []
    }

    func fetchPhotos(page: Int, limit: Int) async throws -> [Photo] {
        requestedPages.append(page)
        if failedPages.contains(page) {
            throw StubDailyPicksError()
        }
        guard !emptyPages.contains(page) else { return [] }

        return (0..<limit).map { index in
            let id = "\(page)-\(index)"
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

    func fetchPhotoDetail(id: String) async throws -> Photo {
        throw StubDailyPicksError()
    }
}

private struct StubDailyPicksError: LocalizedError {
    var errorDescription: String? { "网络异常" }
}
