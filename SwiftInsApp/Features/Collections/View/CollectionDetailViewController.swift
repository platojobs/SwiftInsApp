import Combine
import SnapKit
import UIKit

/// 收藏夹详情：展示收藏夹内的图片，可移除图片、重命名或删除收藏夹；
/// 选择模式下可全选并批量保存到相册或批量移出收藏夹。
final class CollectionDetailViewController: BaseViewController {

    private let collectionID: String
    private let store: any CollectionsStoring
    private let favoritesStore: any FavoritesStoring
    private let exporter: FavoritesBatchExporter
    private lazy var sharer = BatchPhotoSharer(exporter: exporter)
    /// 批量保存队列：驱动进度条、取消与失败重试。
    private lazy var saveQueue = BatchSaveQueue(exporter: exporter)
    private let saveBanner = BatchSaveBannerView()
    private var cancellables = Set<AnyCancellable>()
    private var collection: PhotoCollection?
    /// 是否按作者分组展示；分组后每个作者一个分区。
    private var isGroupedByAuthor = false
    /// 当前展示的分区：未分组时只有一个不带标题的分区。
    private var sections: [FavoritesAuthorSection] = []

    private var isSelecting = false
    /// 拖动排序模式：只调整顺序，不进入多选，长按即可拖动。
    private var isReordering = false
    private var selectedIDs: Set<String> = []
    private var isSaving = false
    private var isSharing = false
    /// 保存或分享进行中时，禁掉其余选择模式操作，避免重复点击。
    private var isBusy: Bool { isSaving || isSharing }
    private var keyword = ""
    private var sortOrder: FavoritesSortOrder = .recent
    private let searchController = UISearchController(searchResultsController: nil)

    private let collectionView = UICollectionView(
        frame: .zero,
        collectionViewLayout: PhotoGridLayout.make()
    )
    private let overlayView = StateOverlayView()
    private lazy var densityMenu = GridDensityMenuController { [weak self] density in
        self?.applyGridDensity(density)
    }

    private let selectionBar = UIView()
    private let selectAllButton = UIButton(type: .system)
    private let saveButton = UIButton(type: .system)
    private let shareButton = UIButton(type: .system)
    private let removeButton = UIButton(type: .system)
    private let feedbackLabel = UILabel()
    private let toast = FeedbackToast()
    private let sortButton = UIBarButtonItem(
        image: UIImage(systemName: "arrow.up.arrow.down"),
        style: .plain,
        target: nil,
        action: nil
    )
    private var feedbackHideWorkItem: DispatchWorkItem?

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
    private lazy var moveButton = UIBarButtonItem(
        title: localized("collections.move"),
        style: .plain,
        target: self,
        action: #selector(moveSelected)
    )
    private lazy var manageItem = UIBarButtonItem(
        image: UIImage(systemName: "ellipsis.circle"),
        style: .plain,
        target: nil,
        action: nil
    )
    private lazy var reorderDoneButton = UIBarButtonItem(
        title: localized("collections.reorder.done"),
        style: .done,
        target: self,
        action: #selector(toggleReordering)
    )

    private var photos: [Photo] { collection?.photos ?? [] }

    /// 经过搜索与排序后实际展示的图片。
    private var visiblePhotos: [Photo] {
        FavoritesQuery.sort(FavoritesQuery.filter(photos, keyword: keyword), by: sortOrder)
    }

