import Combine
import Foundation

/// 关注作者列表的一行：名字来自关注存储，作品数与封面来自作者目录缓存。
struct FollowedAuthorRow: Equatable {
    let name: String
    let photoCount: Int
    let coverPhoto: Photo?
}

/// 关注作者页的 ViewModel：把关注列表与作者目录合并成可展示的行。
@MainActor
final class FollowedAuthorsViewModel {

    enum ViewState: Equatable {
        case idle
        case loading
        case loaded
        case empty
        case failed(String)
    }

    @Published private(set) var rows: [FollowedAuthorRow] = []
    @Published private(set) var state: ViewState = .idle

    private let store: any FollowedAuthorsStoring
    private let catalog: AuthorCatalogStore
    private var cancellables = Set<AnyCancellable>()

    /// 默认使用共享关注存储与共享作者目录，避免在非隔离上下文访问 @MainActor 属性。
    init(
        store: any FollowedAuthorsStoring = FollowedAuthorsStore.shared,
        catalog: AuthorCatalogStore? = nil
    ) {
        self.store = store
        self.catalog = catalog ?? .shared

        store.authorsPublisher
            .sink { [weak self] _ in
                guard let self, self.state != .idle, self.state != .loading else { return }
                self.refresh()
            }
            .store(in: &cancellables)
    }

    /// 进入页面时调用：有关注才需要作者目录补作品数与封面。
    func load() {
        guard !store.authors.isEmpty, catalog.state != .loaded else {
            refresh()
            return
        }

        state = .loading
        Task { [weak self] in
            guard let self else { return }
            await self.catalog.loadIfNeeded()
            self.refresh()
        }
    }

    func unfollow(_ author: String) {
        store.unfollow(author)
    }

    func photos(forAuthor name: String) -> [Photo] {
        catalog.photos(for: name)
    }

    // MARK: - Private

    private func refresh() {
        let names = store.authors

        if case let .failed(message) = catalog.state, !names.isEmpty {
            rows = []
            state = .failed(message)
            return
        }

        guard !names.isEmpty else {
            rows = []
            state = .empty
            return
        }

        let summaries = Dictionary(
            catalog.authors.map { ($0.name, $0) },
            uniquingKeysWith: { first, _ in first }
        )
        rows = names.map { name in
            FollowedAuthorRow(
                name: name,
                photoCount: summaries[name]?.photoCount ?? 0,
                coverPhoto: summaries[name]?.coverPhoto
            )
        }
        state = .loaded
    }
}
