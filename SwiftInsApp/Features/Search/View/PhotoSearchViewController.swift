import Combine
import SnapKit
import UIKit

/// 搜索页：在 Picsum 全量图片目录中按作者名或 Picsum ID 查找。
final class PhotoSearchViewController: BaseViewController {

    private let viewModel: PhotoSearchViewModel
    private let favoritesStore: any FavoritesStoring
    private let collectionsStore: any CollectionsStoring
    private let exportService: any PhotoExporting
    private let historyStore: any SearchHistoryStoring
    private let initialQuery: String?
    private var cancellables = Set<AnyCancellable>()
    private let toast = FeedbackToast()
    private lazy var gridExporter = PhotoGridExporter(
        controller: self,
        service: exportService,
        toast: toast
    )

    private let collectionView = UICollectionView(
        frame: .zero,
        collectionViewLayout: PhotoGridLayout.make()
    )
    private let overlayView = StateOverlayView()
    private let historyView = SearchHistoryView()
    private let authorCarouselView = AuthorCarouselView()
    private let idleStack = UIStackView()
    private let searchController = UISearchController(searchResultsController: nil)
    private lazy var densityMenu = GridDensityMenuController { [weak self] density in
        self?.applyGridDensity(density)
    }

    init(
        viewModel: PhotoSearchViewModel? = nil,
        favoritesStore: any FavoritesStoring = FavoritesStore.shared,
        collectionsStore: any CollectionsStoring = CollectionsStore.shared,
        exportService: any PhotoExporting = PhotoExportService(),
        historyStore: any SearchHistoryStoring = SearchHistoryStore.shared,
        initialQuery: String? = nil
    ) {
        self.viewModel = viewModel ?? PhotoSearchViewModel()
        self.favoritesStore = favoritesStore
        self.collectionsStore = collectionsStore
        self.exportService = exportService
        self.historyStore = historyStore
        self.initialQuery = initialQuery
        super.init(nibName: nil, bundle: nil)
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        setupNavigation()
        setupViews()
        bindViewModel()
        bindFavorites()
        bindHistory()
        render(viewModel.state)
        viewModel.prepareCatalog()
        applyInitialQueryIfNeeded()
    }

    private func setupNavigation() {
        title = initialQuery ?? localized("tab.search")
        navigationItem.largeTitleDisplayMode = .always

        searchController.searchResultsUpdater = self
        searchController.searchBar.delegate = self
        searchController.obscuresBackgroundDuringPresentation = false
        searchController.searchBar.placeholder = localized("search.placeholder")
        searchController.searchBar.autocapitalizationType = .none
        searchController.searchBar.autocorrectionType = .no
        searchController.searchBar.searchTextField.returnKeyType = .search

        navigationItem.searchController = searchController
        navigationItem.hidesSearchBarWhenScrolling = false
        navigationItem.rightBarButtonItem = densityMenu.item
        definesPresentationContext = true
    }

    private func applyGridDensity(_ density: PhotoGridDensity) {
        collectionView.setCollectionViewLayout(
            PhotoGridLayout.make(columns: density.columns),
            animated: false
        )
    }

    private func applyInitialQueryIfNeeded() {
        guard let initialQuery, !initialQuery.isEmpty else { return }
        searchController.searchBar.text = initialQuery
        viewModel.updateQuery(initialQuery)
    }

