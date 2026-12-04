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
    /// 下拉刷新失败时的提示；已有内容会保留，仅提示本次刷新未成功。
    @Published private(set) var refreshErrorMessage: String?
    /// 加载更多失败时的提示；列表保留已有内容并展示底部重试入口。
    @Published private(set) var loadMoreErrorMessage: String?

    private let service: any PhotoServiceProtocol
    private let pageSize: Int
    private var nextPage = 1
    private var hasMore = true
    private var requestTask: Task<Void, Never>?

    init(service: any PhotoServiceProtocol = AppEnvironment.makePhotoService(), pageSize: Int = 20) {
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
        refreshErrorMessage = nil
        loadMoreErrorMessage = nil
        await fetchFirstPage()
        isRefreshing = false
    }

    func clearRefreshError() {
        refreshErrorMessage = nil
    }

    func loadMoreIfNeeded(at index: Int) {
        guard
            hasMore,
            !isLoadingMore,
            loadMoreErrorMessage == nil,
            case .loaded = state,
            index >= photos.count - 4
        else { return }
        isLoadingMore = true
        requestTask?.cancel()
        requestTask = Task { [weak self] in
            guard let self else { return }
            await self.fetchNextPage()
            self.isLoadingMore = false
        }
    }

    /// 底部重试入口：加载更多失败后由用户主动触发，避免失败后自动反复请求。
    func retryLoadMore() {
        guard hasMore, !isLoadingMore, loadMoreErrorMessage != nil, case .loaded = state else { return }
        loadMoreErrorMessage = nil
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
            refreshErrorMessage = nil
        } catch {
            guard !Task.isCancelled else { return }
            if photos.isEmpty {
                state = .failed(errorMessage(for: error))
            } else {
                // 刷新失败时保留已有内容，仅提示本次刷新未成功。
                refreshErrorMessage = errorMessage(for: error)
            }
        }
    }

    private func fetchNextPage() async {
        do {
            let items = try await service.fetchPhotos(page: nextPage, limit: pageSize)
            guard !Task.isCancelled else { return }
            photos.append(contentsOf: items)
            nextPage += 1
            hasMore = items.count == pageSize
            loadMoreErrorMessage = nil
        } catch {
            guard !Task.isCancelled else { return }
            loadMoreErrorMessage = errorMessage(for: error)
        }
    }

    private func errorMessage(for error: Error) -> String {
        (error as? LocalizedError)?.errorDescription ?? error.localizedDescription
    }
}
