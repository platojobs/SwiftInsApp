import Combine
import SnapKit
import UIKit

/// 收藏页：展示本地保存的图片，支持取消收藏、进入详情以及多选批量删除。
final class FavoritesViewController: BaseViewController {

    private let store: any FavoritesStoring
    private let collectionsStore: any CollectionsStoring
    private var cancellables = Set<AnyCancellable>()
    /// 存储中的全部收藏，顺序为最近收藏在前。
    private var allPhotos: [Photo] = []
    /// 经过搜索与排序后实际展示的收藏。
    private var photos: [Photo] = []
    /// 是否按作者分组展示；分组后每个作者一个分区。
    private var isGroupedByAuthor = false
    /// 当前展示的分区：未分组时只有一个不带标题的分区。
    private var sections: [FavoritesAuthorSection] = []
    private var keyword = ""
    private var sortOrder: FavoritesSortOrder = .recent

    private var isSelecting = false
    private var selectedIDs: Set<String> = []
    private let searchController = UISearchController(searchResultsController: nil)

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
    private let saveButton = UIButton(type: .system)
    private let shareButton = UIButton(type: .system)
    private let deleteButton = UIButton(type: .system)
    private let feedbackLabel = UILabel()
    private let toast = FeedbackToast()
    private var feedbackHideWorkItem: DispatchWorkItem?
    private let exporter: FavoritesBatchExporter
    private lazy var sharer = BatchPhotoSharer(exporter: exporter)
    /// 批量保存队列：驱动进度条、取消与失败重试。
    private lazy var saveQueue = BatchSaveQueue(exporter: exporter)
    private let saveBanner = BatchSaveBannerView()
    private var isSaving = false
    private var isSharing = false
    /// 保存或分享进行中时，禁掉其余选择模式操作，避免重复点击。
    private var isBusy: Bool { isSaving || isSharing }
    private lazy var collectionsButton = UIBarButtonItem(
        image: UIImage(systemName: "folder"),
        style: .plain,
        target: self,
        action: #selector(openCollections)
    )
    private lazy var addToCollectionButton = UIBarButtonItem(
        image: UIImage(systemName: "folder.badge.plus"),
        style: .plain,
        target: self,
        action: #selector(addSelectedToCollection)
    )
    private let sortButton = UIBarButtonItem(
        image: UIImage(systemName: "arrow.up.arrow.down"),
        style: .plain,
        target: nil,
        action: nil
    )
    private let filterButton = UIBarButtonItem(
        image: UIImage(systemName: "line.3.horizontal.decrease.circle"),
        style: .plain,
        target: nil,
        action: nil
    )
    /// 当前生效的收藏夹筛选；nil 表示看全部收藏。
    private var filterCollectionID: String?
    private var filterCollections: [PhotoCollection] = []
    private lazy var densityMenu = GridDensityMenuController { [weak self] density in
        self?.applyGridDensity(density)
    }

    init(
        store: any FavoritesStoring = FavoritesStore.shared,
        collectionsStore: any CollectionsStoring = CollectionsStore.shared,
        exportService: any PhotoExporting = PhotoExportService()
    ) {
        self.store = store
        self.collectionsStore = collectionsStore
        self.exporter = FavoritesBatchExporter(exportService: exportService)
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
        setupSearch()
        setupViews()
        setupSelectionBar()
        bindStore()
        bindCollections()
        bindSaveQueue()
        allPhotos = store.favorites
        reloadVisiblePhotos()
    }

    private func setupNavigation() {
        selectButton.accessibilityIdentifier = "selectFavorites"
        cancelButton.accessibilityIdentifier = "cancelSelection"
        collectionsButton.accessibilityIdentifier = "openCollections"
        collectionsButton.accessibilityLabel = localized("collections.title")
        addToCollectionButton.accessibilityIdentifier = "addSelectedToCollection"
        addToCollectionButton.accessibilityLabel = localized("collections.addPhoto")
        sortButton.accessibilityIdentifier = "sortFavorites"
        sortButton.accessibilityLabel = localized("favorites.sort.title")
        filterButton.accessibilityIdentifier = "filterFavorites"
        filterButton.accessibilityLabel = localized("favorites.filter.title")
        updateSortMenu()
        updateFilterMenu()
        updateNavigationItems()
    }