    private func setupViews() {
        collectionView.backgroundColor = .clear
        collectionView.alwaysBounceVertical = true
        collectionView.keyboardDismissMode = .onDrag
        collectionView.dataSource = self
        collectionView.delegate = self
        collectionView.register(PhotoCell.self, forCellWithReuseIdentifier: PhotoCell.reuseIdentifier)

        overlayView.onRetry = { [weak self] in
            self?.viewModel.retry()
        }

        historyView.onSelect = { [weak self] keyword in
            self?.applyHistoryKeyword(keyword)
        }

        historyView.onDelete = { [weak self] keyword in
            self?.historyStore.remove(keyword)
        }

        historyView.onClear = { [weak self] in
            self?.historyStore.clear()
        }

        authorCarouselView.onSelect = { [weak self] summary in
            self?.openAuthorPhotos(summary)
        }

        idleStack.axis = .vertical
        idleStack.spacing = 20
        idleStack.addArrangedSubview(historyView)
        idleStack.addArrangedSubview(authorCarouselView)

        view.addSubview(collectionView)
        view.addSubview(overlayView)
        view.addSubview(idleStack)

        collectionView.snp.makeConstraints { make in
            make.edges.equalToSuperview()
        }

        overlayView.snp.makeConstraints { make in
            make.edges.equalToSuperview()
        }

        idleStack.snp.makeConstraints { make in
            make.top.equalTo(view.safeAreaLayoutGuide).offset(8)
            make.leading.trailing.equalToSuperview()
        }
    }

    private func openAuthorPhotos(_ summary: PhotoAuthorSummary) {
        let photos = viewModel.photos(forAuthor: summary.name)
        navigationController?.pushViewController(
            AuthorPhotosViewController(
                author: summary.name,
                photos: photos,
                favoritesStore: favoritesStore
            ),
            animated: true
        )
    }

    private func applyHistoryKeyword(_ keyword: String) {
        searchController.searchBar.text = keyword
        historyStore.record(keyword)
        viewModel.updateQuery(keyword)
        searchController.searchBar.resignFirstResponder()
    }

    private func bindViewModel() {
        viewModel.$results
            .receive(on: RunLoop.main)
            .sink { [weak self] _ in
                self?.collectionView.reloadData()
            }
            .store(in: &cancellables)

        viewModel.$state
            .receive(on: RunLoop.main)
            .sink { [weak self] state in
                self?.render(state)
            }
            .store(in: &cancellables)

        viewModel.$authors
            .receive(on: RunLoop.main)
            .sink { [weak self] authors in
                guard let self else { return }
                self.authorCarouselView.update(authors: authors)
                self.render(self.viewModel.state)
            }
            .store(in: &cancellables)
    }

    private func bindFavorites() {
        favoritesStore.favoritesPublisher
            .receive(on: RunLoop.main)
            .sink { [weak self] _ in
                self?.refreshVisibleFavoriteStates()
            }
            .store(in: &cancellables)
    }

    private func bindHistory() {
        historyStore.historyPublisher
            .receive(on: RunLoop.main)
            .sink { [weak self] history in
                guard let self else { return }
                self.historyView.update(history: history)
                if self.viewModel.state == .idle {
                    self.render(.idle)
                }
            }
            .store(in: &cancellables)
    }

    private func refreshVisibleFavoriteStates() {
        for indexPath in collectionView.indexPathsForVisibleItems {
            guard
                indexPath.item < viewModel.results.count,
                let cell = collectionView.cellForItem(at: indexPath) as? PhotoCell
            else { continue }
            cell.applyFavoriteState(favoritesStore.isFavorite(viewModel.results[indexPath.item].id))
        }
    }

    private func render(_ state: PhotoSearchViewModel.ViewState) {
        switch state {
        case .idle:
            let hasHistory = !historyStore.history.isEmpty
            historyView.update(history: historyStore.history)
            authorCarouselView.update(authors: viewModel.authors)
            let hasSuggestion = hasHistory || !viewModel.authors.isEmpty
            idleStack.isHidden = !hasSuggestion

            if hasSuggestion {
                overlayView.hide()
            } else {
                overlayView.showEmpty(
                    title: localized("search.idle.title"),
                    message: localized("search.idle.message"),
                    icon: "magnifyingglass"
                )
            }
        case .loading:
            idleStack.isHidden = true
            overlayView.showLoading()
        case .loaded:
            idleStack.isHidden = true
            overlayView.hide()
        case .empty:
            idleStack.isHidden = true
            overlayView.showEmpty(
                title: localized("search.empty.title"),
                message: localized("search.empty.message"),
                icon: "magnifyingglass"
            )
        case .failed(let message):
            idleStack.isHidden = true
            overlayView.showError(message: message)
        }
    }
}

extension PhotoSearchViewController: UISearchResultsUpdating {

