import Foundation

/// 作者目录数据源。
///
/// Picsum 没有作者列表接口，这里按页拉取全量图片目录（每页 100 张、最多 10 页），
/// 再在本地聚合成作者概览。目录只在内存中缓存一份，作者页重复进入时直接复用。
@MainActor
final class AuthorCatalogStore {

    /// 目录加载状态。
    enum LoadState: Equatable {
        case notLoaded
        case loading
        case loaded
        case failed(String)
    }

    static let shared = AuthorCatalogStore()

    private(set) var state: LoadState = .notLoaded
    /// 按作品数降序、同数量按作者名升序聚合出的全部作者。
    private(set) var authors: [PhotoAuthorSummary] = []
    /// 作者名到其全部作品，供作者作品页展示。
    private(set) var photosByAuthor: [String: [Photo]] = [:]
    /// 目录里的全部图片，供相似图片推荐按比例与尺寸挑选。
    private(set) var allPhotos: [Photo] = []

    private let service: any PhotoServiceProtocol
    private let pageSize: Int
    private let maxPages: Int

    private var activeTask: Task<Void, Never>?
    /// 加载代次：下拉刷新后旧任务的结果会被丢弃，避免覆盖新数据。
    private var generation = 0

    init(
        service: any PhotoServiceProtocol = AppEnvironment.makePhotoService(),
        pageSize: Int = 100,
        maxPages: Int = 10
    ) {
        self.service = service
        self.pageSize = pageSize
        self.maxPages = maxPages
    }

    deinit {
        activeTask?.cancel()
    }

    /// 该作者在缓存目录中的全部作品。
    func photos(for author: String) -> [Photo] {
        photosByAuthor[author] ?? []
    }

    /// 首次加载：已加载过或已有请求在途时不再重复请求。
    func loadIfNeeded() async {
        if state == .loaded { return }

        if let activeTask {
            await activeTask.value
            return
        }

        await startLoading()
    }

    /// 下拉刷新：丢弃缓存重新拉取全量目录。
    func reload() async {
        activeTask?.cancel()
        activeTask = nil
        authors = []
        photosByAuthor = [:]
        allPhotos = []
        state = .notLoaded
        await startLoading()
    }

    // MARK: - Private

    private func startLoading() async {
        generation += 1
        let current = generation
        state = .loading

        let task = Task { [weak self] in
            guard let self else { return }
            await self.fetchCatalog(generation: current)
        }
        activeTask = task
        await task.value

        if generation == current {
            activeTask = nil
        }
    }

    /// 逐页拉取目录并聚合；任何一页失败都整体标记为失败，由界面提供重试。
    private func fetchCatalog(generation current: Int) async {
        var collected: [Photo] = []
        var page = 1
        var hasMore = true

        do {
            while hasMore && page <= maxPages && current == generation {
                let items = try await service.fetchPhotos(page: page, limit: pageSize)
                guard current == generation else { return }

                collected.append(contentsOf: items)
                // 与搜索页一致的停止条件：不满一页说明目录已经到底。
                hasMore = items.count == pageSize
                page += 1
            }
        } catch {
            guard current == generation else { return }
            state = .failed(errorMessage(for: error))
            return
        }

        guard current == generation else { return }
        apply(collected)
    }

    private func apply(_ photos: [Photo]) {
        allPhotos = photos
        let grouped = Dictionary(grouping: photos, by: \.author)
        photosByAuthor = grouped

        authors = grouped.compactMap { name, photos -> PhotoAuthorSummary? in
            guard let cover = photos.first else { return nil }
            return PhotoAuthorSummary(name: name, photoCount: photos.count, coverPhoto: cover)
        }
        .sorted { lhs, rhs in
            guard lhs.photoCount == rhs.photoCount else { return lhs.photoCount > rhs.photoCount }
            switch lhs.name.localizedCaseInsensitiveCompare(rhs.name) {
            case .orderedAscending:
                return true
            case .orderedDescending:
                return false
            case .orderedSame:
                return lhs.name < rhs.name
            }
        }

        state = .loaded
    }

    private func errorMessage(for error: Error) -> String {
        (error as? LocalizedError)?.errorDescription ?? error.localizedDescription
    }
}