    private func setupSearch() {
        searchController.searchResultsUpdater = self
        searchController.obscuresBackgroundDuringPresentation = false
        searchController.searchBar.placeholder = localized("favorites.search.placeholder")
        searchController.searchBar.autocapitalizationType = .none
        searchController.searchBar.autocorrectionType = .no
        searchController.searchBar.searchTextField.returnKeyType = .search
        navigationItem.hidesSearchBarWhenScrolling = false
        definesPresentationContext = true
    }

    private func updateSortMenu() {
        let sortActions = FavoritesSortOrder.allCases.map { order in
            UIAction(
                title: localized(order.titleKey),
                state: order == sortOrder ? .on : .off
            ) { [weak self] _ in
                self?.applySortOrder(order)
            }
        }

        let groupAction = UIAction(
            title: localized("favorites.group.toggle"),
            image: UIImage(systemName: "person.2"),
            state: isGroupedByAuthor ? .on : .off
        ) { [weak self] _ in
            self?.toggleGrouping()
        }

        sortButton.menu = UIMenu(
            title: localized("favorites.sort.title"),
            children: sortActions + [UIMenu(options: .displayInline, children: [groupAction])]
        )
    }

    /// 切换按作者分组：同步换掉网格布局（分区标题只在分组时显示）。
    private func toggleGrouping() {
        isGroupedByAuthor.toggle()
        updateSortMenu()
        collectionView.setCollectionViewLayout(currentGridLayout(), animated: false)
        reloadVisiblePhotos()
    }

    private func applySortOrder(_ order: FavoritesSortOrder) {
        guard order != sortOrder else { return }
        sortOrder = order
        updateSortMenu()
        reloadVisiblePhotos()
    }

    private func bindCollections() {
        collectionsStore.collectionsPublisher
            .receive(on: RunLoop.main)
            .sink { [weak self] collections in
                guard let self else { return }
                self.filterCollections = collections
                // 正在筛选的收藏夹被删除时自动退回「全部收藏」。
                if let id = self.filterCollectionID,
                   !collections.contains(where: { $0.id == id }) {
                    self.filterCollectionID = nil
                }
                self.updateFilterMenu()
                self.updateFilterPrompt()
                self.reloadVisiblePhotos()
            }
            .store(in: &cancellables)
    }

    /// 筛选菜单：全部收藏 + 每个收藏夹（带数量），当前生效项打勾。
    private func updateFilterMenu() {
        let allAction = UIAction(
            title: localized("favorites.filter.all", allPhotos.count),
            state: filterCollectionID == nil ? .on : .off
        ) { [weak self] _ in
            self?.applyFilterCollection(nil)
        }

        let collectionActions = filterCollections.map { collection in
            UIAction(
                title: localized("favorites.filter.item", collection.name, collection.photos.count),
                state: collection.id == filterCollectionID ? .on : .off
            ) { [weak self] _ in
                self?.applyFilterCollection(collection.id)
            }
        }

        var children: [UIMenuElement] = [allAction]
        if !collectionActions.isEmpty {
            children.append(UIMenu(options: .displayInline, children: collectionActions))
        }

        filterButton.menu = UIMenu(
            title: localized("favorites.filter.title"),
            children: children
        )
        filterButton.image = UIImage(
            systemName: filterCollectionID == nil
                ? "line.3.horizontal.decrease.circle"
                : "line.3.horizontal.decrease.circle.fill"
        )
    }

    private func applyFilterCollection(_ collectionID: String?) {
        guard collectionID != filterCollectionID else { return }
        filterCollectionID = collectionID
        selectedIDs.removeAll()
        updateFilterMenu()
        updateFilterPrompt()
        reloadVisiblePhotos()
    }

    /// 筛选生效时在标题下方显示当前收藏夹名，避免忘记自己正在看子集。
    private func updateFilterPrompt() {
        guard
            let id = filterCollectionID,
            let collection = filterCollections.first(where: { $0.id == id })
        else {
            navigationItem.prompt = nil
            return
        }
        navigationItem.prompt = localized("favorites.filter.prompt", collection.name)
    }

