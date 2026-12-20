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

    /// 当前展示的图片（已按比例筛选）。
    @Published private(set) var photos: [Photo] = []
    @Published private(set) var state: ViewState = .idle
    @Published private(set) var isRefreshing = false
    @Published private(set) var isLoadingMore = false
    /// 比例筛选：只展示横图 / 竖图 / 方图，`.all` 表示不筛选。
    @Published private(set) var orientationFilter: PhotoOrientationFilter = .all
    /// 下拉刷新失败时的提示；已有内容会保留，仅提示本次刷新未成功。
    @Published private(set) var refreshErrorMessage: String?
    /// 加载更多失败时的提示；列表保留已有内容并展示底部重试入口。
    @Published private(set) var loadMoreErrorMessage: String?

    /// 筛选后自动补齐的目标数量：尽量让首屏铺满，而不是筛出几张就停。
    private static let filteredFillTarget = 20

    private let service: any PhotoServiceProtocol
    private let pageSize: Int
    /// 已加载的全部图片；比例筛选只影响 `photos`，切回「全部」时无需重新请求。
    private var allPhotos: [Photo] = []
    private var nextPage = 1
    private var hasMore = true
    private var requestTask: Task<Void, Never>?
    /// 筛选补齐任务：重新加载或刷新时一并取消，避免旧结果混进新列表。
    private var fillTask: Task<Void, Never>?

    init(service: any PhotoServiceProtocol = AppEnvironment.makePhotoService(), pageSize: Int = 20) {
        self.service = service
        self.pageSize = pageSize
    }

    deinit {
        requestTask?.cancel()
        fillTask?.cancel()
    }

    func loadInitial() {
        guard case .idle = state else { return }
        reload()
    }

    func reload() {
        requestTask?.cancel()
        fillTask?.cancel()
        fillTask = nil
        allPhotos = []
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
        fillTask?.cancel()
        fillTask = nil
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

    /// 切换比例筛选：本地立即生效，结果不足一屏时继续翻页补齐。
    func setOrientationFilter(_ filter: PhotoOrientationFilter) {
        guard filter != orientationFilter else { return }
        orientationFilter = filter
        applyFilter()

        guard filter != .all else {
            updateState()
            return
        }

        guard photos.count < Self.filteredFillTarget, hasMore else {
            updateState()
            return
        }
        fillTask?.cancel()
        fillTask = Task { [weak self] in
            await self?.fillFilteredResults()
        }
    }

    func loadMoreIfNeeded(at index: Int) {
        guard
            hasMore,
            !isLoadingMore,
            loadMoreErrorMessage == nil,
            case .loaded = state,
            index >= photos.count - 4
        else { return }
        loadNextPage()
    }

    /// 底部重试入口：加载更多失败后由用户主动触发，避免失败后自动反复请求。
    func retryLoadMore() {
        guard hasMore, !isLoadingMore, loadMoreErrorMessage != nil, case .loaded = state else { return }
        loadMoreErrorMessage = nil
        loadNextPage()
    }

    // MARK: - Private

    private func loadNextPage() {
        isLoadingMore = true
        requestTask?.cancel()
        requestTask = Task { [weak self] in
            guard let self else { return }
            await self.fetchNextPage()
            guard !Task.isCancelled else { return }
            self.applyFilter()
            self.updateState()
            self.isLoadingMore = false
        }
    }

    /// 比例筛选时继续翻页，直到筛出足够一屏的结果或没有更多数据。
    private func fillFilteredResults() async {
        guard !isLoadingMore else { return }
        isLoadingMore = true

        if photos.isEmpty {
            state = .loading
        }

        while !Task.isCancelled, photos.count < Self.filteredFillTarget, hasMore {
            let loaded = await fetchNextPage()
            guard !Task.isCancelled else {
                isLoadingMore = false
                return
            }
            applyFilter()
            // 请求失败时停下来，把重试入口留给底部按钮。
            guard loaded else { break }
        }

        // 先收尾加载态再结算状态，否则空结果会被当成「还在加载」。
        isLoadingMore = false
        updateState()
    }

    private func fetchFirstPage() async {
        do {
            let items = try await service.fetchPhotos(page: 1, limit: pageSize)
            guard !Task.isCancelled else { return }
            allPhotos = items
            nextPage = 2
            hasMore = items.count == pageSize
            refreshErrorMessage = nil
            applyFilter()
            updateState()

            // 首屏被筛得所剩无几时继续补齐，避免用户看到空荡荡的一屏。
            if orientationFilter != .all, photos.count < Self.filteredFillTarget, hasMore {
                await fillFilteredResults()
            }
        } catch {
            guard !Task.isCancelled else { return }
            if allPhotos.isEmpty {
                state = .failed(errorMessage(for: error))
            } else {
                // 刷新失败时保留已有内容，仅提示本次刷新未成功。
                refreshErrorMessage = errorMessage(for: error)
            }
        }
    }

    /// 拉取下一页并追加到原始列表；失败时记录底部重试提示。
    @discardableResult
    private func fetchNextPage() async -> Bool {
        do {
            let items = try await service.fetchPhotos(page: nextPage, limit: pageSize)
            guard !Task.isCancelled else { return false }
            allPhotos.append(contentsOf: items)
            nextPage += 1
            hasMore = items.count == pageSize
            loadMoreErrorMessage = nil
            return true
        } catch {
            guard !Task.isCancelled else { return false }
            loadMoreErrorMessage = errorMessage(for: error)
            return false
        }
    }

    private func applyFilter() {
        photos = orientationFilter == .all
            ? allPhotos
            : allPhotos.filter { orientationFilter.matches($0) }
    }

    /// 有内容即展示列表；被筛空但还有下一页时保持加载态，彻底没有结果才算空态。
    private func updateState() {
        if !photos.isEmpty {
            state = .loaded
        } else if hasMore || isLoadingMore {
            state = .loading
        } else {
            state = .empty
        }
    }

    private func errorMessage(for error: Error) -> String {
        (error as? LocalizedError)?.errorDescription ?? error.localizedDescription
    }
}
