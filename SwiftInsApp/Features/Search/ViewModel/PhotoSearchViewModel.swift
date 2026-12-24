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
    /// 比例筛选：在关键词过滤之后再按宽高比收窄结果。
    @Published private(set) var orientationFilter: PhotoOrientationFilter = .all
    /// 结果排序方式。
    @Published private(set) var sortOption: PhotoSortOption = .relevance
    /// 目录聚合出的热门作者，按作品数排序，供搜索页空闲态展示。
    @Published private(set) var authors: [PhotoAuthorSummary] = []
    /// 与当前关键词匹配的作者，供结果页顶部的快捷入口展示。
    @Published private(set) var suggestedAuthors: [PhotoAuthorSummary] = []

    private let maxDisplayedAuthors = 12
    private let maxSuggestedAuthors = 6

    private let service: any PhotoServiceProtocol
    private let catalogPageSize: Int
    private let debounceMilliseconds: Int

    private var catalog: [Photo] = []
    /// 目录聚合出的全部作者，供「匹配作者」快捷入口使用。
    private var allAuthors: [PhotoAuthorSummary] = []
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
        // 匹配作者不依赖搜索防抖，输入变化后立即刷新顶部快捷入口。
        updateSuggestedAuthors()

        guard !query.isEmpty else {
            // 关键词清空后若还开着比例筛选，继续展示「只看某一比例」的目录结果。
            applyFilter()
            return
        }

        searchTask = Task { [weak self] in
            guard let self else { return }
            try? await Task.sleep(nanoseconds: UInt64(max(self.debounceMilliseconds, 0)) * 1_000_000)
            guard !Task.isCancelled else { return }
            self.performSearch()
        }
    }

    func setOrientationFilter(_ filter: PhotoOrientationFilter) {
        guard filter != orientationFilter else { return }
        orientationFilter = filter

        if filter != .all, hasMoreCatalog {
            // 直接筛选目录时目录可能还没索引完，先启动加载，逐页刷新结果。
            loadCatalogIfNeeded()
        } else {
            applyFilter()
        }
    }

    func setSortOption(_ option: PhotoSortOption) {
        guard option != sortOption else { return }
        sortOption = option
        applyFilter()
    }

    func retry() {
        guard hasActiveFilter else { return }
        if hasMoreCatalog {
            loadCatalogIfNeeded()
        } else {
            applyFilter()
        }
    }

    // MARK: - Private

    /// 关键词或比例筛选任一生效时才算「正在筛选」，否则停留在待搜索态。
    private var hasActiveFilter: Bool {
        !query.isEmpty || orientationFilter != .all
    }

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
                // 索引失败但用户还没开始筛选时保持待搜索状态，避免进入页面就弹错误。
                if self.hasActiveFilter, self.results.isEmpty {
                    self.state = .failed(self.errorMessage(for: error))
                }
                return
            }
        }

        applyFilter()
    }

    private func applyFilter() {
        // 关键词与比例都没设置时保持待搜索态，展示最近搜索与热门作者。
        guard hasActiveFilter else {
            results = []
            state = .idle
            return
        }

        let matched = catalog
            .filter { query.isEmpty || $0.matches(keyword: query) }
            .filter { orientationFilter.matches($0) }
        results = sortOption.sort(matched)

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
        allAuthors = summaries
        authors = Array(summaries.prefix(maxDisplayedAuthors))
        updateSuggestedAuthors()
    }

    /// 根据当前关键词刷新「匹配作者」，目录继续加载时也会同步更新。
    private func updateSuggestedAuthors() {
        suggestedAuthors = PhotoAuthorSuggestions.matching(
            keyword: query,
            authors: allAuthors,
            limit: maxSuggestedAuthors
        )
    }
}

extension Photo {

    /// 作者名不区分大小写包含匹配；Picsum ID 精确匹配，避免「1」命中所有以 1 开头的 ID。
    func matches(keyword: String) -> Bool {
        author.localizedCaseInsensitiveContains(keyword) || id == keyword
    }

    /// 长边，用于按尺寸排序。
    var longestSide: Int { max(width, height) }
}

/// 比例筛选：按图片宽高比收窄搜索结果。
enum PhotoOrientationFilter: CaseIterable {
    case all
    case landscape
    case portrait
    case square

    var titleKey: String {
        switch self {
        case .all:
            return "search.filter.all"
        case .landscape:
            return "search.filter.landscape"
        case .portrait:
            return "search.filter.portrait"
        case .square:
            return "search.filter.square"
        }
    }

    /// 横向 width > height，纵向 width < height；
    /// 方形允许 5% 误差，容忍 Picsum 里接近正方形的图片。
    func matches(_ photo: Photo) -> Bool {
        switch self {
        case .all:
            return true
        case .landscape:
            return photo.width > photo.height
        case .portrait:
            return photo.width < photo.height
        case .square:
            let tolerance = Double(photo.longestSide) * 0.05
            return Double(abs(photo.width - photo.height)) <= tolerance
        }
    }
}

/// 结果排序方式：默认保持目录顺序，其余按作者、长边或编号重排。
enum PhotoSortOption: CaseIterable {
    case relevance
    case author
    case longestDesc
    case longestAsc
    case id

    var titleKey: String {
        switch self {
        case .relevance:
            return "search.sort.relevance"
        case .author:
            return "search.sort.author"
        case .longestDesc:
            return "search.sort.longestDesc"
        case .longestAsc:
            return "search.sort.longestAsc"
        case .id:
            return "search.sort.id"
        }
    }

    func sort(_ photos: [Photo]) -> [Photo] {
        switch self {
        case .relevance:
            return photos
        case .author:
            return photos.sorted { lhs, rhs in
                switch lhs.author.localizedCaseInsensitiveCompare(rhs.author) {
                case .orderedAscending:
                    return true
                case .orderedDescending:
                    return false
                case .orderedSame:
                    // 同一作者内按编号升序，保证顺序稳定。
                    return Self.isOrderedBefore(lhs, rhs)
                }
            }
        case .longestDesc:
            return photos.sorted { lhs, rhs in
                lhs.longestSide == rhs.longestSide
                    ? Self.isOrderedBefore(lhs, rhs)
                    : lhs.longestSide > rhs.longestSide
            }
        case .longestAsc:
            return photos.sorted { lhs, rhs in
                lhs.longestSide == rhs.longestSide
                    ? Self.isOrderedBefore(lhs, rhs)
                    : lhs.longestSide < rhs.longestSide
            }
        case .id:
            return photos.sorted { Self.isOrderedBefore($0, $1) }
        }
    }

    /// Picsum ID 是数字字符串，按数值升序；无法解析时退化为字符串比较。
    private static func isOrderedBefore(_ lhs: Photo, _ rhs: Photo) -> Bool {
        if let left = Int(lhs.id), let right = Int(rhs.id) {
            return left < right
        }
        return lhs.id < rhs.id
    }
}
