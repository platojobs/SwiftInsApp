import Combine
import SnapKit
import UIKit

final class PhotoListViewController: BaseViewController {

    private let viewModel: PhotoListViewModel
    private let favoritesStore: any FavoritesStoring
    private let collectionsStore: any CollectionsStoring
    private let exportService: any PhotoExporting
    private let connectivity: ConnectivityStore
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
    /// 上一次「随机一张」挑中的图片，避免连续两次打开同一张。
    private var lastSurpriseID: String?
    private var isSaving = false
    private var isSharing = false
    /// 拼贴合成进行中，避免与保存 / 分享重复触发。
    private var isMakingCollage = false
    /// 保存、分享或合成拼贴进行中时，禁掉其余选择模式操作，避免重复点击。
    private var isBusy: Bool { isSaving || isSharing || isMakingCollage }

    private let selectionBar = UIView()
    private let selectAllButton = UIButton(type: .system)
    private let saveButton = UIButton(type: .system)
    private let shareButton = UIButton(type: .system)
    private let collageButton = UIButton(type: .system)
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
    /// 比例筛选按钮：菜单里切换全部 / 横图 / 竖图 / 方图，图标随筛选状态换成实心。
    private let filterItem = UIBarButtonItem(
        image: UIImage(systemName: "line.3.horizontal.decrease.circle"),
        style: .plain,
        target: nil,
        action: nil
    )
    /// 今日精选入口：以浮层形式打开每日推荐。
    private lazy var dailyPicksItem = UIBarButtonItem(
        image: UIImage(systemName: "sparkles"),
        style: .plain,
        target: self,
        action: #selector(presentDailyPicks)
    )
    /// 随机一张入口：从已加载的图片里挑一张直接进入详情。
    private lazy var surpriseItem = UIBarButtonItem(
        image: UIImage(systemName: "shuffle"),
        style: .plain,
        target: self,
        action: #selector(presentSurprise)
    )

    private let collectionView = UICollectionView(
        frame: .zero,
        collectionViewLayout: PhotoGridLayout.make()
    )
    private let refreshControl = UIRefreshControl()
    private let overlayView = StateOverlayView()
    private lazy var densityMenu = GridDensityMenuController { [weak self] density in
        self?.applyGridDensity(density)
    }
    private let footerSpinner = UIActivityIndicatorView(style: .medium)
    private let footerRetryButton = UIButton(type: .system)

    init(
        viewModel: PhotoListViewModel? = nil,
        favoritesStore: any FavoritesStoring = FavoritesStore.shared,
        collectionsStore: any CollectionsStoring = CollectionsStore.shared,
        exportService: any PhotoExporting = PhotoExportService(),
        connectivity: ConnectivityStore? = nil
    ) {
        self.viewModel = viewModel ?? PhotoListViewModel()
        self.favoritesStore = favoritesStore
        self.collectionsStore = collectionsStore
        self.exportService = exportService
        // 默认值在 init 内解析，避免在非隔离的默认参数里访问 MainActor 单例。
        self.connectivity = connectivity ?? .shared
        self.exporter = FavoritesBatchExporter(exportService: exportService)
        super.init(nibName: nil, bundle: nil)
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        setupNavigation()
        setupViews()
        setupSelectionBar()
        bindViewModel()
        bindFavorites()
        bindSaveQueue()
        bindConnectivity()
        viewModel.loadInitial()
    }

    private func setupNavigation() {
        title = localized("tab.gallery")
        navigationItem.largeTitleDisplayMode = .always
        selectButton.accessibilityIdentifier = "selectGallery"
        cancelButton.accessibilityIdentifier = "cancelGallerySelection"
        filterItem.accessibilityIdentifier = "photoFilter"
        filterItem.accessibilityLabel = localized("photos.filter.title")
        dailyPicksItem.accessibilityIdentifier = "dailyPicks"
        dailyPicksItem.accessibilityLabel = localized("dailyPicks.entry")
        surpriseItem.accessibilityIdentifier = "surprisePhoto"
        surpriseItem.accessibilityLabel = localized("photos.surprise")
        navigationItem.leftBarButtonItems = [dailyPicksItem, surpriseItem]
        rebuildFilterMenu()
        updateNavigationItems()
    }

