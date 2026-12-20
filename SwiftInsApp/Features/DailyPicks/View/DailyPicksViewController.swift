import Combine
import SnapKit
import UIKit

/// 今日精选：展示当天推荐的一批图片，支持换一批与点开详情。
final class DailyPicksViewController: BaseViewController {

    private let viewModel: DailyPicksViewModel
    private let favoritesStore: any FavoritesStoring
    private let collectionsStore: any CollectionsStoring
    private var cancellables = Set<AnyCancellable>()

    private let dateLabel = UILabel()
    private let collectionView = UICollectionView(
        frame: .zero,
        collectionViewLayout: PhotoGridLayout.make()
    )
    private let overlayView = StateOverlayView()

    private lazy var shuffleButton = UIBarButtonItem(
        title: localized("dailyPicks.shuffle"),
        style: .plain,
        target: self,
        action: #selector(handleShuffle)
    )
    private lazy var closeButton = UIBarButtonItem(
        title: localized("common.close"),
        style: .plain,
        target: self,
        action: #selector(handleClose)
    )

    init(
        viewModel: DailyPicksViewModel? = nil,
        favoritesStore: any FavoritesStoring = FavoritesStore.shared,
        collectionsStore: any CollectionsStoring = CollectionsStore.shared
    ) {
        self.viewModel = viewModel ?? DailyPicksViewModel()
        self.favoritesStore = favoritesStore
        self.collectionsStore = collectionsStore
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
        viewModel.load()
    }

    private func setupNavigation() {
        title = localized("dailyPicks.title")
        shuffleButton.accessibilityIdentifier = "dailyPicks.shuffle"
        shuffleButton.accessibilityLabel = localized("dailyPicks.shuffle")
        closeButton.accessibilityIdentifier = "dailyPicks.close"
        navigationItem.rightBarButtonItem = shuffleButton
        navigationItem.leftBarButtonItem = closeButton
    }

    private func setupViews() {
        dateLabel.text = localized("dailyPicks.subtitle", viewModel.dateText)
        dateLabel.font = .appFont(
            size: 15,
            weight: .medium,
            textStyle: .subheadline,
            maximumPointSize: 22
        )
        dateLabel.adjustsFontForContentSizeCategory = true
        dateLabel.textColor = AppTheme.secondaryText
        dateLabel.numberOfLines = 0
        dateLabel.accessibilityIdentifier = "dailyPicks.date"

        collectionView.backgroundColor = .clear
        collectionView.alwaysBounceVertical = true
        collectionView.dataSource = self
        collectionView.delegate = self
        collectionView.accessibilityIdentifier = "dailyPicks.grid"
        collectionView.register(PhotoCell.self, forCellWithReuseIdentifier: PhotoCell.reuseIdentifier)

        overlayView.onRetry = { [weak self] in
            self?.viewModel.retry()
        }

        view.addSubview(dateLabel)
        view.addSubview(collectionView)
        view.addSubview(overlayView)

        dateLabel.snp.makeConstraints { make in
            make.top.equalTo(view.safeAreaLayoutGuide).offset(12)
            make.leading.trailing.equalToSuperview().inset(AppTheme.Metrics.screenPadding)
        }

        collectionView.snp.makeConstraints { make in
            make.top.equalTo(dateLabel.snp.bottom).offset(8)
            make.leading.trailing.bottom.equalToSuperview()
        }

        overlayView.snp.makeConstraints { make in
            make.edges.equalTo(collectionView)
        }
    }

    private func bindViewModel() {
        viewModel.$photos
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
                indexPath.item < viewModel.photos.count,
                let cell = collectionView.cellForItem(at: indexPath) as? PhotoCell
            else { continue }
            cell.applyFavoriteState(favoritesStore.isFavorite(viewModel.photos[indexPath.item].id))
        }
    }

    private func render(_ state: DailyPicksViewModel.ViewState) {
        switch state {
        case .idle, .loading:
            overlayView.showLoading()

        case .loaded:
            overlayView.hide()

        case .empty:
            overlayView.showEmpty(
                title: localized("dailyPicks.empty.title"),
                message: localized("dailyPicks.empty.message"),
                icon: "sparkles",
                actionTitle: localized("dailyPicks.shuffle"),
                onAction: { [weak self] in
                    self?.viewModel.shuffle()
                }
            )

        case .failed(let message):
            overlayView.showError(message: message)
        }
    }

    @objc private func handleShuffle() {
        viewModel.shuffle()
    }

    @objc private func handleClose() {
        dismiss(animated: true)
    }

    private func toggleFavorite(_ photo: Photo) {
        UIImpactFeedbackGenerator(style: .light).impactOccurred()
        favoritesStore.toggle(photo)
    }
}

extension DailyPicksViewController: UICollectionViewDataSource {

    func collectionView(_ collectionView: UICollectionView, numberOfItemsInSection section: Int) -> Int {
        viewModel.photos.count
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
        let photo = viewModel.photos[indexPath.item]
        cell.configure(with: photo, isFavorite: favoritesStore.isFavorite(photo.id))
        cell.onFavoriteTapped = { [weak self] photo in
            self?.toggleFavorite(photo)
        }
        return cell
    }
}

extension DailyPicksViewController: UICollectionViewDelegate {

    func collectionView(_ collectionView: UICollectionView, didSelectItemAt indexPath: IndexPath) {
        collectionView.deselectItem(at: indexPath, animated: true)
        guard viewModel.photos.indices.contains(indexPath.item) else { return }
        navigationController?.pushViewController(
            PhotoDetailViewController(
                photo: viewModel.photos[indexPath.item],
                favoritesStore: favoritesStore,
                collectionsStore: collectionsStore,
                contextPhotos: viewModel.photos
            ),
            animated: true
        )
    }
}
