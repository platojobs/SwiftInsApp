import Combine
import Foundation

/// 今日精选：按当天日期确定性地挑一页图片，同一天进入看到同一批。
@MainActor
final class DailyPicksViewModel {

    enum ViewState: Equatable {
        case idle
        case loading
        case loaded
        case empty
        case failed(String)
    }

    /// 每天推荐的数量。
    static let batchSize = 6
    /// 可选页码池：与换批步长互质，连续「换一批」不会绕回同一页。
    static let pagePool = 50
    /// 每次换一批往后挪的页数。
    static let batchStep = 7

    @Published private(set) var photos: [Photo] = []
    @Published private(set) var state: ViewState = .idle

    let date: Date

    private let service: any PhotoServiceProtocol
    private let calendar: Calendar
    private var batch = 0
    private var requestTask: Task<Void, Never>?

    init(
        service: any PhotoServiceProtocol = AppEnvironment.makePhotoService(),
        date: Date = Date(),
        calendar: Calendar = .current
    ) {
        self.service = service
        self.date = date
        self.calendar = calendar
    }

    deinit {
        requestTask?.cancel()
    }

    /// 当前批次对应的页码。
    var currentPage: Int {
        Self.page(for: date, batch: batch, calendar: calendar)
    }

    /// 由一年中的第几天推得页码，保证同一天始终落在同一页。
    static func page(for date: Date, batch: Int = 0, calendar: Calendar = .current) -> Int {
        let dayOfYear = calendar.ordinality(of: .day, in: .year, for: date) ?? 1
        let offset = (dayOfYear - 1 + batch * batchStep) % pagePool
        return offset + 1
    }

    /// 顶部日期文案，随语言环境变化，例如「12月20日」。
    var dateText: String {
        let formatter = DateFormatter()
        formatter.locale = Locale.current
        formatter.setLocalizedDateFormatFromTemplate("MMMd")
        return formatter.string(from: date)
    }

    func load() {
        guard case .idle = state else { return }
        request()
    }

    /// 换一批：往后挪到另一页；请求中禁用，避免连点跳过批次。
    func shuffle() {
        guard state != .loading else { return }
        batch += 1
        request()
    }

    func retry() {
        guard state != .loading else { return }
        request()
    }

    private func request() {
        requestTask?.cancel()
        state = .loading
        let page = currentPage
        requestTask = Task { [weak self] in
            await self?.fetch(page: page)
        }
    }

    private func fetch(page: Int) async {
        do {
            let items = try await service.fetchPhotos(page: page, limit: Self.batchSize)
            guard !Task.isCancelled else { return }
            photos = items
            state = items.isEmpty ? .empty : .loaded
        } catch {
            guard !Task.isCancelled else { return }
            photos = []
            let message = (error as? LocalizedError)?.errorDescription ?? error.localizedDescription
            state = .failed(message)
        }
    }
}
