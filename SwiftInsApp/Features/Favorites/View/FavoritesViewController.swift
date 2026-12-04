import Combine
import SnapKit
import UIKit

/// 收藏页：展示本地保存的图片，支持取消收藏、进入详情以及多选批量删除。
final class FavoritesViewController: BaseViewController {

    private let store: any FavoritesStoring
    private var cancellables = Set<AnyCancellable>()
    private var photos: [Photo] = []

    private var isSelecting = false
    private var selectedIDs: Set<String> = []

    private let collectionView = UICollectionView(
        frame: .zero,
        collectionViewLayout: PhotoGridLayout.make()
    )
    private let overlayView = StateOverlayView()

    private lazy var selectButton = UIBarButtonItem(
        title: localized("common.select"),
        style: .plain,
        target: self,
        action: #selector(toggleSelectionMode)
    )
    private lazy var cancelButton = UIBarButtonItem(
        title: localized("common.cancel"),
        style: .plain,
        target: self,
        action: #selector(toggleSelectionMode)
    )

    private let selectionBar = UIView()
    private let selectAllButton = UIButton(type: .system)
    private let deleteButton = UIButton(type: .system)

    init(store: any FavoritesStoring = FavoritesStore.shared) {
        self.store = store
        super.init(nibName: nil, bundle: nil)
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        title = localized("tab.favorites")
        navigationItem.largeTitleDisplayMode = .always
        setupNavigation()
        setupViews()
        setupSelectionBar()
        bindStore()
        render(store.favorites)
    }

    private func setupNavigation() {
        selectButton.accessibilityIdentifier = "selectFavorites"
        cancelButton.accessibilityIdentifier = "cancelSelection"
        updateNavigationItems()
    }

