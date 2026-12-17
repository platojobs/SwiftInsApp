import Combine
import Foundation

/// 作者目录页的 ViewModel。
///
/// 数据来自 `AuthorCatalogStore` 的内存缓存，这里只负责加载编排、关键词过滤与状态切换。
@MainActor
final class AuthorsViewModel {

    enum ViewState: Equatable {
        case idle
        case loading
        case loaded
        case empty
        case failed(String)
    }

    /// 当前关键词过滤后的作者，供列表展示。
    @Published private(set) var authors: [PhotoAuthorSummary] = []
    @Published private(set) var state: ViewState = .idle
    @Published private(set) var keyword = ""

    private let store: AuthorCatalogStore

    /// 默认使用共享目录缓存；默认参数放在 init 内取值，避免在非隔离上下文访问 @MainActor 属性。
    init(store: AuthorCatalogStore? = nil) {
        self.store = store ?? .shared
    }

    /// 进入页面时调用；目录已加载过则直接展示缓存，不重复请求。
    func load() {
        guard store.state != .loaded else {
            applyFilter()
            return
        }

        Task { [weak self] in
            await self?.performLoad(force: false)
        }
    }

    /// 下拉刷新：重新拉取全量目录。
    func reload() {
        Task { [weak self] in
            await self?.performLoad(force: true)
        }
    }

    /// 加载失败后的重试。
    func retry() {
        reload()
    }

    func updateKeyword(_ text: String) {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard trimmed != keyword else { return }
        keyword = trimmed
        // 目录已在内存里，直接本地过滤，无需节流。
        applyFilter()
    }

    /// 该作者在目录缓存中的全部作品，供作者作品页使用。
    func photos(forAuthor name: String) -> [Photo] {
        store.photos(for: name)
    }

    // MARK: - Private

    private func performLoad(force: Bool) async {
        if !force, store.state == .loaded {
            applyFilter()
            return
        }

        state = .loading
        if force {
            await store.reload()
        } else {
            await store.loadIfNeeded()
        }
        applyFilter()
    }

    private func applyFilter() {
        if case .failed(let message) = store.state {
            authors = []
            state = .failed(message)
            return
        }

        let all = store.authors
        guard !all.isEmpty else {
            authors = []
            // 目录还没拉完时保持加载态，拉完仍为空才是真的没有作者。
            state = store.state == .loading ? .loading : .empty
            return
        }

        let filtered = keyword.isEmpty
            ? all
            : all.filter { $0.name.localizedCaseInsensitiveContains(keyword) }
        authors = filtered
        state = filtered.isEmpty ? .empty : .loaded
    }
}
