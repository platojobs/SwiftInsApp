import Combine
import SnapKit
import UIKit

/// 搜索页：在 Picsum 全量图片目录中按作者名或 Picsum ID 查找。
final class PhotoSearchViewController: BaseViewController {

    private let viewModel: PhotoSearchViewModel
    private let favoritesStore: any FavoritesStoring
    private let historyStore: any SearchHistoryStoring
    private let initialQuery: String?
    private var cancellables = Set<AnyCancellable>()

    private let collectionView = UICollectionView(
        frame: .zero,
        collectionViewLayout: PhotoGridLayout.make()
    )
    private let overlayView = StateOverlayView()
    private let historyView = SearchHistoryView()
    private let searchController = UISearchController(searchResultsController: nil)

    init(
        viewModel: PhotoSearchViewModel? = nil,
        favoritesStore: any FavoritesStoring = FavoritesStore.shared,
        historyStore: any SearchHistoryStoring = SearchHistoryStore.shared,
        initialQuery: String? = nil
    ) {
        self.viewModel = viewModel ?? PhotoSearchViewModel()
        self.favoritesStore = favoritesStore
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
        definesPresentationContext = true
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

        historyView.onClear = { [weak self] in
            self?.historyStore.clear()
        }

        view.addSubview(collectionView)
        view.addSubview(overlayView)
        view.addSubview(historyView)

        collectionView.snp.makeConstraints { make in
            make.edges.equalToSuperview()
        }

        overlayView.snp.makeConstraints { make in
            make.edges.equalToSuperview()
        }

        historyView.snp.makeConstraints { make in
            make.top.equalTo(view.safeAreaLayoutGuide).offset(8)
            make.leading.trailing.equalToSuperview()
        }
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
            if historyStore.history.isEmpty {
                historyView.isHidden = true
                overlayView.showEmpty(
                    title: localized("search.idle.title"),
                    message: localized("search.idle.message"),
                    icon: "magnifyingglass"
                )
            } else {
                overlayView.hide()
                historyView.update(history: historyStore.history)
            }
        case .loading:
            historyView.isHidden = true
            overlayView.showLoading()
        case .loaded:
            historyView.isHidden = true
            overlayView.hide()
        case .empty:
            historyView.isHidden = true
            overlayView.showEmpty(
                title: localized("search.empty.title"),
                message: localized("search.empty.message"),
                icon: "magnifyingglass"
            )
        case .failed(let message):
            historyView.isHidden = true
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
                contextPhotos: viewModel.results
            ),
            animated: true
        )
    }
}