    private func updateNavigationItems() {
        // 选择模式下先收起随机入口，避免误触离开当前多选。
        surpriseItem.isEnabled = !isSelecting

        if isSelecting {
            navigationItem.rightBarButtonItems = [cancelButton]
        } else {
            let hasContent = !viewModel.photos.isEmpty
            navigationItem.rightBarButtonItems = [
                hasContent || viewModel.orientationFilter != .all ? filterItem : nil,
                hasContent ? densityMenu.item : nil,
                hasContent ? selectButton : nil
            ].compactMap { $0 }
        }
    }

    /// 重建筛选菜单：勾选当前比例，图标在筛选生效时变成实心。
    private func rebuildFilterMenu() {
        let current = viewModel.orientationFilter
        filterItem.image = UIImage(
            systemName: current == .all
                ? "line.3.horizontal.decrease.circle"
                : "line.3.horizontal.decrease.circle.fill"
        )
        filterItem.accessibilityValue = localized(current.titleKey)
        filterItem.menu = UIMenu(
            title: localized("photos.filter.title"),
            children: PhotoOrientationFilter.allCases.map { filter in
                UIAction(
                    title: localized(filter.titleKey),
                    state: filter == current ? .on : .off
                ) { [weak self] _ in
                    self?.viewModel.setOrientationFilter(filter)
                }
            }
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
        collectionView.register(PhotoCell.self, forCellWithReuseIdentifier: PhotoCell.reuseIdentifier)

        refreshControl.tintColor = AppTheme.accent
        refreshControl.addTarget(self, action: #selector(handleRefresh), for: .valueChanged)
        collectionView.refreshControl = refreshControl

        footerSpinner.hidesWhenStopped = true
        footerSpinner.color = AppTheme.secondaryText

        var retryConfiguration = UIButton.Configuration.plain()
        retryConfiguration.title = localized("photos.loadMore.retry")
        retryConfiguration.baseForegroundColor = AppTheme.accent
        retryConfiguration.titleTextAttributesTransformer = UIConfigurationTextAttributesTransformer { incoming in
            var outgoing = incoming
            outgoing.font = .appFont(
                size: 13,
                weight: .medium,
                textStyle: .footnote,
                maximumPointSize: 18
            )
            return outgoing
        }
        footerRetryButton.configuration = retryConfiguration
        footerRetryButton.accessibilityIdentifier = "photos.loadMore.retry"
        footerRetryButton.isHidden = true
        footerRetryButton.addTarget(self, action: #selector(handleRetryLoadMore), for: .touchUpInside)

        overlayView.onRetry = { [weak self] in
            self?.viewModel.reload()
        }

        view.addSubview(collectionView)
        view.addSubview(overlayView)
        view.addSubview(footerSpinner)
        view.addSubview(footerRetryButton)

        collectionView.snp.makeConstraints { make in
            make.edges.equalToSuperview()
        }

        overlayView.snp.makeConstraints { make in
            make.edges.equalToSuperview()
        }

        footerSpinner.snp.makeConstraints { make in
            make.centerX.equalToSuperview()
            make.bottom.equalTo(view.safeAreaLayoutGuide.snp.bottom).offset(-8)
        }

        footerRetryButton.snp.makeConstraints { make in
            make.centerX.equalToSuperview()
            make.bottom.equalTo(view.safeAreaLayoutGuide.snp.bottom).offset(-8)
        }

        view.addSubview(saveBanner)
        saveBanner.snp.makeConstraints { make in
            make.centerX.equalToSuperview()
            make.bottom.equalTo(view.safeAreaLayoutGuide).offset(-72)
            make.leading.greaterThanOrEqualTo(view.safeAreaLayoutGuide).offset(20)
            make.trailing.lessThanOrEqualTo(view.safeAreaLayoutGuide).offset(-20)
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
        selectAllButton.accessibilityIdentifier = "selectAllGallery"
        selectAllButton.addTarget(self, action: #selector(toggleSelectAll), for: .touchUpInside)

        saveButton.setTitle(localized("common.saveSelected"), for: .normal)
        saveButton.accessibilityIdentifier = "saveSelectedGallery"
        saveButton.addTarget(self, action: #selector(saveSelected), for: .touchUpInside)

        shareButton.setTitle(localized("common.shareSelected"), for: .normal)
        shareButton.accessibilityIdentifier = "shareSelectedGallery"
        shareButton.addTarget(self, action: #selector(shareSelected), for: .touchUpInside)

        var addConfiguration = UIButton.Configuration.plain()
        addConfiguration.image = UIImage(
            systemName: "folder.badge.plus",
            withConfiguration: UIImage.SymbolConfiguration(pointSize: 17, weight: .semibold)
        )
        addConfiguration.baseForegroundColor = AppTheme.accent
        addConfiguration.contentInsets = .zero
        addToCollectionButton.configuration = addConfiguration
        addToCollectionButton.accessibilityIdentifier = "addSelectedGalleryToCollection"
        addToCollectionButton.accessibilityLabel = localized("collections.addPhoto")
        addToCollectionButton.addTarget(
            self,
            action: #selector(addSelectedToCollection),
            for: .touchUpInside
        )
        selectionBar.addSubview(addToCollectionButton)

        var collageConfiguration = UIButton.Configuration.plain()
        collageConfiguration.image = UIImage(
            systemName: "square.grid.2x2",
            withConfiguration: UIImage.SymbolConfiguration(pointSize: 17, weight: .semibold)
        )
        collageConfiguration.baseForegroundColor = AppTheme.accent
        collageConfiguration.contentInsets = .zero
        collageButton.configuration = collageConfiguration
        collageButton.accessibilityIdentifier = "makeCollage"
        collageButton.accessibilityLabel = localized("collage.action")
        collageButton.addTarget(self, action: #selector(makeCollage), for: .touchUpInside)
        selectionBar.addSubview(collageButton)

        let actionStack = UIStackView(
            arrangedSubviews: [saveButton, shareButton, collageButton, addToCollectionButton]
        )
        actionStack.axis = .horizontal
        actionStack.alignment = .center
        actionStack.spacing = 20
        selectionBar.addSubview(actionStack)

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
            make.trailing.lessThanOrEqualTo(actionStack.snp.leading).offset(-12)
        }

        actionStack.snp.makeConstraints { make in
            make.trailing.equalToSuperview().offset(-20)
            make.centerY.equalToSuperview()
        }

        addToCollectionButton.snp.makeConstraints { make in
            make.width.height.equalTo(32)
        }

        collageButton.snp.makeConstraints { make in
            make.width.height.equalTo(32)
        }
    }

    private func bindViewModel() {
        viewModel.$photos
            .receive(on: RunLoop.main)
            .sink { [weak self] photos in
                guard let self else { return }
                // 刷新后图片整体换掉，选中的 id 需要跟着收敛，避免保存到已不在列表里的图片。
                self.selectedIDs.formIntersection(Set(photos.map(\.id)))
                self.collectionView.reloadData()
                self.updateNavigationItems()
                self.updateSelectionControls()
            }
            .store(in: &cancellables)

        viewModel.$state
            .receive(on: RunLoop.main)
            .sink { [weak self] state in
                self?.render(state)
            }
            .store(in: &cancellables)

        viewModel.$orientationFilter
            .receive(on: RunLoop.main)
            .sink { [weak self] _ in
                guard let self else { return }
                self.rebuildFilterMenu()
                self.updateNavigationItems()
            }
            .store(in: &cancellables)

        viewModel.$isRefreshing
            .receive(on: RunLoop.main)
            .sink { [weak self] isRefreshing in
                guard let self, !isRefreshing else { return }
                self.refreshControl.endRefreshing()
            }
            .store(in: &cancellables)

        viewModel.$isLoadingMore
            .receive(on: RunLoop.main)
            .sink { [weak self] isLoadingMore in
                guard let self else { return }
                if isLoadingMore {
                    self.footerSpinner.startAnimating()
                } else {
                    self.footerSpinner.stopAnimating()
                }
                self.updateFooterInset()
            }
            .store(in: &cancellables)

        viewModel.$loadMoreErrorMessage
            .receive(on: RunLoop.main)
            .sink { [weak self] message in
                guard let self else { return }
                self.footerRetryButton.isHidden = message == nil
                self.updateFooterInset()
            }
            .store(in: &cancellables)

        viewModel.$refreshErrorMessage
            .receive(on: RunLoop.main)
            .compactMap { $0 }
            .sink { [weak self] message in
                self?.presentRefreshError(message)
            }
            .store(in: &cancellables)
    }

    /// 底部出现加载指示、重试按钮或选择栏时预留空间，避免盖住最后一行卡片并拦截点击。
    private func updateFooterInset() {
        let hasFooter = viewModel.isLoadingMore || viewModel.loadMoreErrorMessage != nil
        let bottom: CGFloat = (isSelecting ? 56 : 0) + (hasFooter ? 56 : 0)
        guard collectionView.contentInset.bottom != bottom else { return }
        collectionView.contentInset.bottom = bottom
        collectionView.verticalScrollIndicatorInsets.bottom = bottom
    }

    private func presentRefreshError(_ message: String) {
        guard presentedViewController == nil else { return }
        viewModel.clearRefreshError()

        let alert = UIAlertController(
            title: localized("photos.refreshFailed.title"),
            message: message,
            preferredStyle: .alert
        )
        alert.addAction(UIAlertAction(title: localized("common.ok"), style: .cancel))
        present(alert, animated: true)
    }

    private func render(_ state: PhotoListViewModel.ViewState) {
        switch state {
        case .idle, .loading:
            overlayView.showLoading()
        case .loaded:
            overlayView.hide()
        case .empty:
            // 比例筛选把内容筛空时，给出「清除筛选」的出口，而不是只让用户重试。
            if viewModel.orientationFilter != .all {
                overlayView.showEmpty(
                    title: localized("photos.filter.empty.title"),
                    message: localized("photos.filter.empty.message"),
                    icon: "line.3.horizontal.decrease.circle",
                    actionTitle: localized("photos.filter.clear"),
                    onAction: { [weak self] in
                        self?.viewModel.setOrientationFilter(.all)
                    }
                )
                return
            }

            overlayView.showEmpty(
                title: localized("photos.empty.title"),
                message: localized("photos.empty.message"),
                actionTitle: localized("common.retry"),
                onAction: { [weak self] in
                    self?.viewModel.reload()
                }
            )
        case .failed(let message):
            overlayView.showError(message: message)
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

    /// 断网导致加载失败时，网络恢复后自动重新加载，省去用户手动重试。
    private func bindConnectivity() {
        connectivity.$isOffline
            .receive(on: RunLoop.main)
            .sink { [weak self] isOffline in
                guard let self, !isOffline, case .failed = self.viewModel.state else { return }
                self.viewModel.reload()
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

    private func toggleFavorite(_ photo: Photo) {
        UIImpactFeedbackGenerator(style: .light).impactOccurred()
        favoritesStore.toggle(photo)
    }

    private func bindSaveQueue() {
        saveQueue.$state
            .receive(on: RunLoop.main)
            .sink { [weak self] state in
                self?.renderSaveState(state)
            }
            .store(in: &cancellables)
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

    // MARK: - Selection

    private var selectedPhotos: [Photo] {
        viewModel.photos.filter { selectedIDs.contains($0.id) }
    }

    @objc private func toggleSelectionMode() {
        isSelecting.toggle()
        selectedIDs.removeAll()
        updateNavigationItems()
        updateSelectionControls()
        collectionView.reloadData()
    }

    @objc private func toggleSelectAll() {
        let photos = viewModel.photos
        if !photos.isEmpty && selectedIDs.count == photos.count {
            selectedIDs.removeAll()
        } else {
            selectedIDs = Set(photos.map(\.id))
        }
        collectionView.reloadData()
        updateSelectionControls()
    }

    /// 从长按菜单进入选择模式，并选中已加载列表里与这张图片同作者的全部图片。
    private func selectSameAuthor(as photo: Photo) {
        let ids = SameAuthorSelection.ids(sharingAuthorOf: photo, in: viewModel.photos)
        guard !ids.isEmpty else { return }

        isSelecting = true
        selectedIDs = ids
        UISelectionFeedbackGenerator().selectionChanged()
        updateNavigationItems()
        updateSelectionControls()
        collectionView.reloadData()
        toast.show(localized("photos.selectSameAuthor.result", ids.count), in: view)
    }

    private func updateSelectionControls() {
        let photos = viewModel.photos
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
        // 拼贴至少需要两张图片。
        collageButton.isEnabled = selectedIDs.count >= 2 && !isBusy

        selectionBar.isHidden = !isSelecting
        updateFooterInset()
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

    /// 拼贴：把选中的图片下载后合成为一张，再进入预览页保存或分享。
    @objc private func makeCollage() {
        guard !isBusy else { return }
        let photos = Array(selectedPhotos.prefix(PhotoCollageComposer.maxPhotoCount))
        guard photos.count >= 2 else { return }

        isMakingCollage = true
        updateSelectionControls()
        toast.show(localized("collage.preparing", 0, photos.count), in: view, duration: 30)

        Task { [weak self] in
            guard let self else { return }
            var images: [UIImage] = []

            do {
                for (index, photo) in photos.enumerated() {
                    self.toast.show(
                        localized("collage.preparing", index + 1, photos.count),
                        in: self.view,
                        duration: 30
                    )
                    images.append(try await self.exportService.downloadOriginal(for: photo))
                }
            } catch {
                self.isMakingCollage = false
                self.updateSelectionControls()
                UINotificationFeedbackGenerator().notificationOccurred(.error)
                self.toast.show(localized("collage.failed"), in: self.view)
                return
            }

            self.isMakingCollage = false
            self.updateSelectionControls()
            self.toast.isHidden = true

            let preview = CollagePreviewViewController(
                images: images,
                exportService: self.exportService
            )
            self.navigationController?.pushViewController(preview, animated: true)
        }
    }

    /// 打开今日精选：以页卡形式展示，保留图库当前状态。
    @objc func presentDailyPicks() {
        let controller = DailyPicksViewController(
            favoritesStore: favoritesStore,
            collectionsStore: collectionsStore
        )
        let navigation = UINavigationController(rootViewController: controller)
        navigation.modalPresentationStyle = .pageSheet
        present(navigation, animated: true)
    }

    /// 随机一张：从候选池里挑一张直接进入详情，连续两次不会挑到同一张。
    @objc private func presentSurprise() {
        guard !isSelecting else { return }

        let pool = surprisePool()
        guard let photo = SurprisePicker.pick(from: pool, excluding: lastSurpriseID) else {
            toast.show(localized("photos.surprise.empty"), in: view)
            return
        }

        lastSurpriseID = photo.id
        UIImpactFeedbackGenerator(style: .light).impactOccurred()
        navigationController?.pushViewController(
            PhotoDetailViewController(
                photo: photo,
                favoritesStore: favoritesStore,
                collectionsStore: collectionsStore,
                contextPhotos: pool
            ),
            animated: true
        )
    }

    /// 候选池：作者目录已加载时覆盖全站图片，否则退回图库已加载的图片。
    private func surprisePool() -> [Photo] {
        let catalog = AuthorCatalogStore.shared.allPhotos
        return catalog.isEmpty ? viewModel.photos : catalog
    }

    @objc private func handleRefresh() {
        // 选择模式下不响应下拉刷新，避免列表整体换掉打断多选。
        guard !isSelecting else {
            refreshControl.endRefreshing()
            return
        }

        Task { [weak self] in
            await self?.viewModel.refresh()
        }
    }

    @objc private func handleRetryLoadMore() {
        viewModel.retryLoadMore()
    }
}

extension PhotoListViewController: UICollectionViewDataSource {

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
        cell.configure(
            with: viewModel.photos[indexPath.item],
            isFavorite: favoritesStore.isFavorite(viewModel.photos[indexPath.item].id)
        )
        cell.setSelecting(
            isSelecting,
            selected: selectedIDs.contains(viewModel.photos[indexPath.item].id)
        )
        cell.onFavoriteTapped = { [weak self] photo in
            self?.toggleFavorite(photo)
        }
        return cell
    }
}

extension PhotoListViewController: UICollectionViewDelegate {

    func collectionView(_ collectionView: UICollectionView, didSelectItemAt indexPath: IndexPath) {
        collectionView.deselectItem(at: indexPath, animated: true)
        guard viewModel.photos.indices.contains(indexPath.item) else { return }
        let photo = viewModel.photos[indexPath.item]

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
                contextPhotos: viewModel.photos
            ),
            animated: true
        )
    }

    private func toggleSelection(of photo: Photo) {
        if selectedIDs.contains(photo.id) {
            selectedIDs.remove(photo.id)
        } else {
            selectedIDs.insert(photo.id)
        }
        UISelectionFeedbackGenerator().selectionChanged()

        if let index = viewModel.photos.firstIndex(where: { $0.id == photo.id }) {
            collectionView.reloadItems(at: [IndexPath(item: index, section: 0)])
        }
        updateSelectionControls()
    }

    /// 长按网格快捷操作：收藏 / 取消收藏，或直接加入收藏夹。
    func collectionView(
        _ collectionView: UICollectionView,
        contextMenuConfigurationForItemAt indexPath: IndexPath,
        point: CGPoint
    ) -> UIContextMenuConfiguration? {
        // 选择模式下长按不弹快捷菜单，避免与勾选操作冲突。
        guard !isSelecting, viewModel.photos.indices.contains(indexPath.item) else { return nil }
        let photo = viewModel.photos[indexPath.item]

        return UIContextMenuConfiguration(identifier: nil, previewProvider: nil) { [weak self] _ in
            guard let self else { return nil }

            let isFavorite = self.favoritesStore.isFavorite(photo.id)
            let favorite = UIAction(
                title: localized(isFavorite ? "common.unfavorite" : "common.favorite"),
                image: UIImage(systemName: isFavorite ? "heart.slash" : "heart")
            ) { _ in
                self.toggleFavorite(photo)
            }

            let selectSameAuthor = UIAction(
                title: localized("photos.selectSameAuthor"),
                image: UIImage(systemName: "person.2")
            ) { _ in
                self.selectSameAuthor(as: photo)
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

            return UIMenu(children: [favorite, selectSameAuthor, addToCollection, save, share, copyLink])
        }
    }

    func collectionView(
        _ collectionView: UICollectionView,
        willDisplay cell: UICollectionViewCell,
        forItemAt indexPath: IndexPath
    ) {
        viewModel.loadMoreIfNeeded(at: indexPath.item)
    }
}
