import Combine
import SnapKit
import UIKit

/// 作者作品页：展示该作者在图片目录中的全部作品，可收藏、批量保存与分享并进入详情。
final class AuthorPhotosViewController: BaseViewController {

    private let author: String
    private let photos: [Photo]
    private let favoritesStore: any FavoritesStoring
    private let collectionsStore: any CollectionsStoring
    private let followedAuthorsStore: any FollowedAuthorsStoring
    private let exportService: any PhotoExporting
    private let exporter: FavoritesBatchExporter
    private var cancellables = Set<AnyCancellable>()
    private let toast = FeedbackToast()
    private lazy var gridExporter = PhotoGridExporter(
        controller: self,
        service: exportService,
        toast: toast
    )
    private lazy var sharer = BatchPhotoSharer(exporter: exporter)
    /// 批量保存队列：驱动进度条、取消与失败重试。
    private lazy var saveQueue = BatchSaveQueue(exporter: exporter)
    private let saveBanner = BatchSaveBannerView()

    private var isSelecting = false
    private var selectedIDs: Set<String> = []
    private var isSaving = false
    private var isSharing = false
    /// 保存或分享进行中时，禁掉其余选择模式操作，避免重复点击。
    private var isBusy: Bool { isSaving || isSharing }

    private let selectionBar = UIView()
    private let selectAllButton = UIButton(type: .system)
    private let saveButton = UIButton(type: .system)
    private let shareButton = UIButton(type: .system)
    private let addToCollectionButton = UIButton(type: .system)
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
    /// 关注按钮：关注后变成实心标记，方便在关注的作者列表里再次找到该作者。
    private lazy var followButton = UIBarButtonItem(
        image: UIImage(systemName: "person.crop.circle.badge.plus"),
        style: .plain,
        target: self,
        action: #selector(toggleFollow)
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
        followedAuthorsStore: any FollowedAuthorsStoring = FollowedAuthorsStore.shared,
        exportService: any PhotoExporting = PhotoExportService()
    ) {
        self.author = author
        self.photos = photos
        self.favoritesStore = favoritesStore
        self.collectionsStore = collectionsStore
        self.followedAuthorsStore = followedAuthorsStore
        self.exportService = exportService
        self.exporter = FavoritesBatchExporter(exportService: exportService)
        super.init(nibName: nil, bundle: nil)
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        title = author
        setupNavigation()
        setupViews()
        setupSelectionBar()
        bindFavorites()
        bindFollowState()
        bindSaveQueue()
        renderContent()
        updateSelectionControls()
    }

    private func setupNavigation() {
        selectButton.accessibilityIdentifier = "selectAuthorPhotos"
        cancelButton.accessibilityIdentifier = "cancelAuthorSelection"
        followButton.accessibilityIdentifier = "author.follow"
        updateNavigationItems()
        updateFollowButton()
    }

    private func updateNavigationItems() {
        if isSelecting {
            navigationItem.rightBarButtonItems = [cancelButton]
        } else if photos.isEmpty {
            navigationItem.rightBarButtonItems = [followButton, densityMenu.item]
        } else {
            navigationItem.rightBarButtonItems = [followButton, densityMenu.item, selectButton]
        }
    }

    /// 关注按钮状态：关注后换成实心标记，VoiceOver 也能读出当前是否已关注。
    private func updateFollowButton() {
        let isFollowing = followedAuthorsStore.isFollowing(author)
        followButton.image = UIImage(
            systemName: isFollowing
                ? "person.crop.circle.badge.checkmark"
                : "person.crop.circle.badge.plus"
        )
        followButton.accessibilityLabel = localized(isFollowing ? "authors.unfollow" : "authors.follow")
        followButton.accessibilityValue = localized(
            isFollowing ? "authors.followed.state" : "authors.notFollowed.state"
        )
    }

    private func bindFollowState() {
        followedAuthorsStore.authorsPublisher
            .receive(on: RunLoop.main)
            .sink { [weak self] _ in
                self?.updateFollowButton()
            }
            .store(in: &cancellables)
    }

