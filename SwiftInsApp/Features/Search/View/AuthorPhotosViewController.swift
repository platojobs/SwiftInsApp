import Combine
import SnapKit
import UIKit

/// 作者作品页：展示该作者在图片目录中的全部作品，可收藏并进入详情。
final class AuthorPhotosViewController: BaseViewController {

    private let author: String
    private let photos: [Photo]
    private let favoritesStore: any FavoritesStoring
    private let collectionsStore: any CollectionsStoring
    private let exportService: any PhotoExporting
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
    private lazy var densityMenu = GridDensityMenuController { [weak self] density in
        self?.applyGridDensity(density)
    }

    init(
        author: String,
        photos: [Photo],
        favoritesStore: any FavoritesStoring = FavoritesStore.shared,
        collectionsStore: any CollectionsStoring = CollectionsStore.shared,
        exportService: any PhotoExporting = PhotoExportService()
    ) {
        self.author = author
        self.photos = photos
        self.favoritesStore = favoritesStore
        self.collectionsStore = collectionsStore
        self.exportService = exportService
        super.init(nibName: nil, bundle: nil)
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        title = author
        navigationItem.rightBarButtonItem = densityMenu.item
        setupViews()
        bindFavorites()
        renderContent()
    }

    private func applyGridDensity(_ density: PhotoGridDensity) {
        collectionView.setCollectionViewLayout(
            PhotoGridLayout.make(columns: density.columns),
            animated: false
        )
    }

    private func setupViews() {
        collectionView.backgroundColor = .clear
        collectionView.alwaysBounceVertical = true
        collectionView.dataSource = self
        collectionView.delegate = self
        collectionView.accessibilityIdentifier = "author.photos"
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

    private func renderContent() {
        if photos.isEmpty {
            collectionView.isHidden = true
            overlayView.showEmpty(
                title: localized("author.empty.title"),
                message: localized("author.empty.message")
            )
        } else {
            collectionView.isHidden = false
            overlayView.hide()
        }
    }
}

extension AuthorPhotosViewController: UICollectionViewDataSource {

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

extension AuthorPhotosViewController: UICollectionViewDelegate {

    func collectionView(_ collectionView: UICollectionView, didSelectItemAt indexPath: IndexPath) {
        collectionView.deselectItem(at: indexPath, animated: true)
        let photo = photos[indexPath.item]
        navigationController?.pushViewController(
            PhotoDetailViewController(
                photo: photo,
                favoritesStore: favoritesStore,
                collectionsStore: collectionsStore,
                contextPhotos: photos
            ),
            animated: true
        )
    }

    /// 长按作者作品快捷操作：收藏 / 取消收藏，或直接加入收藏夹。
    func collectionView(
        _ collectionView: UICollectionView,
        contextMenuConfigurationForItemAt indexPath: IndexPath,
        point: CGPoint
    ) -> UIContextMenuConfiguration? {
        guard photos.indices.contains(indexPath.item) else { return nil }
        let photo = photos[indexPath.item]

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