    private func setupSelectionBar() {
        selectionBar.backgroundColor = AppTheme.cardBackground
        selectionBar.isHidden = true

        let divider = UIView()
        divider.backgroundColor = AppTheme.separator
        selectionBar.addSubview(divider)

        selectAllButton.setTitle(localized("common.selectAll"), for: .normal)
        selectAllButton.titleLabel?.font = .appFont(
            size: 15,
            weight: .semibold,
            textStyle: .body,
            maximumPointSize: 20
        )
        selectAllButton.titleLabel?.adjustsFontForContentSizeCategory = true
        selectAllButton.setTitleColor(AppTheme.accent, for: .normal)
        selectAllButton.accessibilityIdentifier = "selectAllFavorites"
        selectAllButton.addTarget(self, action: #selector(toggleSelectAll), for: .touchUpInside)

        deleteButton.setTitle(localized("common.delete"), for: .normal)
        deleteButton.titleLabel?.font = .appFont(
            size: 15,
            weight: .semibold,
            textStyle: .body,
            maximumPointSize: 20
        )
        deleteButton.titleLabel?.adjustsFontForContentSizeCategory = true
        deleteButton.setTitleColor(.systemRed, for: .normal)
        deleteButton.setTitleColor(.systemGray3, for: .disabled)
        deleteButton.accessibilityIdentifier = "deleteSelected"
        deleteButton.addTarget(self, action: #selector(deleteSelected), for: .touchUpInside)

        selectionBar.addSubview(selectAllButton)
        selectionBar.addSubview(deleteButton)
        view.addSubview(selectionBar)

        divider.snp.makeConstraints { make in
            make.top.leading.trailing.equalToSuperview()
            make.height.equalTo(1 / UIScreen.main.scale)
        }

        selectionBar.snp.makeConstraints { make in
            make.leading.trailing.equalToSuperview()
            make.bottom.equalTo(view.safeAreaLayoutGuide)
            make.height.equalTo(56)
        }

        selectAllButton.snp.makeConstraints { make in
            make.leading.equalToSuperview().offset(20)
            make.centerY.equalToSuperview()
        }

        deleteButton.snp.makeConstraints { make in
            make.trailing.equalToSuperview().offset(-20)
            make.centerY.equalToSuperview()
        }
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

        if photos.isEmpty && isSelecting {
            isSelecting = false
        }
        selectedIDs.formIntersection(Set(photos.map(\.id)))

        collectionView.reloadData()
        updateNavigationItems()
        updateSelectionControls()
        updateSelectionBar()

        if photos.isEmpty {
            overlayView.showEmpty(
                title: localized("favorites.empty.title"),
                message: localized("favorites.empty.message"),
                icon: "heart"
            )
        } else {
            overlayView.hide()
        }
    }

    private func updateNavigationItems() {
        navigationItem.rightBarButtonItem = isSelecting ? cancelButton : (photos.isEmpty ? nil : selectButton)
    }

    private func updateSelectionControls() {
        let isAllSelected = !photos.isEmpty && selectedIDs.count == photos.count
        selectAllButton.setTitle(
            localized(isAllSelected ? "common.deselectAll" : "common.selectAll"),
            for: .normal
        )
        deleteButton.setTitle(
            selectedIDs.isEmpty
                ? localized("common.delete")
                : localized("favorites.deleteCount", selectedIDs.count),
            for: .normal
        )
        deleteButton.isEnabled = !selectedIDs.isEmpty
    }

    private func updateSelectionBar() {
        selectionBar.isHidden = !isSelecting
        let bottomInset: CGFloat = isSelecting ? 56 : 0
        collectionView.contentInset.bottom = bottomInset
        collectionView.verticalScrollIndicatorInsets.bottom = bottomInset
    }

    @objc private func toggleSelectionMode() {
        isSelecting.toggle()
        selectedIDs.removeAll()
        collectionView.reloadData()
        updateNavigationItems()
        updateSelectionControls()
        updateSelectionBar()
    }

    @objc private func toggleSelectAll() {
        if selectedIDs.count == photos.count {
            selectedIDs.removeAll()
        } else {
            selectedIDs = Set(photos.map(\.id))
        }
        collectionView.reloadData()
        updateSelectionControls()
    }

    @objc private func deleteSelected() {
        guard !selectedIDs.isEmpty else { return }
        UIImpactFeedbackGenerator(style: .medium).impactOccurred()
        let ids = selectedIDs
        selectedIDs.removeAll()
        store.remove(ids: ids)
    }

    private func toggleSelection(of photo: Photo) {
        if selectedIDs.contains(photo.id) {
            selectedIDs.remove(photo.id)
        } else {
            selectedIDs.insert(photo.id)
        }
        UISelectionFeedbackGenerator().selectionChanged()

        if let index = photos.firstIndex(where: { $0.id == photo.id }) {
            collectionView.reloadItems(at: [IndexPath(item: index, section: 0)])
        }
        updateSelectionControls()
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

        let photo = photos[indexPath.item]
        cell.configure(with: photo, isFavorite: true)
        cell.setSelecting(isSelecting, selected: selectedIDs.contains(photo.id))
        cell.onFavoriteTapped = { [weak self] photo in
            UIImpactFeedbackGenerator(style: .light).impactOccurred()
            self?.store.remove(photo.id)
        }
        return cell
    }
}

extension FavoritesViewController: UICollectionViewDelegate {

    func collectionView(_ collectionView: UICollectionView, didSelectItemAt indexPath: IndexPath) {
        collectionView.deselectItem(at: indexPath, animated: false)
        let photo = photos[indexPath.item]

        if isSelecting {
            toggleSelection(of: photo)
        } else {
            navigationController?.pushViewController(
                PhotoDetailViewController(
                    photo: photo,
                    favoritesStore: store,
                    contextPhotos: photos
                ),
                animated: true
            )
        }
    }

    func collectionView(
        _ collectionView: UICollectionView,
        contextMenuConfigurationForItemAt indexPath: IndexPath,
        point: CGPoint
    ) -> UIContextMenuConfiguration? {
        guard !isSelecting else { return nil }

        let photo = photos[indexPath.item]
        return UIContextMenuConfiguration(identifier: nil, previewProvider: nil) { [weak self] _ in
            let remove = UIAction(
                title: localized("common.unfavorite"),
                image: UIImage(systemName: "heart.slash"),
                attributes: .destructive
            ) { _ in
                self?.store.remove(photo.id)
            }
            return UIMenu(children: [remove])
        }
    }
}