    @objc private func toggleFollow() {
        let isFollowing = followedAuthorsStore.isFollowing(author)
        followedAuthorsStore.toggle(author)
        UIImpactFeedbackGenerator(style: .light).impactOccurred()
        toast.show(
            localized(isFollowing ? "authors.unfollowed.toast" : "authors.followed.toast", author),
            in: view
        )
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

    /// 选择模式底栏：全选、批量保存、批量分享与批量加入收藏夹。
    private func setupSelectionBar() {
        selectionBar.backgroundColor = AppTheme.cardBackground
        selectionBar.isHidden = true

        let divider = UIView()
        divider.backgroundColor = AppTheme.separator
        selectionBar.addSubview(divider)

        [selectAllButton, saveButton, shareButton].forEach { button in
            button.titleLabel?.font = .appFont(
                size: 15,
                weight: .semibold,
                textStyle: .body,
                maximumPointSize: 20
            )
            button.titleLabel?.adjustsFontForContentSizeCategory = true
            button.setTitleColor(AppTheme.accent, for: .normal)
            button.setTitleColor(.systemGray3, for: .disabled)
            selectionBar.addSubview(button)
        }

        selectAllButton.setTitle(localized("common.selectAll"), for: .normal)
        selectAllButton.accessibilityIdentifier = "selectAllAuthorPhotos"
        selectAllButton.addTarget(self, action: #selector(toggleSelectAll), for: .touchUpInside)

        saveButton.setTitle(localized("common.saveSelected"), for: .normal)
        saveButton.accessibilityIdentifier = "saveSelectedAuthorPhotos"
        saveButton.addTarget(self, action: #selector(saveSelected), for: .touchUpInside)

        shareButton.setTitle(localized("common.shareSelected"), for: .normal)
        shareButton.accessibilityIdentifier = "shareSelectedAuthorPhotos"
        shareButton.addTarget(self, action: #selector(shareSelected), for: .touchUpInside)

        var addConfiguration = UIButton.Configuration.plain()
        addConfiguration.image = UIImage(
            systemName: "folder.badge.plus",
            withConfiguration: UIImage.SymbolConfiguration(pointSize: 17, weight: .semibold)
        )
        addConfiguration.baseForegroundColor = AppTheme.accent
        addConfiguration.contentInsets = .zero
        addToCollectionButton.configuration = addConfiguration
        addToCollectionButton.accessibilityIdentifier = "addSelectedAuthorPhotosToCollection"
        addToCollectionButton.accessibilityLabel = localized("collections.addPhoto")
        addToCollectionButton.addTarget(
            self,
            action: #selector(addSelectedToCollection),
            for: .touchUpInside
        )
        selectionBar.addSubview(addToCollectionButton)

        let actionStack = UIStackView(arrangedSubviews: [saveButton, shareButton, addToCollectionButton])
        actionStack.axis = .horizontal
        actionStack.alignment = .center
        actionStack.spacing = 20
        selectionBar.addSubview(actionStack)

        view.addSubview(selectionBar)
        view.addSubview(saveBanner)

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
            make.trailing.lessThanOrEqualTo(actionStack.snp.leading).offset(-12)
        }

        actionStack.snp.makeConstraints { make in
            make.trailing.equalToSuperview().offset(-20)
            make.centerY.equalToSuperview()
        }

        addToCollectionButton.snp.makeConstraints { make in
            make.width.height.equalTo(32)
        }

        saveBanner.snp.makeConstraints { make in
            make.centerX.equalToSuperview()
            make.bottom.equalTo(view.safeAreaLayoutGuide).offset(-72)
            make.leading.greaterThanOrEqualTo(view.safeAreaLayoutGuide).offset(20)
            make.trailing.lessThanOrEqualTo(view.safeAreaLayoutGuide).offset(-20)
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

    private func bindSaveQueue() {
        saveQueue.$state
            .receive(on: RunLoop.main)
            .sink { [weak self] state in
                self?.renderSaveState(state)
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

    // MARK: - Selection

    private var selectedPhotos: [Photo] {
        photos.filter { selectedIDs.contains($0.id) }
    }

    @objc private func toggleSelectionMode() {
        isSelecting.toggle()
        selectedIDs.removeAll()
        saveQueue.dismiss()
        updateNavigationItems()
        updateSelectionControls()
        collectionView.reloadData()
    }

    @objc private func toggleSelectAll() {
        if !photos.isEmpty && selectedIDs.count == photos.count {
            selectedIDs.removeAll()
        } else {
            selectedIDs = Set(photos.map(\.id))
        }
        collectionView.reloadData()
        updateSelectionControls()
    }

    private func updateSelectionControls() {
        let isAllSelected = !photos.isEmpty && selectedIDs.count == photos.count

        selectAllButton.setTitle(
            localized(isAllSelected ? "common.deselectAll" : "common.selectAll"),
            for: .normal
        )
        selectAllButton.isEnabled = !isBusy
        saveButton.setTitle(
            localized(isSaving ? "common.savingSelected" : "common.saveSelected"),
            for: .normal
        )
        saveButton.isEnabled = !selectedIDs.isEmpty && !isBusy
        shareButton.isEnabled = !selectedIDs.isEmpty && !isBusy
        addToCollectionButton.isEnabled = !selectedIDs.isEmpty && !isBusy

        selectionBar.isHidden = !isSelecting
        let bottomInset: CGFloat = isSelecting ? 56 : 0
        collectionView.contentInset.bottom = bottomInset
        collectionView.verticalScrollIndicatorInsets.bottom = bottomInset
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

    @objc private func saveSelected() {
        guard !isBusy, !selectedIDs.isEmpty else { return }
        let photos = selectedPhotos
        guard !photos.isEmpty else { return }

        UIImpactFeedbackGenerator(style: .light).impactOccurred()
        saveQueue.start(photos: photos)
    }

    @objc private func shareSelected() {
        guard !isBusy, !selectedIDs.isEmpty else { return }
        let photos = selectedPhotos
        guard !photos.isEmpty else { return }

        isSharing = true
        updateSelectionControls()
        toast.show(localized("common.preparingShare"), in: view)

        sharer.share(
            photos: photos,
            from: self,
            progress: { [weak self] completed, total in
                guard let self else { return }
                self.toast.show(
                    localized("common.shareProgress", completed, total),
                    in: self.view
                )
            },
            completion: { [weak self] presented, failedCount in
                guard let self else { return }
                self.isSharing = false
                self.updateSelectionControls()

                guard presented else {
                    UINotificationFeedbackGenerator().notificationOccurred(.error)
                    self.toast.show(localized("common.shareFailed"), in: self.view)
                    return
                }

                if failedCount > 0 {
                    self.toast.show(
                        localized(
                            "common.shareResultPartial",
                            photos.count - failedCount,
                            failedCount
                        ),
                        in: self.view
                    )
                }
            }
        )
    }

    @objc private func addSelectedToCollection() {
        guard !isBusy, !selectedIDs.isEmpty else { return }
        let photos = selectedPhotos
        guard !photos.isEmpty else { return }

        CollectionPicker.present(
            from: self,
            photos: photos,
            store: collectionsStore
        ) { [weak self] collection in
            guard let self else { return }
            self.selectedIDs.removeAll()
            self.collectionView.reloadData()
            self.updateSelectionControls()
            self.toast.show(
                localized("collections.addedCount", photos.count, collection.name),
                in: self.view
            )
        }
    }

    /// 把队列状态映射到进度条与选择栏：进行中可取消，失败可重试，全部成功则清空选中。
    private func renderSaveState(_ state: BatchSaveQueue.State) {
        switch state {
        case .idle:
            isSaving = false
            saveBanner.hide()
            updateSelectionControls()

        case let .running(completed, total):
            isSaving = true
            updateSelectionControls()
            saveBanner.show(
                text: localized("common.saveProgress", completed, total),
                isRunning: true,
                actionTitle: localized("common.cancel")
            ) { [weak self] in
                self?.saveQueue.cancel()
            }

        case let .finished(saved, failed):
            isSaving = false
            updateSelectionControls()

            guard failed > 0 else {
                UINotificationFeedbackGenerator().notificationOccurred(.success)
                selectedIDs.removeAll()
                collectionView.reloadData()
                updateSelectionControls()
                saveBanner.show(
                    text: localized("common.saveResult", saved),
                    isRunning: false,
                    autoHideAfter: 3
                )
                return
            }

            UINotificationFeedbackGenerator().notificationOccurred(.warning)
            saveBanner.show(
                text: localized("common.saveResultPartial", saved, failed),
                isRunning: false,
                actionTitle: localized("common.retryFailed")
            ) { [weak self] in
                self?.saveQueue.retryFailed()
            }

        case let .permissionDenied(saved):
            isSaving = false
            updateSelectionControls()
            saveBanner.hide()
            UINotificationFeedbackGenerator().notificationOccurred(.error)
            presentPermissionAlert()
        }
    }

    private func presentPermissionAlert() {
        let alert = UIAlertController(
            title: localized("common.actionFailed"),
            message: PhotoExportError.permissionDenied.errorDescription,
            preferredStyle: .alert
        )
        alert.addAction(UIAlertAction(title: localized("common.settings"), style: .default) { _ in
            guard let url = URL(string: UIApplication.openSettingsURLString) else { return }
            UIApplication.shared.open(url)
        })
        alert.addAction(UIAlertAction(title: localized("common.ok"), style: .cancel))
        present(alert, animated: true)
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
        cell.setSelecting(isSelecting, selected: selectedIDs.contains(photo.id))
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
        guard photos.indices.contains(indexPath.item) else { return }
        let photo = photos[indexPath.item]

        // 选择模式下点按只切换勾选，不进入详情。
        guard !isSelecting else {
            toggleSelection(of: photo)
            return
        }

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
        // 选择模式下长按不弹快捷菜单，避免与勾选操作冲突。
        guard !isSelecting, photos.indices.contains(indexPath.item) else { return nil }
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
