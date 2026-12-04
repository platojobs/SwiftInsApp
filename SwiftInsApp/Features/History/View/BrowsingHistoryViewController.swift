import Combine
import SnapKit
import UIKit

/// 浏览历史页：按最近查看顺序展示图片，支持下钻详情、移除单条与清空全部。
final class BrowsingHistoryViewController: BaseViewController {

    private let store: any BrowsingHistoryStoring
    private let favoritesStore: any FavoritesStoring
    private var cancellables = Set<AnyCancellable>()
    private var photos: [Photo] = []

    private let collectionView = UICollectionView(
        frame: .zero,
        collectionViewLayout: PhotoGridLayout.make()
    )
    private let overlayView = StateOverlayView()

    private lazy var clearButton = UIBarButtonItem(
        title: localized("history.clear"),
        style: .plain,
        target: self,
        action: #selector(confirmClear)
    )

    init(
        store: any BrowsingHistoryStoring = BrowsingHistoryStore.shared,
        favoritesStore: any FavoritesStoring = FavoritesStore.shared
    ) {
        self.store = store
        self.favoritesStore = favoritesStore
        super.init(nibName: nil, bundle: nil)
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        title = localized("tab.history")
        navigationItem.largeTitleDisplayMode = .always
        setupViews()
        bindStore()
        bindFavorites()
        render(store.photos)
    }

    private func setupViews() {
        clearButton.accessibilityIdentifier = "clearHistory"

        collectionView.backgroundColor = .clear
        collectionView.alwaysBounceVertical = true
        collectionView.dataSource = self
        collectionView.delegate = self
        collectionView.register(PhotoCell.self, forCellWithReuseIdentifier: PhotoCell.reuseIdentifier)

        view.addSubview(collectionView)
        view.addSubview(overlayView)

        collectionView.snp.makeConstraints { make in
            make.edges.equalToSuperview()
        }

        overlayView.snp.makeConstraints { make in
            make.edges.equalToSuperview()
        }
    }

    private func bindStore() {
        store.photosPublisher
            .receive(on: RunLoop.main)
            .sink { [weak self] photos in
                self?.render(photos)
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
                indexPath.item < photos.count,
                let cell = collectionView.cellForItem(at: indexPath) as? PhotoCell
            else { continue }
            cell.applyFavoriteState(favoritesStore.isFavorite(photos[indexPath.item].id))
        }
    }

    private func render(_ photos: [Photo]) {
        self.photos = photos
        collectionView.reloadData()
        navigationItem.rightBarButtonItem = photos.isEmpty ? nil : clearButton

        if photos.isEmpty {
            overlayView.showEmpty(
                title: localized("history.empty.title"),
                message: localized("history.empty.message"),
                icon: "clock.arrow.circlepath"
            )
        } else {
            overlayView.hide()
        }
    }

    @objc private func confirmClear() {
        guard !photos.isEmpty else { return }
        let alert = UIAlertController(
            title: localized("history.clear.confirmTitle"),
            message: localized("history.clear.confirmMessage"),
            preferredStyle: .alert
        )
        alert.addAction(UIAlertAction(title: localized("common.cancel"), style: .cancel))
        alert.addAction(UIAlertAction(title: localized("history.clear.confirm"), style: .destructive) { [weak self] _ in
            self?.store.clear()
        })
        present(alert, animated: true)
    }
}

extension BrowsingHistoryViewController: UICollectionViewDataSource {

    func collectionView(_ collectionView: UICollectionView, numberOfItemsInSection section: Int) -> Int {
        photos.count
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

        let photo = photos[indexPath.item]
        cell.configure(with: photo, isFavorite: favoritesStore.isFavorite(photo.id))
        cell.onFavoriteTapped = { [weak self] tapped in
            UIImpactFeedbackGenerator(style: .light).impactOccurred()
            self?.favoritesStore.toggle(tapped)
        }
        return cell
    }
}

extension BrowsingHistoryViewController: UICollectionViewDelegate {

    func collectionView(_ collectionView: UICollectionView, didSelectItemAt indexPath: IndexPath) {
        collectionView.deselectItem(at: indexPath, animated: true)
        let photo = photos[indexPath.item]
        navigationController?.pushViewController(
            PhotoDetailViewController(
                photo: photo,
                favoritesStore: favoritesStore,
                contextPhotos: photos
            ),
            animated: true
        )
    }

    func collectionView(
        _ collectionView: UICollectionView,
        contextMenuConfigurationForItemAt indexPath: IndexPath,
        point: CGPoint
    ) -> UIContextMenuConfiguration? {
        let photo = photos[indexPath.item]
        return UIContextMenuConfiguration(identifier: nil, previewProvider: nil) { [weak self] _ in
            let remove = UIAction(
                title: localized("history.remove"),
                image: UIImage(systemName: "clock.badge.xmark"),
                attributes: .destructive
            ) { _ in
                self?.store.remove(photo.id)
            }
            return UIMenu(children: [remove])
        }
    }
}
