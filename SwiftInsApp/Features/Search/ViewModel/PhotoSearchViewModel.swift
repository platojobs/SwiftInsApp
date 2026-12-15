import Combine
import Foundation

/// 搜索页的 ViewModel。
///
/// Picsum 没有提供搜索接口，这里先按页拉取全量图片目录（约 1000 张、10 次请求），
/// 再在本地按作者名或 Picsum ID 过滤。目录只在内存中缓存一份，搜索页首次出现时开始索引。
@MainActor
final class PhotoSearchViewModel {

    enum ViewState: Equatable {
        case idle
        case loading
        case loaded
        case empty
        case failed(String)
    }

    @Published private(set) var results: [Photo] = []
    @Published private(set) var state: ViewState = .idle
    @Published private(set) var isIndexing = false
    /// 目录聚合出的热门作者，按作品数排序，供搜索页空闲态展示。
    @Published private(set) var authors: [PhotoAuthorSummary] = []

    private let maxDisplayedAuthors = 12

    private let service: any PhotoServiceProtocol
    private let catalogPageSize: Int
    private let debounceMilliseconds: Int

    private var catalog: [Photo] = []
    private var nextCatalogPage = 1
    private var hasMoreCatalog = true
    private var catalogTask: Task<Void, Never>?
    private var searchTask: Task<Void, Never>?
    private var query = ""

    init(
        service: any PhotoServiceProtocol = AppEnvironment.makePhotoService(),
        catalogPageSize: Int = 100,
        debounceMilliseconds: Int = 250
    ) {
        self.service = service
        self.catalogPageSize = catalogPageSize
        self.debounceMilliseconds = debounceMilliseconds
    }

    deinit {
        catalogTask?.cancel()
        searchTask?.cancel()
    }

    /// 进入搜索页时调用，提前建立索引，让输入关键字后更快出结果。
    func prepareCatalog() {
        guard !isIndexing, hasMoreCatalog else { return }
        loadCatalogIfNeeded()
    }

    func updateQuery(_ text: String) {
        query = text.trimmingCharacters(in: .whitespacesAndNewlines)
        searchTask?.cancel()

        guard !query.isEmpty else {
            results = []
            state = .idle
            return
        }

        searchTask = Task { [weak self] in
            guard let self else { return }
            try? await Task.sleep(nanoseconds: UInt64(max(self.debounceMilliseconds, 0)) * 1_000_000)
            guard !Task.isCancelled else { return }
            self.performSearch()
        }
    }

    func retry() {
        guard !query.isEmpty else { return }
        if hasMoreCatalog {
            loadCatalogIfNeeded()
        } else {
            applyFilter()
        }
    }

    // MARK: - Private

    private func performSearch() {
        if hasMoreCatalog {
            loadCatalogIfNeeded()
        } else {
            applyFilter()
        }
    }

    private func loadCatalogIfNeeded() {
        guard catalogTask == nil, hasMoreCatalog else {
            applyFilter()
            return
        }

        catalogTask = Task { [weak self] in
            guard let self else { return }
            await self.loadCatalog()
            self.catalogTask = nil
        }
    }

    private func loadCatalog() async {
        isIndexing = true
        defer { isIndexing = false }

        while hasMoreCatalog && !Task.isCancelled {
            do {
                let items = try await service.fetchPhotos(
                    page: nextCatalogPage,
                    limit: catalogPageSize
                )
                guard !Task.isCancelled else { return }

                catalog.append(contentsOf: items)
                nextCatalogPage += 1
                hasMoreCatalog = items.count == catalogPageSize
                updateAuthors()
                applyFilter()
            } catch {
                guard !Task.isCancelled else { return }
                // 索引失败但用户还没输入关键字时保持待搜索状态，避免进入页面就弹错误。
                if !query.isEmpty, results.isEmpty {
                    state = .failed(errorMessage(for: error))
                }
                return
            }
        }

        applyFilter()
    }

    private func applyFilter() {
        guard !query.isEmpty else {
            results = []
            state = .idle
            return
        }

        let matched = catalog.filter { $0.matches(keyword: query) }
        results = matched

        if !matched.isEmpty {
            state = .loaded
        } else if hasMoreCatalog || isIndexing {
            state = .loading
        } else {
            state = .empty
        }
    }

    private func errorMessage(for error: Error) -> String {
        (error as? LocalizedError)?.errorDescription ?? error.localizedDescription
    }

    /// 该作者在目录中的全部作品，供作者作品页使用。
    func photos(forAuthor name: String) -> [Photo] {
        catalog.filter { $0.author == name }
    }

    private func updateAuthors() {
        let grouped = Dictionary(grouping: catalog, by: \.author)
        let summaries = grouped.compactMap { name, photos -> PhotoAuthorSummary? in
            guard let cover = photos.first else { return nil }
            return PhotoAuthorSummary(name: name, photoCount: photos.count, coverPhoto: cover)
        }
        .sorted { lhs, rhs in
            lhs.photoCount == rhs.photoCount ? lhs.name < rhs.name : lhs.photoCount > rhs.photoCount
        }
        authors = Array(summaries.prefix(maxDisplayedAuthors))
    }
}

extension Photo {

    /// 作者名不区分大小写包含匹配；Picsum ID 精确匹配，避免「1」命中所有以 1 开头的 ID。
    func matches(keyword: String) -> Bool {
        author.localizedCaseInsensitiveContains(keyword) || id == keyword
    }
}
