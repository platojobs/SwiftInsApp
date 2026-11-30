import Combine
import Foundation

@MainActor
final class PhotoListViewModel {

    enum ViewState: Equatable {
        case idle
        case loading
        case loaded
        case empty
        case failed(String)
    }

    @Published private(set) var photos: [Photo] = []
    @Published private(set) var state: ViewState = .idle
    @Published private(set) var isRefreshing = false
    @Published private(set) var isLoadingMore = false

    private let service: any PhotoServiceProtocol
    private let pageSize: Int
    private var nextPage = 1
    private var hasMore = true
    private var requestTask: Task<Void, Never>?

    init(service: any PhotoServiceProtocol = PhotoService(), pageSize: Int = 20) {
        self.service = service
        self.pageSize = pageSize
    }

    deinit {
        requestTask?.cancel()
    }

    func loadInitial() {
        guard case .idle = state else { return }
        reload()
    }

    func reload() {
        requestTask?.cancel()
        photos = []
        nextPage = 1
        hasMore = true
        state = .loading
        requestTask = Task { [weak self] in
            await self?.fetchFirstPage()
        }
    }

    func refresh() async {
        guard !isRefreshing else { return }
        isRefreshing = true
        requestTask?.cancel()
        nextPage = 1
        hasMore = true
        await fetchFirstPage()
        isRefreshing = false
    }

    func loadMoreIfNeeded(at index: Int) {
        guard hasMore, !isLoadingMore, case .loaded = state, index >= photos.count - 4 else { return }
        isLoadingMore = true
        requestTask?.cancel()
        requestTask = Task { [weak self] in
            guard let self else { return }
            await self.fetchNextPage()
            self.isLoadingMore = false
        }
    }

    private func fetchFirstPage() async {
        do {
            let items = try await service.fetchPhotos(page: 1, limit: pageSize)
            guard !Task.isCancelled else { return }
            photos = items
            nextPage = 2
            hasMore = items.count == pageSize
            state = items.isEmpty ? .empty : .loaded
        } catch {
            guard !Task.isCancelled else { return }
            state = .failed(errorMessage(for: error))
        }
    }

    private func fetchNextPage() async {
        do {
            let items = try await service.fetchPhotos(page: nextPage, limit: pageSize)
            guard !Task.isCancelled else { return }
            photos.append(contentsOf: items)
            nextPage += 1
            hasMore = items.count == pageSize
        } catch {
            // 加载更多失败时保留已有内容，下次滚动到列表底部会自动重试。
        }
    }

    private func errorMessage(for error: Error) -> String {
        (error as? LocalizedError)?.errorDescription ?? error.localizedDescription
    }
}