    /// 按当前筛选与搜索条件算出应该展示的收藏。
    private func filteredPhotos() -> [Photo] {
        var base = allPhotos
        if
            let id = filterCollectionID,
            let collection = filterCollections.first(where: { $0.id == id })
        {
            let ids = Set(collection.photos.map(\.id))
            base = base.filter { ids.contains($0.id) }
        }
        return FavoritesQuery.sort(FavoritesQuery.filter(base, keyword: keyword), by: sortOrder)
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

        saveButton.setTitle(localized("common.saveSelected"), for: .normal)
        saveButton.titleLabel?.font = .appFont(
            size: 15,
            weight: .semibold,
            textStyle: .body,
            maximumPointSize: 20
        )
        saveButton.titleLabel?.adjustsFontForContentSizeCategory = true
        saveButton.setTitleColor(AppTheme.accent, for: .normal)
        saveButton.setTitleColor(.systemGray3, for: .disabled)
        saveButton.accessibilityIdentifier = "saveSelected"
        saveButton.addTarget(self, action: #selector(saveSelected), for: .touchUpInside)

        shareButton.setTitle(localized("common.shareSelected"), for: .normal)
        shareButton.titleLabel?.font = .appFont(
            size: 15,
            weight: .semibold,
            textStyle: .body,
            maximumPointSize: 20
        )
        shareButton.titleLabel?.adjustsFontForContentSizeCategory = true
        shareButton.setTitleColor(AppTheme.accent, for: .normal)
        shareButton.setTitleColor(.systemGray3, for: .disabled)
        shareButton.accessibilityIdentifier = "shareSelected"
        shareButton.addTarget(self, action: #selector(shareSelected), for: .touchUpInside)

        selectionBar.addSubview(selectAllButton)
        selectionBar.addSubview(saveButton)
        selectionBar.addSubview(shareButton)
        selectionBar.addSubview(deleteButton)
        view.addSubview(selectionBar)

        let actionStack = UIStackView(arrangedSubviews: [saveButton, shareButton, deleteButton])
        actionStack.axis = .horizontal
        actionStack.alignment = .center
        actionStack.spacing = 20
        selectionBar.addSubview(actionStack)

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
    }

    private func setupViews() {
        collectionView.backgroundColor = .clear
        collectionView.alwaysBounceVertical = true
        collectionView.dataSource = self
        collectionView.delegate = self
        collectionView.register(PhotoCell.self, forCellWithReuseIdentifier: PhotoCell.reuseIdentifier)
        collectionView.register(
            FavoritesSectionHeaderView.self,
            forSupplementaryViewOfKind: UICollectionView.elementKindSectionHeader,
            withReuseIdentifier: FavoritesSectionHeaderView.reuseIdentifier
        )

        view.addSubview(collectionView)
        view.addSubview(overlayView)

        feedbackLabel.font = .appFont(
            size: 13,
            weight: .medium,
            textStyle: .footnote,
            maximumPointSize: 18
        )
        feedbackLabel.adjustsFontForContentSizeCategory = true
        feedbackLabel.textColor = .systemGreen
        feedbackLabel.textAlignment = .center
        feedbackLabel.numberOfLines = 0
        feedbackLabel.layer.shadowColor = UIColor.black.cgColor
        feedbackLabel.layer.shadowOpacity = 0.2
        feedbackLabel.layer.shadowRadius = 3
        feedbackLabel.layer.shadowOffset = CGSize(width: 0, height: 1)
        feedbackLabel.accessibilityIdentifier = "favorites.feedback"
        feedbackLabel.isHidden = true
        view.addSubview(feedbackLabel)

        feedbackLabel.snp.makeConstraints { make in
            make.centerX.equalToSuperview()
            make.bottom.equalTo(view.safeAreaLayoutGuide).offset(-84)
            make.leading.greaterThanOrEqualTo(view.safeAreaLayoutGuide).offset(20)
            make.trailing.lessThanOrEqualTo(view.safeAreaLayoutGuide).offset(-20)
        }

        view.addSubview(saveBanner)
        saveBanner.snp.makeConstraints { make in
            make.centerX.equalToSuperview()
            make.bottom.equalTo(view.safeAreaLayoutGuide).offset(-72)
            make.leading.greaterThanOrEqualTo(view.safeAreaLayoutGuide).offset(20)
            make.trailing.lessThanOrEqualTo(view.safeAreaLayoutGuide).offset(-20)
        }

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
                self?.allPhotos = photos
                self?.reloadVisiblePhotos()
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

    private func reloadVisiblePhotos() {
        photos = filteredPhotos()
        sections = isGroupedByAuthor
            ? FavoritesGrouping.sections(
                for: photos,
                unknownAuthor: localized("favorites.group.unknown")
            )
            : [FavoritesAuthorSection(author: "", photos: photos)]

        if allPhotos.isEmpty && isSelecting {
            isSelecting = false
        }
        selectedIDs.formIntersection(Set(photos.map(\.id)))

        collectionView.reloadData()
        updateFilterMenu()
        updateNavigationItems()
        updateSelectionControls()
        updateSelectionBar()

        if allPhotos.isEmpty {
            overlayView.showEmpty(
                title: localized("favorites.empty.title"),
                message: localized("favorites.empty.message"),
                icon: "heart",
                actionTitle: localized("common.goToGallery"),
                onAction: { [weak self] in
                    self?.tabBarController?.selectTab(titleKey: "tab.gallery")
                }
            )
        } else if photos.isEmpty {
            if filterCollectionID != nil && keyword.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                overlayView.showEmpty(
                    title: localized("favorites.filter.empty.title"),
                    message: localized("favorites.filter.empty.message"),
                    icon: "folder",
                    actionTitle: localized("favorites.filter.clear"),
                    onAction: { [weak self] in
                        self?.applyFilterCollection(nil)
                    }
                )
            } else {
                overlayView.showEmpty(
                    title: localized("favorites.search.empty.title"),
                    message: localized("favorites.search.empty.message"),
                    icon: "magnifyingglass"
                )
            }
        } else {
            overlayView.hide()
        }
    }

    private func updateNavigationItems() {
        if isSelecting {
            navigationItem.leftBarButtonItem = photos.isEmpty ? nil : addToCollectionButton
        } else {
            navigationItem.leftBarButtonItem = collectionsButton
        }

        let showsSearch = !isSelecting && !allPhotos.isEmpty
        if showsSearch {
            if navigationItem.searchController !== searchController {
                navigationItem.searchController = searchController
            }
        } else if navigationItem.searchController != nil {
            navigationItem.searchController = nil
        }

        if isSelecting {
            navigationItem.rightBarButtonItems = [cancelButton]
        } else if allPhotos.isEmpty {
            navigationItem.rightBarButtonItems = [densityMenu.item]
        } else if filterCollections.isEmpty {
            navigationItem.rightBarButtonItems = [densityMenu.item, sortButton, selectButton]
        } else {
            navigationItem.rightBarButtonItems = [
                densityMenu.item,
                filterButton,
                sortButton,
                selectButton
            ]
        }
    }

    private func applyGridDensity(_ density: PhotoGridDensity) {
        collectionView.setCollectionViewLayout(
            PhotoGridLayout.make(
                columns: density.columns,
                showsSectionHeader: isGroupedByAuthor
            ),
            animated: false
        )
    }

    /// 当前生效的网格布局：列数跟随网格密度，分区标题只在按作者分组时显示。
    private func currentGridLayout() -> UICollectionViewLayout {
        PhotoGridLayout.make(
            columns: GridDensityStore.shared.density.columns,
            showsSectionHeader: isGroupedByAuthor
        )
    }

    private func updateSelectionControls() {
        let isAllSelected = !photos.isEmpty && selectedIDs.count == photos.count
        selectAllButton.setTitle(
            localized(isAllSelected ? "common.deselectAll" : "common.selectAll"),
            for: .normal
        )
        selectAllButton.isEnabled = !isBusy
        deleteButton.setTitle(
            selectedIDs.isEmpty
                ? localized("common.delete")
                : localized("common.deleteCount", selectedIDs.count),
            for: .normal
        )
        saveButton.setTitle(
            localized(isSaving ? "common.savingSelected" : "common.saveSelected"),
            for: .normal
        )
        saveButton.isEnabled = !selectedIDs.isEmpty && !isBusy
        shareButton.isEnabled = !selectedIDs.isEmpty && !isBusy
        deleteButton.isEnabled = !selectedIDs.isEmpty && !isBusy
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

        if isSelecting {
            searchController.isActive = false
            searchController.searchBar.text = ""
            keyword = ""
        }

        reloadVisiblePhotos()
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

    /// 从长按菜单进入选择模式，并选中当前列表里与这张图片同作者的全部收藏。
    private func selectSameAuthor(as photo: Photo) {
        let ids = SameAuthorSelection.ids(sharingAuthorOf: photo, in: photos)
        guard !ids.isEmpty else { return }

        if !isSelecting {
            toggleSelectionMode()
        }
        selectedIDs = ids
        collectionView.reloadData()
        updateSelectionControls()
        showFeedback(localized("photos.selectSameAuthor.result", ids.count))
    }

    @objc private func saveSelected() {
        guard !isBusy, !selectedIDs.isEmpty else { return }
        let selectedPhotos = photos.filter { selectedIDs.contains($0.id) }
        guard !selectedPhotos.isEmpty else { return }

        UIImpactFeedbackGenerator(style: .light).impactOccurred()
        saveQueue.start(photos: selectedPhotos)
    }

    @objc private func shareSelected() {
        guard !isBusy, !selectedIDs.isEmpty else { return }
        let selectedPhotos = photos.filter { selectedIDs.contains($0.id) }
        guard !selectedPhotos.isEmpty else { return }

        isSharing = true
        updateSelectionControls()
        showFeedback(localized("common.preparingShare"))

        sharer.share(
            photos: selectedPhotos,
            from: self,
            progress: { [weak self] completed, total in
                self?.showFeedback(localized("common.shareProgress", completed, total))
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
                    self.showFeedback(
                        localized(
                            "common.shareResultPartial",
                            selectedPhotos.count - failedCount,
                            failedCount
                        )
                    )
                }
            }
        )
    }

    /// 单张取消收藏：保留快照，允许在提示条上撤销误触。
    private func removeFavorite(_ photo: Photo) {
        let snapshot = store.favorites
        store.remove(photo.id)
        toast.show(
            localized("favorites.removed"),
            in: view,
            actionTitle: localized("common.undo"),
            duration: 4
        ) { [weak self] in
            self?.store.restore(snapshot)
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

    @objc private func deleteSelected() {
        guard !selectedIDs.isEmpty else { return }
        UIImpactFeedbackGenerator(style: .medium).impactOccurred()
        let ids = selectedIDs
        let snapshot = store.favorites
        selectedIDs.removeAll()
        store.remove(ids: ids)

        toast.show(
            localized("common.deletedCount", ids.count),
            in: view,
            actionTitle: localized("common.undo"),
            duration: 5
        ) { [weak self] in
            self?.store.restore(snapshot)
        }
    }

    private func toggleSelection(of photo: Photo) {
        if selectedIDs.contains(photo.id) {
            selectedIDs.remove(photo.id)
        } else {
            selectedIDs.insert(photo.id)
        }
        UISelectionFeedbackGenerator().selectionChanged()

        if let indexPath = indexPath(for: photo) {
            collectionView.reloadItems(at: [indexPath])
        }
        updateSelectionControls()
    }

    /// 图片在分组后的网格里的位置。
    private func indexPath(for photo: Photo) -> IndexPath? {
        for (sectionIndex, section) in sections.enumerated() {
            if let item = section.photos.firstIndex(where: { $0.id == photo.id }) {
                return IndexPath(item: item, section: sectionIndex)
            }
        }
        return nil
    }

    @objc private func openCollections() {
        navigationController?.pushViewController(
            CollectionsViewController(store: collectionsStore, favoritesStore: store),
            animated: true
        )
    }

    private func presentAddToCollection(for photo: Photo) {
        CollectionPicker.present(
            from: self,
            photo: photo,
            store: collectionsStore
        ) { [weak self] collection in
            self?.showFeedback(localized("collections.added", collection.name))
        }
    }

    /// 选择模式下把选中的多张图片一次性加入同一个收藏夹。
    @objc private func addSelectedToCollection() {
        let selectedPhotos = photos.filter { selectedIDs.contains($0.id) }
        guard !selectedPhotos.isEmpty else { return }

        CollectionPicker.present(
            from: self,
            photos: selectedPhotos,
            store: collectionsStore
        ) { [weak self] collection in
            guard let self else { return }
            self.selectedIDs.removeAll()
            self.collectionView.reloadData()
            self.updateSelectionControls()
            self.showFeedback(
                localized("collections.addedCount", selectedPhotos.count, collection.name)
            )
        }
    }

    private func showFeedback(_ text: String) {
        feedbackLabel.text = text
        feedbackLabel.isHidden = false

        feedbackHideWorkItem?.cancel()
        let workItem = DispatchWorkItem { [weak self] in
            self?.feedbackLabel.isHidden = true
        }
        feedbackHideWorkItem = workItem
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.8, execute: workItem)
    }
}

extension FavoritesViewController: UISearchResultsUpdating {

    func updateSearchResults(for searchController: UISearchController) {
        let newKeyword = searchController.searchBar.text ?? ""
        guard newKeyword != keyword else { return }
        keyword = newKeyword
        reloadVisiblePhotos()
    }
}

extension FavoritesViewController: UICollectionViewDataSource {

    func numberOfSections(in collectionView: UICollectionView) -> Int {
        sections.count
    }

    func collectionView(_ collectionView: UICollectionView, numberOfItemsInSection section: Int) -> Int {
        sections[section].photos.count
    }

    func collectionView(
        _ collectionView: UICollectionView,
        viewForSupplementaryElementOfKind kind: String,
        at indexPath: IndexPath
    ) -> UICollectionReusableView {
        guard
            kind == UICollectionView.elementKindSectionHeader,
            isGroupedByAuthor,
            sections.indices.contains(indexPath.section),
            let header = collectionView.dequeueReusableSupplementaryView(
                ofKind: kind,
                withReuseIdentifier: FavoritesSectionHeaderView.reuseIdentifier,
                for: indexPath
            ) as? FavoritesSectionHeaderView
        else {
            return UICollectionReusableView()
        }

        let section = sections[indexPath.section]
        header.configure(
            title: localized("favorites.group.header", section.author, section.photos.count)
        )
        return header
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

        let photo = photo(at: indexPath)
        cell.configure(with: photo, isFavorite: true)
        cell.setSelecting(isSelecting, selected: selectedIDs.contains(photo.id))
        cell.onFavoriteTapped = { [weak self] photo in
            UIImpactFeedbackGenerator(style: .light).impactOccurred()
            self?.removeFavorite(photo)
        }
        return cell
    }

    private func photo(at indexPath: IndexPath) -> Photo {
        sections[indexPath.section].photos[indexPath.item]
    }
}

extension FavoritesViewController: UICollectionViewDelegate {

    func collectionView(_ collectionView: UICollectionView, didSelectItemAt indexPath: IndexPath) {
        collectionView.deselectItem(at: indexPath, animated: false)
        let photo = photo(at: indexPath)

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

        let photo = photo(at: indexPath)
        return UIContextMenuConfiguration(identifier: nil, previewProvider: nil) { [weak self] _ in
            let selectSameAuthor = UIAction(
                title: localized("photos.selectSameAuthor"),
                image: UIImage(systemName: "person.2")
            ) { _ in
                self?.selectSameAuthor(as: photo)
            }

            let addToCollection = UIAction(
                title: localized("collections.addPhoto"),
                image: UIImage(systemName: "folder.badge.plus")
            ) { _ in
                self?.presentAddToCollection(for: photo)
            }

            let remove = UIAction(
                title: localized("common.unfavorite"),
                image: UIImage(systemName: "heart.slash"),
                attributes: .destructive
            ) { _ in
                self?.removeFavorite(photo)
            }
            return UIMenu(children: [selectSameAuthor, addToCollection, remove])
        }
    }
}

/// 按作者分组时的分区标题：作者名 + 该组图片数。
private final class FavoritesSectionHeaderView: UICollectionReusableView {

    static let reuseIdentifier = "FavoritesSectionHeaderView"

    private let titleLabel = UILabel()

    override init(frame: CGRect) {
        super.init(frame: frame)

        titleLabel.font = .appFont(
            size: 17,
            weight: .semibold,
            textStyle: .headline,
            maximumPointSize: 22
        )
        titleLabel.adjustsFontForContentSizeCategory = true
        titleLabel.textColor = AppTheme.primaryText
        titleLabel.accessibilityIdentifier = "favorites.sectionHeader"

        addSubview(titleLabel)
        titleLabel.snp.makeConstraints { make in
            make.leading.equalToSuperview().offset(16)
            make.trailing.lessThanOrEqualToSuperview().offset(-16)
            make.centerY.equalToSuperview()
        }
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    func configure(title: String) {
        titleLabel.text = title
    }
}
