import Combine
import SnapKit
import UIKit

/// 搜索页：在 Picsum 全量图片目录中按作者名或 Picsum ID 查找。
final class PhotoSearchViewController: BaseViewController {

    private let viewModel: PhotoSearchViewModel
    private let favoritesStore: any FavoritesStoring
    private var cancellables = Set<AnyCancellable>()

    private let collectionView = UICollectionView(
        frame: .zero,
        collectionViewLayout: PhotoGridLayout.make()
    )
    private let overlayView = StateOverlayView()
    private let searchController = UISearchController(searchResultsController: nil)

    init(
        viewModel: PhotoSearchViewModel? = nil,
        favoritesStore: any FavoritesStoring = FavoritesStore.shared
    ) {
        self.viewModel = viewModel ?? PhotoSearchViewModel()
        self.favoritesStore = favoritesStore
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
        render(viewModel.state)
        viewModel.prepareCatalog()
    }

    private func setupNavigation() {
        title = "搜索"
        navigationItem.largeTitleDisplayMode = .always

        searchController.searchResultsUpdater = self
        searchController.obscuresBackgroundDuringPresentation = false
        searchController.searchBar.placeholder = "搜索作者或 Picsum ID"
        searchController.searchBar.autocapitalizationType = .none
        searchController.searchBar.autocorrectionType = .no
        searchController.searchBar.searchTextField.returnKeyType = .search

        navigationItem.searchController = searchController
        navigationItem.hidesSearchBarWhenScrolling = false
        definesPresentationContext = true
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

        view.addSubview(collectionView)
        view.addSubview(overlayView)

        collectionView.snp.makeConstraints { make in
            make.edges.equalToSuperview()
        }

        overlayView.snp.makeConstraints { make in
            make.edges.equalToSuperview()
        }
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
            overlayView.showEmpty(
                title: "搜索图片",
                message: "输入作者名字或 Picsum ID，从 Picsum 全部图片中查找",
                icon: "magnifyingglass"
            )
        case .loading:
            overlayView.showLoading()
        case .loaded:
            overlayView.hide()
        case .empty:
            overlayView.showEmpty(
                title: "没有找到相关图片",
                message: "换一个作者名字或 Picsum ID 再试试",
                icon: "magnifyingglass"
            )
        case .failed(let message):
            overlayView.showError(message: message)
        }
    }
}

extension PhotoSearchViewController: UISearchResultsUpdating {

    func updateSearchResults(for searchController: UISearchController) {
        viewModel.updateQuery(searchController.searchBar.text ?? "")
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
        let photo = viewModel.results[indexPath.item]
        navigationController?.pushViewController(
            PhotoDetailViewController(photo: photo, favoritesStore: favoritesStore),
            animated: true
        )
    }
}
