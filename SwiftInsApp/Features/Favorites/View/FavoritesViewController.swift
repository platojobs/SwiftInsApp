import Combine
import SnapKit
import UIKit

/// 收藏页：展示本地保存的图片，支持取消收藏与进入详情。
final class FavoritesViewController: BaseViewController {

    private let store: any FavoritesStoring
    private var cancellables = Set<AnyCancellable>()
    private var photos: [Photo] = []

    private let collectionView = UICollectionView(
        frame: .zero,
        collectionViewLayout: PhotoGridLayout.make()
    )
    private let overlayView = StateOverlayView()

    init(store: any FavoritesStoring = FavoritesStore.shared) {
        self.store = store
        super.init(nibName: nil, bundle: nil)
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        title = "收藏"
        navigationItem.largeTitleDisplayMode = .always
        setupViews()
        bindStore()
        render(store.favorites)
    }

    private func setupViews() {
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
        store.favoritesPublisher
            .receive(on: RunLoop.main)
            .sink { [weak self] photos in
                self?.render(photos)
            }
            .store(in: &cancellables)
    }

    private func render(_ photos: [Photo]) {
        self.photos = photos
        collectionView.reloadData()

        if photos.isEmpty {
            overlayView.showEmpty(
                title: "还没有收藏",
                message: "在图库里点按图片右上角的心形，收藏的图片会出现在这里",
                icon: "heart"
            )
        } else {
            overlayView.hide()
        }
    }
}

extension FavoritesViewController: UICollectionViewDataSource {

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

        cell.configure(with: photos[indexPath.item], isFavorite: true)
        cell.onFavoriteTapped = { [weak self] photo in
            UIImpactFeedbackGenerator(style: .light).impactOccurred()
            self?.store.remove(photo.id)
        }
        return cell
    }
}

extension FavoritesViewController: UICollectionViewDelegate {

    func collectionView(_ collectionView: UICollectionView, didSelectItemAt indexPath: IndexPath) {
        collectionView.deselectItem(at: indexPath, animated: true)
        navigationController?.pushViewController(
            PhotoDetailViewController(photo: photos[indexPath.item], favoritesStore: store),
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
                title: "取消收藏",
                image: UIImage(systemName: "heart.slash"),
                attributes: .destructive
            ) { _ in
                self?.store.remove(photo.id)
            }
            return UIMenu(children: [remove])
        }
    }
}