    func updateSearchResults(for searchController: UISearchController) {
        viewModel.updateQuery(searchController.searchBar.text ?? "")
    }
}

extension PhotoSearchViewController: UISearchBarDelegate {

    func searchBarSearchButtonClicked(_ searchBar: UISearchBar) {
        let keyword = (searchBar.text ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        guard !keyword.isEmpty else { return }
        historyStore.record(keyword)
        viewModel.updateQuery(keyword)
        searchBar.resignFirstResponder()
    }
}

extension PhotoSearchViewController: UICollectionViewDataSource {

    func collectionView(_ collectionView: UICollectionView, numberOfItemsInSection section: Int) -> Int {
        viewModel.results.count
    }

    func collectionView(
        _ collectionView: UICollectionView,
        cellForItemAt indexPath: IndexPath
    ) -> UICollectionViewCell {
        guard let cell = collectionView.dequeueReusableCell(
            withReuseIdentifier: PhotoCell.reuseIdentifier,
            for: indexPath
        ) as? PhotoCell else {
            return UICollectionViewCell()
        }

        let photo = viewModel.results[indexPath.item]
        cell.configure(with: photo, isFavorite: favoritesStore.isFavorite(photo.id))
        cell.onFavoriteTapped = { [weak self] tapped in
            UIImpactFeedbackGenerator(style: .light).impactOccurred()
            self?.favoritesStore.toggle(tapped)
        }
        return cell
    }
}

extension PhotoSearchViewController: UICollectionViewDelegate {

    func collectionView(_ collectionView: UICollectionView, didSelectItemAt indexPath: IndexPath) {
        collectionView.deselectItem(at: indexPath, animated: true)
        historyStore.record(searchController.searchBar.text ?? "")
        let photo = viewModel.results[indexPath.item]
        navigationController?.pushViewController(
            PhotoDetailViewController(
                photo: photo,
                favoritesStore: favoritesStore,
                collectionsStore: collectionsStore,
                contextPhotos: viewModel.results
            ),
            animated: true
        )
    }

    /// 长按搜索结果快捷操作：收藏 / 取消收藏，或直接加入收藏夹。
    func collectionView(
        _ collectionView: UICollectionView,
        contextMenuConfigurationForItemAt indexPath: IndexPath,
        point: CGPoint
    ) -> UIContextMenuConfiguration? {
        guard viewModel.results.indices.contains(indexPath.item) else { return nil }
        let photo = viewModel.results[indexPath.item]

        return UIContextMenuConfiguration(identifier: nil, previewProvider: nil) { [weak self] _ in
            guard let self else { return nil }

            let isFavorite = self.favoritesStore.isFavorite(photo.id)
            let favorite = UIAction(
                title: localized(isFavorite ? "common.unfavorite" : "common.favorite"),
                image: UIImage(systemName: isFavorite ? "heart.slash" : "heart")
            ) { _ in
                UIImpactFeedbackGenerator(style: .light).impactOccurred()
                self.favoritesStore.toggle(photo)
            }

            let addToCollection = UIAction(
                title: localized("collections.addPhoto"),
                image: UIImage(systemName: "folder.badge.plus")
            ) { _ in
                CollectionPicker.present(
                    from: self,
                    photo: photo,
                    store: self.collectionsStore
                ) { collection in
                    self.toast.show(
                        localized("collections.added", collection.name),
                        in: self.view
                    )
                }
            }

            let save = UIAction(
                title: localized("detail.save"),
                image: UIImage(systemName: "square.and.arrow.down")
            ) { _ in
                self.gridExporter.save(photo)
            }

            let share = UIAction(
                title: localized("common.share"),
                image: UIImage(systemName: "square.and.arrow.up")
            ) { _ in
                self.gridExporter.share(photo)
            }

            let copyLink = UIAction(
                title: localized("detail.copyLink"),
                image: UIImage(systemName: "link")
            ) { _ in
                self.gridExporter.copyLink(photo)
            }

            return UIMenu(children: [favorite, addToCollection, save, share, copyLink])
        }
    }
}