    /// 「调整顺序」模式下才允许拖动，且要求当前是「最近加入」排序、没有搜索关键字、未按作者分组。
    private var canReorderPhotos: Bool {
        isReordering
            && !isSelecting
            && !isGroupedByAuthor
            && sortOrder == .recent
            && keyword.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    /// 是否值得提供「调整顺序」入口：至少两张图片，且当前展示顺序与存储顺序一致。
    private var canStartReordering: Bool {
        !isSelecting
            && !isGroupedByAuthor
            && sortOrder == .recent
            && keyword.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            && photos.count > 1
    }

    init(
        collectionID: String,
        store: any CollectionsStoring = CollectionsStore.shared,
        favoritesStore: any FavoritesStoring = FavoritesStore.shared,
        exportService: any PhotoExporting = PhotoExportService()
    ) {
        self.collectionID = collectionID
        self.store = store
        self.favoritesStore = favoritesStore
        self.exporter = FavoritesBatchExporter(exportService: exportService)
        super.init(nibName: nil, bundle: nil)
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        setupSearch()
        setupViews()
        setupSelectionBar()
        setupNavigation()
        bindStore()
        bindFavorites()
        bindSaveQueue()
        render()
    }

    private func setupSearch() {
        searchController.searchResultsUpdater = self
        searchController.obscuresBackgroundDuringPresentation = false
        searchController.searchBar.placeholder = localized("collections.search.placeholder")
        searchController.searchBar.autocapitalizationType = .none
        searchController.searchBar.autocorrectionType = .no
        searchController.searchBar.searchTextField.returnKeyType = .search
        navigationItem.hidesSearchBarWhenScrolling = false
        definesPresentationContext = true
    }

    private func setupNavigation() {
        manageItem.accessibilityLabel = localized("collections.manage")
        selectButton.accessibilityIdentifier = "selectCollectionPhotos"
        cancelButton.accessibilityIdentifier = "cancelCollectionSelection"
        moveButton.accessibilityIdentifier = "moveSelectedCollection"
        sortButton.accessibilityIdentifier = "sortCollection"
        sortButton.accessibilityLabel = localized("collections.sort.title")
        updateSortMenu()
        updateNavigationItems()
    }

    private func updateSortMenu() {
        let sortActions = FavoritesSortOrder.allCases.map { order in
            UIAction(
                title: localized(
                    order == .recent ? "collections.sort.recent" : "collections.sort.author"
                ),
                state: order == sortOrder ? .on : .off
            ) { [weak self] _ in
                guard let self, order != self.sortOrder else { return }
                self.sortOrder = order
                self.updateSortMenu()
                self.render()
            }
        }

        let groupAction = UIAction(
            title: localized("collections.group.toggle"),
            image: UIImage(systemName: "person.2"),
            state: isGroupedByAuthor ? .on : .off
        ) { [weak self] _ in
            self?.toggleGrouping()
        }

        sortButton.menu = UIMenu(
            title: localized("collections.sort.title"),
            children: sortActions + [UIMenu(options: .displayInline, children: [groupAction])]
        )
    }

    /// 切换按作者分组：同步换掉网格布局（分区标题只在分组时显示），并退出拖动排序。
    private func toggleGrouping() {
        isGroupedByAuthor.toggle()
        if isGroupedByAuthor {
            isReordering = false
        }
        updateSortMenu()
        collectionView.setCollectionViewLayout(currentGridLayout(), animated: false)
        render()
    }

    private func updateNavigationItems() {
        updateManageMenu()

        let showsSearch = !isSelecting && !isReordering && !photos.isEmpty
        if showsSearch {
            if navigationItem.searchController !== searchController {
                navigationItem.searchController = searchController
            }
        } else if navigationItem.searchController != nil {
            navigationItem.searchController = nil
        }

        if isReordering {
            navigationItem.leftBarButtonItem = nil
            navigationItem.rightBarButtonItems = [reorderDoneButton]
        } else if isSelecting {
            navigationItem.leftBarButtonItem = moveButton
            navigationItem.rightBarButtonItems = [cancelButton]
        } else {
            navigationItem.leftBarButtonItem = nil
            if photos.isEmpty {
                navigationItem.rightBarButtonItems = [densityMenu.item, manageItem]
            } else {
                navigationItem.rightBarButtonItems = [
                    densityMenu.item,
                    sortButton,
                    selectButton,
                    manageItem
                ]
            }
        }
    }

    /// 管理菜单：补图、重命名、删除，图片足够多且顺序有效时提供「调整顺序」。
    private func updateManageMenu() {
        var actions: [UIAction] = [
            UIAction(
                title: localized("collections.picker.menu"),
                image: UIImage(systemName: "plus")
            ) { [weak self] _ in
                self?.presentFavoritePicker()
            }
        ]

        if canStartReordering {
            actions.append(
                UIAction(
                    title: localized("collections.reorder"),
                    image: UIImage(systemName: "arrow.up.arrow.down")
                ) { [weak self] _ in
                    self?.toggleReordering()
                }
            )
        }

        actions.append(
            UIAction(
                title: localized("collections.rename"),
                image: UIImage(systemName: "pencil")
            ) { [weak self] _ in
                self?.presentRename()
            }
        )
        actions.append(
            UIAction(
                title: localized("collections.delete"),
                image: UIImage(systemName: "trash"),
                attributes: .destructive
            ) { [weak self] _ in
                self?.presentDelete()
            }
        )

        manageItem.menu = UIMenu(children: actions)
    }

    /// 进入 / 退出拖动排序：进入时清掉搜索关键字，保证展示顺序就是收藏夹内的存储顺序。
    @objc private func toggleReordering() {
        isReordering.toggle()

        if isReordering {
            searchController.isActive = false
            searchController.searchBar.text = ""
            keyword = ""
            UIImpactFeedbackGenerator(style: .light).impactOccurred()
            toast.show(localized("collections.reorder.hint"), in: view, duration: 3)
        }

        render()
    }

    private func applyGridDensity(_ density: PhotoGridDensity) {
        collectionView.setCollectionViewLayout(
            PhotoGridLayout.make(columns: density.columns, showsSectionHeader: isGroupedByAuthor),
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

    private func setupViews() {
        collectionView.backgroundColor = .clear
        collectionView.alwaysBounceVertical = true
        collectionView.dataSource = self
        collectionView.delegate = self
        collectionView.dragDelegate = self
        collectionView.dropDelegate = self
        collectionView.accessibilityIdentifier = "collection.photos"
        collectionView.register(PhotoCell.self, forCellWithReuseIdentifier: PhotoCell.reuseIdentifier)
        collectionView.register(
            CollectionAuthorHeaderView.self,
            forSupplementaryViewOfKind: UICollectionView.elementKindSectionHeader,
            withReuseIdentifier: CollectionAuthorHeaderView.reuseIdentifier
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
        feedbackLabel.accessibilityIdentifier = "collection.feedback"
        feedbackLabel.isHidden = true
        view.addSubview(feedbackLabel)

        collectionView.snp.makeConstraints { make in
            make.edges.equalToSuperview()
        }

        overlayView.snp.makeConstraints { make in
            make.edges.equalToSuperview()
        }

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
    }

    private func setupSelectionBar() {
        selectionBar.backgroundColor = AppTheme.cardBackground
        selectionBar.isHidden = true

        let divider = UIView()
        divider.backgroundColor = AppTheme.separator
        selectionBar.addSubview(divider)

        [selectAllButton, saveButton, shareButton, removeButton].forEach { button in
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

        selectAllButton.accessibilityIdentifier = "selectAllCollection"
        selectAllButton.addTarget(self, action: #selector(toggleSelectAll), for: .touchUpInside)

        saveButton.accessibilityIdentifier = "saveSelectedCollection"
        saveButton.addTarget(self, action: #selector(saveSelected), for: .touchUpInside)

        shareButton.setTitle(localized("common.shareSelected"), for: .normal)
        shareButton.accessibilityIdentifier = "shareSelectedCollection"
        shareButton.addTarget(self, action: #selector(shareSelected), for: .touchUpInside)

        removeButton.setTitleColor(.systemRed, for: .normal)
        removeButton.accessibilityIdentifier = "removeSelectedCollection"
        removeButton.addTarget(self, action: #selector(removeSelected), for: .touchUpInside)

        let actionStack = UIStackView(arrangedSubviews: [saveButton, shareButton, removeButton])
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

    private func refreshVisibleFavoriteStates() {
        for indexPath in collectionView.indexPathsForVisibleItems {
            guard
                let photo = photo(at: indexPath),
                let cell = collectionView.cellForItem(at: indexPath) as? PhotoCell
            else { continue }
            cell.applyFavoriteState(favoritesStore.isFavorite(photo.id))
        }
    }

    /// 图片在分组后的网格里的位置；未分组时只有第 0 个分区。
    private func indexPath(for photo: Photo) -> IndexPath? {
        for (sectionIndex, section) in sections.enumerated() {
            if let item = section.photos.firstIndex(where: { $0.id == photo.id }) {
                return IndexPath(item: item, section: sectionIndex)
            }
        }
        return nil
    }

    private func photo(at indexPath: IndexPath) -> Photo? {
        guard
            sections.indices.contains(indexPath.section),
            sections[indexPath.section].photos.indices.contains(indexPath.item)
        else { return nil }
        return sections[indexPath.section].photos[indexPath.item]
    }

    private func render() {
        guard let collection else {
            title = localized("collections.title")
            collectionView.isHidden = true
            return
        }

        title = collection.name
        let shown = visiblePhotos
        sections = isGroupedByAuthor
            ? FavoritesGrouping.sections(
                for: shown,
                unknownAuthor: localized("collections.group.unknown")
            )
            : [FavoritesAuthorSection(author: "", photos: shown)]
        selectedIDs.formIntersection(Set(shown.map(\.id)))
        if collection.photos.isEmpty && isSelecting {
            isSelecting = false
        }

        collectionView.dragInteractionEnabled = canReorderPhotos
        collectionView.reloadData()
        updateNavigationItems()
        updateSelectionControls()
        updateSelectionBar()

        if collection.photos.isEmpty {
            collectionView.isHidden = true
            overlayView.showEmpty(
                title: localized("collections.detail.empty.title"),
                message: localized("collections.detail.empty.message"),
                icon: "folder"
            )
        } else if shown.isEmpty {
            collectionView.isHidden = true
            overlayView.showEmpty(
                title: localized("search.empty.title"),
                message: localized("search.empty.message"),
                icon: "magnifyingglass"
            )
        } else {
            collectionView.isHidden = false
            overlayView.hide()
        }
    }

    private func updateSelectionControls() {
        let shown = visiblePhotos
        let isAllSelected = !shown.isEmpty && selectedIDs.count == shown.count
        selectAllButton.setTitle(
            localized(isAllSelected ? "common.deselectAll" : "common.selectAll"),
            for: .normal
        )
        selectAllButton.isEnabled = !isBusy
        saveButton.setTitle(
            localized(isSaving ? "common.savingSelected" : "common.saveSelected"),
            for: .normal
        )
        removeButton.setTitle(
            selectedIDs.isEmpty
                ? localized("collections.removePhoto")
                : localized("collections.removeCount", selectedIDs.count),
            for: .normal
        )
        saveButton.isEnabled = !selectedIDs.isEmpty && !isBusy
        shareButton.isEnabled = !selectedIDs.isEmpty && !isBusy
        removeButton.isEnabled = !selectedIDs.isEmpty && !isBusy
        moveButton.isEnabled = !selectedIDs.isEmpty && !isBusy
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

        collectionView.reloadData()
        updateNavigationItems()
        updateSelectionControls()
        updateSelectionBar()
    }

    @objc private func toggleSelectAll() {
        let shown = visiblePhotos
        if selectedIDs.count == shown.count {
            selectedIDs.removeAll()
        } else {
            selectedIDs = Set(shown.map(\.id))
        }
        collectionView.reloadData()
        updateSelectionControls()
    }

    @objc private func removeSelected() {
        guard !selectedIDs.isEmpty else { return }
        UIImpactFeedbackGenerator(style: .medium).impactOccurred()
        let ids = selectedIDs
        let snapshot = photos
        selectedIDs.removeAll()
        store.remove(photoIDs: ids, from: collectionID)

        toast.show(
            localized("collections.removedCount", ids.count),
            in: view,
            actionTitle: localized("common.undo"),
            duration: 5
        ) { [weak self] in
            guard let self else { return }
            self.store.replacePhotos(snapshot, in: self.collectionID)
        }
    }

    @objc private func saveSelected() {
        guard !isBusy, !selectedIDs.isEmpty else { return }
        let selectedPhotos = visiblePhotos.filter { selectedIDs.contains($0.id) }
        guard !selectedPhotos.isEmpty else { return }

        UIImpactFeedbackGenerator(style: .light).impactOccurred()
        saveQueue.start(photos: selectedPhotos)
    }

    @objc private func shareSelected() {
        guard !isBusy, !selectedIDs.isEmpty else { return }
        let selectedPhotos = visiblePhotos.filter { selectedIDs.contains($0.id) }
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

    /// 把选中的图片移动到其他收藏夹：先加入目标收藏夹，再从当前收藏夹移除，并支持撤销。
    @objc private func moveSelected() {
        guard !isBusy, !selectedIDs.isEmpty else { return }
        let selectedPhotos = photos.filter { selectedIDs.contains($0.id) }
        guard !selectedPhotos.isEmpty else { return }
        // 记录移动前的收藏夹快照，撤销时据此整体还原来源与目标。
        let collectionsSnapshot = store.collections

        CollectionPicker.present(
            from: self,
            photos: selectedPhotos,
            store: store,
            titleKey: "collections.moveTitle",
            excluding: collectionID
        ) { [weak self] target in
            guard let self else { return }
            let sourceSnapshot = collectionsSnapshot
                .first(where: { $0.id == self.collectionID })?
                .photos ?? []
            let targetSnapshot = collectionsSnapshot
                .first(where: { $0.id == target.id })?
                .photos ?? []
            let movedIDs = Set(selectedPhotos.map(\.id))

            self.store.remove(photoIDs: movedIDs, from: self.collectionID)
            self.selectedIDs.removeAll()
            self.updateSelectionControls()
            self.collectionView.reloadData()

            self.toast.show(
                localized("collections.moved", selectedPhotos.count, target.name),
                in: self.view,
                actionTitle: localized("common.undo"),
                duration: 5
            ) { [weak self] in
                guard let self else { return }
                self.store.replacePhotos(sourceSnapshot, in: self.collectionID)
                self.store.replacePhotos(targetSnapshot, in: target.id)
                self.updateSelectionControls()
                self.collectionView.reloadData()
            }
        }
    }

    /// 单张移出收藏夹：保留快照，允许在提示条上撤销误触。
    private func removePhoto(_ photo: Photo) {
        let snapshot = photos
        store.remove(photoID: photo.id, from: collectionID)
        toast.show(
            localized("collections.removedPhoto"),
            in: view,
            actionTitle: localized("common.undo"),
            duration: 4
        ) { [weak self] in
            guard let self else { return }
            self.store.replacePhotos(snapshot, in: self.collectionID)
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

    private func showFeedback(_ text: String) {
        feedbackLabel.text = text
        feedbackLabel.isHidden = false

        feedbackHideWorkItem?.cancel()
        let workItem = DispatchWorkItem { [weak self] in
            self?.feedbackLabel.isHidden = true
        }
        feedbackHideWorkItem = workItem
        DispatchQueue.main.asyncAfter(deadline: .now() + 2, execute: workItem)
    }

    /// 打开收藏选择器：从收藏中多选图片加入当前收藏夹。
    /// 添加结果由 store 的 publisher 自动刷新列表，这里只负责给出提示。
    private func presentFavoritePicker() {
        guard let collection else { return }

        let picker = CollectionPhotoPickerViewController(
            collectionID: collection.id,
            store: store,
            favoritesStore: favoritesStore
        ) { [weak self] count in
            guard let self, count > 0 else { return }
            UINotificationFeedbackGenerator().notificationOccurred(.success)
            self.toast.show(
                localized("collections.addedCount", count, collection.name),
                in: self.view
            )
        }

        let navigation = UINavigationController(rootViewController: picker)
        navigation.modalPresentationStyle = .pageSheet
        present(navigation, animated: true)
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

extension CollectionDetailViewController: UISearchResultsUpdating {

    func updateSearchResults(for searchController: UISearchController) {
        let newKeyword = searchController.searchBar.text ?? ""
        guard newKeyword != keyword else { return }
        keyword = newKeyword
        render()
    }
}

extension CollectionDetailViewController: UICollectionViewDataSource {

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
                withReuseIdentifier: CollectionAuthorHeaderView.reuseIdentifier,
                for: indexPath
            ) as? CollectionAuthorHeaderView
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
        guard
            let cell = collectionView.dequeueReusableCell(
                withReuseIdentifier: PhotoCell.reuseIdentifier,
                for: indexPath
            ) as? PhotoCell,
            let photo = photo(at: indexPath)
        else {
            return UICollectionViewCell()
        }

        cell.configure(with: photo, isFavorite: favoritesStore.isFavorite(photo.id))
        cell.setSelecting(isSelecting, selected: selectedIDs.contains(photo.id))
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
        guard let photo = photo(at: indexPath) else { return }

        if isReordering {
            // 排序模式下点按不进入详情，避免误触打断拖动。
            return
        }
        if isSelecting {
            toggleSelection(of: photo)
            return
        }

        navigationController?.pushViewController(
            PhotoDetailViewController(
                photo: photo,
                favoritesStore: favoritesStore,
                collectionsStore: store,
                contextPhotos: visiblePhotos
            ),
            animated: true
        )
    }

    func collectionView(
        _ collectionView: UICollectionView,
        contextMenuConfigurationForItemAt indexPath: IndexPath,
        point: CGPoint
    ) -> UIContextMenuConfiguration? {
        guard !isSelecting, !isReordering, let photo = photo(at: indexPath) else { return nil }

        return UIContextMenuConfiguration(identifier: nil, previewProvider: nil) { [weak self] _ in
            let remove = UIAction(
                title: localized("collections.removePhoto"),
                image: UIImage(systemName: "folder.badge.minus"),
                attributes: .destructive
            ) { _ in
                self?.removePhoto(photo)
            }
            return UIMenu(children: [remove])
        }
    }
}

extension CollectionDetailViewController: UICollectionViewDragDelegate {

    /// 在「调整顺序」模式下长按即可拖起图片。
    func collectionView(
        _ collectionView: UICollectionView,
        itemsForBeginning session: UIDragSession,
        at indexPath: IndexPath
    ) -> [UIDragItem] {
        let shown = visiblePhotos
        guard canReorderPhotos, shown.indices.contains(indexPath.item) else { return [] }

        let photo = shown[indexPath.item]
        // 用图片 ID 作为拖拽载荷，localObject 直接带上 Photo 供落点时使用。
        let item = UIDragItem(itemProvider: NSItemProvider(object: photo.id as NSString))
        item.localObject = photo
        return [item]
    }
}

extension CollectionDetailViewController: UICollectionViewDropDelegate {

    func collectionView(
        _ collectionView: UICollectionView,
        dropSessionDidUpdate session: UIDropSession,
        withDestinationIndexPath destinationIndexPath: IndexPath?
    ) -> UICollectionViewDropProposal {
        guard session.localDragSession != nil, canReorderPhotos else {
            return UICollectionViewDropProposal(operation: .cancel)
        }
        return UICollectionViewDropProposal(operation: .move, intent: .insertAtDestinationIndexPath)
    }

    /// 把拖起的图片移动到落点位置：先换算成收藏夹内的真实下标，再写回 store。
    func collectionView(
        _ collectionView: UICollectionView,
        performDropWith coordinator: UICollectionViewDropCoordinator
    ) {
        guard
            canReorderPhotos,
            let item = coordinator.items.first,
            let photo = item.dragItem.localObject as? Photo
        else { return }

        let shown = visiblePhotos
        guard let from = shown.firstIndex(where: { $0.id == photo.id }) else { return }

        var destination = coordinator.destinationIndexPath?.item ?? (shown.count - 1)
        // 往下拖时先移除会让后续元素前移一位，落点下标要相应减一。
        if from < destination {
            destination -= 1
        }
        destination = min(max(destination, 0), max(shown.count - 1, 0))
        guard destination != from else { return }

        store.move(photoID: photo.id, to: destination, in: collectionID)
        coordinator.drop(item.dragItem, toItemAt: IndexPath(item: destination, section: 0))
        UIImpactFeedbackGenerator(style: .light).impactOccurred()
    }
}

/// 按作者分组时的分区标题：作者名 + 该组图片数。
private final class CollectionAuthorHeaderView: UICollectionReusableView {

    static let reuseIdentifier = "CollectionAuthorHeaderView"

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
        titleLabel.accessibilityIdentifier = "collection.sectionHeader"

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
