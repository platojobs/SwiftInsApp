import Combine
import SnapKit
import UIKit

/// 收藏夹详情：展示收藏夹内的图片，可移除图片、重命名或删除收藏夹。
final class CollectionDetailViewController: BaseViewController {

    private let collectionID: String
    private let store: any CollectionsStoring
    private let favoritesStore: any FavoritesStoring
    private var cancellables = Set<AnyCancellable>()
    private var collection: PhotoCollection?

    private let collectionView = UICollectionView(
        frame: .zero,
        collectionViewLayout: PhotoGridLayout.make()
    )
    private let overlayView = StateOverlayView()
    private lazy var densityMenu = GridDensityMenuController { [weak self] density in
        self?.applyGridDensity(density)
    }

    init(
        collectionID: String,
        store: any CollectionsStoring = CollectionsStore.shared,
        favoritesStore: any FavoritesStoring = FavoritesStore.shared
    ) {
        self.collectionID = collectionID
        self.store = store
        self.favoritesStore = favoritesStore
        super.init(nibName: nil, bundle: nil)
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        setupViews()
        setupNavigation()
        bindStore()
        bindFavorites()
        render()
    }

    private func setupNavigation() {
        let manageItem = UIBarButtonItem(
            image: UIImage(systemName: "ellipsis.circle"),
            menu: UIMenu(children: [
                UIAction(
                    title: localized("collections.rename"),
                    image: UIImage(systemName: "pencil")
                ) { [weak self] _ in
                    self?.presentRename()
                },
                UIAction(
                    title: localized("collections.delete"),
                    image: UIImage(systemName: "trash"),
                    attributes: .destructive
                ) { [weak self] _ in
                    self?.presentDelete()
                }
            ])
        )
        manageItem.accessibilityLabel = localized("collections.manage")
        navigationItem.rightBarButtonItems = [densityMenu.item, manageItem]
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
        collectionView.accessibilityIdentifier = "collection.photos"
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
        store.collectionsPublisher
            .receive(on: RunLoop.main)
            .sink { [weak self] collections in
                guard let self else { return }
                guard let collection = collections.first(where: { $0.id == self.collectionID }) else {
                    self.navigationController?.popViewController(animated: true)
                    return
                }
                self.collection = collection
                self.render()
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
        guard let photos = collection?.photos else { return }
        for indexPath in collectionView.indexPathsForVisibleItems {
            guard
                indexPath.item < photos.count,
                let cell = collectionView.cellForItem(at: indexPath) as? PhotoCell
            else { continue }
            cell.applyFavoriteState(favoritesStore.isFavorite(photos[indexPath.item].id))
        }
    }

    private func render() {
        guard let collection else {
            title = localized("collections.title")
            collectionView.isHidden = true
            return
        }

        title = collection.name
        collectionView.reloadData()

        if collection.photos.isEmpty {
            collectionView.isHidden = true
            overlayView.showEmpty(
                title: localized("collections.detail.empty.title"),
                message: localized("collections.detail.empty.message"),
                icon: "folder"
            )
        } else {
            collectionView.isHidden = false
            overlayView.hide()
        }
    }

    private func presentRename() {
        guard let collection else { return }

        let alert = UIAlertController(
            title: localized("collections.rename"),
            message: nil,
            preferredStyle: .alert
        )
        alert.addTextField { field in
            field.text = collection.name
            field.placeholder = localized("collections.namePlaceholder")
            field.clearButtonMode = .whileEditing
        }
        alert.addAction(UIAlertAction(title: localized("common.cancel"), style: .cancel))
        alert.addAction(UIAlertAction(title: localized("collections.saveAction"), style: .default) { [weak self, weak alert] _ in
            let text = alert?.textFields?.first?.text?
                .trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            guard !text.isEmpty else { return }
            self?.store.rename(id: collection.id, to: text)
        })
        present(alert, animated: true)
    }

    private func presentDelete() {
        guard let collection else { return }

        let alert = UIAlertController(
            title: localized("collections.delete"),
            message: localized("collections.deleteConfirm"),
            preferredStyle: .alert
        )
        alert.addAction(UIAlertAction(title: localized("common.cancel"), style: .cancel))
        alert.addAction(UIAlertAction(title: localized("common.delete"), style: .destructive) { [weak self] _ in
            self?.store.delete(id: collection.id)
        })
        present(alert, animated: true)
    }
}

extension CollectionDetailViewController: UICollectionViewDataSource {

    func collectionView(_ collectionView: UICollectionView, numberOfItemsInSection section: Int) -> Int {
        collection?.photos.count ?? 0
    }

    func collectionView(
        _ collectionView: UICollectionView,
        cellForItemAt indexPath: IndexPath
    ) -> UICollectionViewCell {
        guard
            let cell = collectionView.dequeueReusableCell(
                withReuseIdentifier: PhotoCell.reuseIdentifier,
                for: indexPath
            ) as? PhotoCell,
            let photo = collection?.photos[indexPath.item]
        else {
            return UICollectionViewCell()
        }

        cell.configure(with: photo, isFavorite: favoritesStore.isFavorite(photo.id))
        cell.onFavoriteTapped = { [weak self] tapped in
            UIImpactFeedbackGenerator(style: .light).impactOccurred()
            self?.favoritesStore.toggle(tapped)
        }
        return cell
    }
}

extension CollectionDetailViewController: UICollectionViewDelegate {

    func collectionView(_ collectionView: UICollectionView, didSelectItemAt indexPath: IndexPath) {
        collectionView.deselectItem(at: indexPath, animated: true)
        guard let photos = collection?.photos, photos.indices.contains(indexPath.item) else { return }
        navigationController?.pushViewController(
            PhotoDetailViewController(
                photo: photos[indexPath.item],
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
        guard let photo = collection?.photos[indexPath.item] else { return nil }

        return UIContextMenuConfiguration(identifier: nil, previewProvider: nil) { [weak self] _ in
            let remove = UIAction(
                title: localized("collections.removePhoto"),
                image: UIImage(systemName: "folder.badge.minus"),
                attributes: .destructive
            ) { _ in
                self?.store.remove(photoID: photo.id, from: self?.collectionID ?? "")
            }
            return UIMenu(children: [remove])
        }
    }
}
