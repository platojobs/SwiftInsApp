import Combine
import SnapKit
import UIKit

/// 历史网格的分区：标题来自自然日（今天 / 昨天 / 具体日期）或作者名与图片数。
private struct HistorySection {
    let title: String
    let entries: [BrowsingHistoryEntry]
}

/// 浏览历史页：按自然日分组展示浏览过的图片，支持下钻详情、单条移除，以及选择模式下的批量保存与批量删除。
final class BrowsingHistoryViewController: BaseViewController {

    private let store: any BrowsingHistoryStoring
    private let favoritesStore: any FavoritesStoring
    private let exporter: FavoritesBatchExporter
    private lazy var sharer = BatchPhotoSharer(exporter: exporter)
    /// 批量保存队列：驱动进度条、取消与失败重试。
    private lazy var saveQueue = BatchSaveQueue(exporter: exporter)
    private let saveBanner = BatchSaveBannerView()
    private var cancellables = Set<AnyCancellable>()
    private var allEntries: [BrowsingHistoryEntry] = []
    /// 当前展示的分区：默认按自然日，打开「按作者分组」后改为每个作者一个分区。
    private var sections: [HistorySection] = []
    private var keyword = ""
    /// 当前生效的时间范围筛选，默认看全部记录。
    private var dateFilter: BrowsingHistoryDateFilter = .all
    /// 是否只看已收藏的记录，默认关闭。
    private var favoritesOnly = false
    /// 是否按作者分组，默认关闭。
    private var isGroupedByAuthor = false
    private let searchController = UISearchController(searchResultsController: nil)

    private var visibleEntries: [BrowsingHistoryEntry] {
        BrowsingHistoryQuery.filter(
            allEntries,
            dateFilter: dateFilter,
            keyword: keyword,
            favoritesOnly: favoritesOnly,
            favoriteIDs: Set(favoritesStore.favorites.map(\.id))
        )
    }

    private var isSelecting = false
    private var selectedIDs: Set<String> = []
    private var isSaving = false
    private var isSharing = false
    /// 保存或分享进行中时，禁掉其余选择模式操作，避免重复点击。
    private var isBusy: Bool { isSaving || isSharing }

    private let collectionView = UICollectionView(
        frame: .zero,
        collectionViewLayout: PhotoGridLayout.make(showsSectionHeader: true)
    )
    private let overlayView = StateOverlayView()
    private lazy var densityMenu = GridDensityMenuController { [weak self] density in
        self?.applyGridDensity(density)
    }

    private lazy var clearButton = UIBarButtonItem(
        title: localized("history.clear"),
        style: .plain,
        target: self,
        action: #selector(confirmClear)
    )
    /// 时间范围筛选：菜单里选今天 / 近 7 天 / 近 30 天或全部。
    private lazy var filterButton = UIBarButtonItem(
        image: UIImage(systemName: "calendar"),
        style: .plain,
        target: nil,
        action: nil
    )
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

    init(
        store: any BrowsingHistoryStoring = BrowsingHistoryStore.shared,
        favoritesStore: any FavoritesStoring = FavoritesStore.shared,
        exportService: any PhotoExporting = PhotoExportService()
    ) {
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
        title = localized("tab.history")
        navigationItem.largeTitleDisplayMode = .always
        setupSearch()
        setupNavigation()
        setupViews()
        setupSelectionBar()
        bindStore()
        bindFavorites()
        bindSaveQueue()
        render(store.entries)
    }

    private func setupNavigation() {
        clearButton.accessibilityIdentifier = "clearHistory"
        selectButton.accessibilityIdentifier = "selectHistory"
        cancelButton.accessibilityIdentifier = "cancelHistorySelection"
        filterButton.accessibilityIdentifier = "filterHistory"
        filterButton.accessibilityLabel = localized("history.filter.title")
        updateFilterMenu()
        updateNavigationItems()
    }

    private func setupSearch() {
        searchController.searchResultsUpdater = self
        searchController.obscuresBackgroundDuringPresentation = false
        searchController.searchBar.placeholder = localized("history.search.placeholder")
        searchController.searchBar.autocapitalizationType = .none
        searchController.searchBar.autocorrectionType = .no
        searchController.searchBar.searchTextField.returnKeyType = .search
        navigationItem.hidesSearchBarWhenScrolling = false
        definesPresentationContext = true
    }

    private func setupViews() {
        collectionView.backgroundColor = .clear
        collectionView.alwaysBounceVertical = true
        collectionView.dataSource = self
        collectionView.delegate = self
        collectionView.register(PhotoCell.self, forCellWithReuseIdentifier: PhotoCell.reuseIdentifier)
        collectionView.register(
            HistorySectionHeaderView.self,
            forSupplementaryViewOfKind: UICollectionView.elementKindSectionHeader,
            withReuseIdentifier: HistorySectionHeaderView.reuseIdentifier
        )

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
        feedbackLabel.accessibilityIdentifier = "history.feedback"
        feedbackLabel.isHidden = true

        view.addSubview(collectionView)
        view.addSubview(overlayView)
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

        [selectAllButton, saveButton, shareButton, deleteButton].forEach { button in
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

        selectAllButton.accessibilityIdentifier = "selectAllHistory"
        selectAllButton.addTarget(self, action: #selector(toggleSelectAll), for: .touchUpInside)

        saveButton.accessibilityIdentifier = "saveSelectedHistory"
        saveButton.addTarget(self, action: #selector(saveSelected), for: .touchUpInside)

        shareButton.setTitle(localized("common.shareSelected"), for: .normal)
        shareButton.accessibilityIdentifier = "shareSelectedHistory"
        shareButton.addTarget(self, action: #selector(shareSelected), for: .touchUpInside)

        deleteButton.setTitleColor(.systemRed, for: .normal)
        deleteButton.accessibilityIdentifier = "deleteSelectedHistory"
        deleteButton.addTarget(self, action: #selector(deleteSelected), for: .touchUpInside)

        let actionStack = UIStackView(arrangedSubviews: [saveButton, shareButton, deleteButton])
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
        store.entriesPublisher
            .receive(on: RunLoop.main)
            .sink { [weak self] entries in
                self?.render(entries)
            }
            .store(in: &cancellables)
    }

    private func bindFavorites() {
        favoritesStore.favoritesPublisher
            .receive(on: RunLoop.main)
            .sink { [weak self] _ in
                guard let self else { return }
                // 「只看已收藏」依赖收藏状态，收藏变化后要整体重算筛选结果。
                if self.favoritesOnly {
                    self.render(self.allEntries)
                } else {
                    self.refreshVisibleFavoriteStates()
                }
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

    private func photo(at indexPath: IndexPath) -> Photo? {
        guard
            sections.indices.contains(indexPath.section),
            sections[indexPath.section].entries.indices.contains(indexPath.item)
        else { return nil }
        return sections[indexPath.section].entries[indexPath.item].photo
    }

    private func indexPath(for photoID: String) -> IndexPath? {
        for (section, item) in sections.enumerated() {
            if let row = item.entries.firstIndex(where: { $0.photo.id == photoID }) {
                return IndexPath(item: row, section: section)
            }
        }
        return nil
    }

    /// 按当前分组方式生成分区：默认按自然日，分组时改为按作者并显示作者与图片数。
    private func makeSections(for entries: [BrowsingHistoryEntry]) -> [HistorySection] {
        guard isGroupedByAuthor else {
            return BrowsingHistoryGrouping.group(entries).map { day in
                HistorySection(
                    title: BrowsingHistoryGrouping.title(for: day.date),
                    entries: day.entries
                )
            }
        }

        return BrowsingHistoryGrouping.groupByAuthor(
            entries,
            unknownAuthor: localized("history.group.unknown")
        ).map { group in
            HistorySection(
                title: localized("history.group.header", group.author, group.entries.count),
                entries: group.entries
            )
        }
    }

    private func render(_ entries: [BrowsingHistoryEntry]) {
        allEntries = entries
        let shown = visibleEntries
        sections = makeSections(for: shown)

        if entries.isEmpty && isSelecting {
            isSelecting = false
        }
        selectedIDs.formIntersection(Set(shown.map(\.photo.id)))

        collectionView.reloadData()
        updateNavigationItems()
        updateSelectionControls()
        updateSelectionBar()

        if entries.isEmpty {
            overlayView.showEmpty(
                title: localized("history.empty.title"),
                message: localized("history.empty.message"),
                icon: "clock.arrow.circlepath",
                actionTitle: localized("common.goToGallery"),
                onAction: { [weak self] in
                    self?.tabBarController?.selectTab(titleKey: "tab.gallery")
                }
            )
        } else if shown.isEmpty && !keyword.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            overlayView.showEmpty(
                title: localized("search.empty.title"),
                message: localized("search.empty.message"),
                icon: "magnifyingglass"
            )
        } else if shown.isEmpty && favoritesOnly {
            // 打开「只看已收藏」却没有匹配记录，给出直接回到全部记录的入口。
            overlayView.showEmpty(
                title: localized("history.favoritesOnly.empty.title"),
                message: localized("history.favoritesOnly.empty.message"),
                icon: "heart",
                actionTitle: localized("history.filter.clear"),
                onAction: { [weak self] in
                    self?.clearFilters()
                }
            )
        } else if shown.isEmpty {
            // 关键词为空却筛不出记录，说明是时间范围把记录都排除了。
            overlayView.showEmpty(
                title: localized("history.filter.empty.title"),
                message: localized("history.filter.empty.message"),
                icon: "calendar",
                actionTitle: localized("history.filter.clear"),
                onAction: { [weak self] in
                    self?.applyDateFilter(.all)
                }
            )
        } else {
            overlayView.hide()
        }
    }

    private func updateFilterMenu() {
        let dateActions = BrowsingHistoryDateFilter.allCases.map { filter in
            UIAction(
                title: localized(filter.titleKey),
                state: filter == dateFilter ? .on : .off
            ) { [weak self] _ in
                self?.applyDateFilter(filter)
            }
        }

        let favoritesAction = UIAction(
            title: localized("history.favoritesOnly"),
            image: UIImage(systemName: "heart"),
            state: favoritesOnly ? .on : .off
        ) { [weak self] _ in
            self?.toggleFavoritesOnly()
        }

        let groupingAction = UIAction(
            title: localized("history.group.toggle"),
            image: UIImage(systemName: "person.2"),
            state: isGroupedByAuthor ? .on : .off
        ) { [weak self] _ in
            self?.toggleGrouping()
        }

        filterButton.menu = UIMenu(
            title: localized("history.filter.title"),
            children: [
                UIMenu(options: .displayInline, children: dateActions),
                UIMenu(options: .displayInline, children: [favoritesAction]),
                UIMenu(options: .displayInline, children: [groupingAction])
            ]
        )
        filterButton.image = UIImage(
            systemName: dateFilter == .all && !favoritesOnly && !isGroupedByAuthor
                ? "calendar"
                : "calendar.badge.clock"
        )
        filterButton.accessibilityValue = localized(dateFilter.titleKey)
        updateFilterPrompt()
    }

    /// 筛选或分组生效时在标题下方提示，避免误以为历史记录变少了或日期消失了。
    private func updateFilterPrompt() {
        if favoritesOnly {
            navigationItem.prompt = localized("history.favoritesOnly")
        } else if isGroupedByAuthor {
            navigationItem.prompt = localized("history.group.toggle")
        } else {
            navigationItem.prompt = nil
        }
    }

    private func toggleGrouping() {
        isGroupedByAuthor.toggle()
        updateFilterMenu()
        render(allEntries)
    }

    private func applyDateFilter(_ filter: BrowsingHistoryDateFilter) {
        guard filter != dateFilter else { return }
        dateFilter = filter
        updateFilterMenu()
        render(allEntries)
    }

    private func toggleFavoritesOnly() {
        favoritesOnly.toggle()
        updateFilterMenu()
        render(allEntries)
    }

    /// 一键回到全部记录：时间范围与已收藏筛选一并重置。
    private func clearFilters() {
        guard dateFilter != .all || favoritesOnly else { return }
        dateFilter = .all
        favoritesOnly = false
        updateFilterMenu()
        render(allEntries)
    }

    private func updateNavigationItems() {
        let showsSearch = !isSelecting && !allEntries.isEmpty
        if showsSearch {
            if navigationItem.searchController !== searchController {
                navigationItem.searchController = searchController
            }
        } else if navigationItem.searchController != nil {
            navigationItem.searchController = nil
        }

        if isSelecting {
            navigationItem.rightBarButtonItems = [cancelButton]
        } else if allEntries.isEmpty {
            navigationItem.rightBarButtonItems = [densityMenu.item]
        } else {
            navigationItem.rightBarButtonItems = [densityMenu.item, filterButton, clearButton, selectButton]
        }
    }

    private func updateSelectionControls() {
        let shown = visibleEntries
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
        saveButton.isEnabled = !selectedIDs.isEmpty && !isBusy
        shareButton.isEnabled = !selectedIDs.isEmpty && !isBusy
        deleteButton.setTitle(
            selectedIDs.isEmpty
                ? localized("common.delete")
                : localized("common.deleteCount", selectedIDs.count),
            for: .normal
        )
        deleteButton.isEnabled = !selectedIDs.isEmpty && !isBusy
    }

    private func updateSelectionBar() {
        selectionBar.isHidden = !isSelecting
        let bottomInset: CGFloat = isSelecting ? 56 : 0
        collectionView.contentInset.bottom = bottomInset
        collectionView.verticalScrollIndicatorInsets.bottom = bottomInset
    }

    private func applyGridDensity(_ density: PhotoGridDensity) {
        collectionView.setCollectionViewLayout(
            PhotoGridLayout.make(columns: density.columns, showsSectionHeader: true),
            animated: false
        )
    }

    @objc private func toggleSelectionMode() {
        isSelecting.toggle()
        selectedIDs.removeAll()

        if isSelecting {
            searchController.isActive = false
            searchController.searchBar.text = ""
            keyword = ""
        }

        render(allEntries)
    }

    @objc private func toggleSelectAll() {
        let shown = visibleEntries
        if selectedIDs.count == shown.count {
            selectedIDs.removeAll()
        } else {
            selectedIDs = Set(shown.map(\.photo.id))
        }
        collectionView.reloadData()
        updateSelectionControls()
    }

    @objc private func deleteSelected() {
        guard !selectedIDs.isEmpty else { return }
        UIImpactFeedbackGenerator(style: .medium).impactOccurred()
        let ids = selectedIDs
        let snapshot = store.entries
        selectedIDs.removeAll()
        store.remove(ids: ids)
        showUndoToast(
            localized("common.deletedCount", ids.count),
            snapshot: snapshot
        )
    }

    /// 单条移除：保留快照，允许在提示条上撤销误触。
    private func removeEntry(_ photo: Photo) {
        let snapshot = store.entries
        store.remove(photo.id)
        showUndoToast(localized("history.removed"), snapshot: snapshot)
    }

    private func showUndoToast(_ text: String, snapshot: [BrowsingHistoryEntry]) {
        toast.show(
            text,
            in: view,
            actionTitle: localized("common.undo"),
            duration: 5
        ) { [weak self] in
            self?.store.restore(snapshot)
        }
    }

    @objc private func saveSelected() {
        guard !isBusy, !selectedIDs.isEmpty else { return }
        let selectedPhotos = visibleEntries
            .filter { selectedIDs.contains($0.photo.id) }
            .map(\.photo)
        guard !selectedPhotos.isEmpty else { return }

        UIImpactFeedbackGenerator(style: .light).impactOccurred()
        saveQueue.start(photos: selectedPhotos)
    }

    @objc private func shareSelected() {
        guard !isBusy, !selectedIDs.isEmpty else { return }
        let selectedPhotos = visibleEntries
            .filter { selectedIDs.contains($0.photo.id) }
            .map(\.photo)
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

    private func showFeedback(_ text: String) {
        feedbackLabel.text = text
        feedbackLabel.isHidden = false

        feedbackHideWorkItem?.cancel()
        let workItem = DispatchWorkItem { [weak self] in
            self?.feedbackLabel.isHidden = true
        }
        feedbackHideWorkItem = workItem
        DispatchQueue.main.asyncAfter(deadline: .now() + 2.5, execute: workItem)
    }

    private func toggleSelection(of photo: Photo) {
        if selectedIDs.contains(photo.id) {
            selectedIDs.remove(photo.id)
        } else {
            selectedIDs.insert(photo.id)
        }
        UISelectionFeedbackGenerator().selectionChanged()

        if let indexPath = indexPath(for: photo.id) {
            collectionView.reloadItems(at: [indexPath])
        }
        updateSelectionControls()
    }

    @objc private func confirmClear() {
        guard !allEntries.isEmpty else { return }
        let alert = UIAlertController(
            title: localized("history.clear.confirmTitle"),
            message: localized("history.clear.confirmMessage"),
            preferredStyle: .alert
        )
        alert.addAction(UIAlertAction(title: localized("common.cancel"), style: .cancel))
        alert.addAction(UIAlertAction(title: localized("history.clear.confirm"), style: .destructive) { [weak self] _ in
            guard let self else { return }
            let snapshot = self.store.entries
            self.store.clear()
            self.showUndoToast(localized("history.cleared"), snapshot: snapshot)
        })
        present(alert, animated: true)
    }
}

extension BrowsingHistoryViewController: UISearchResultsUpdating {

    func updateSearchResults(for searchController: UISearchController) {
        let newKeyword = searchController.searchBar.text ?? ""
        guard newKeyword != keyword else { return }
        keyword = newKeyword
        render(allEntries)
    }
}

extension BrowsingHistoryViewController: UICollectionViewDataSource {

    func numberOfSections(in collectionView: UICollectionView) -> Int {
        sections.count
    }

    func collectionView(_ collectionView: UICollectionView, numberOfItemsInSection section: Int) -> Int {
        sections[section].entries.count
    }

    func collectionView(
        _ collectionView: UICollectionView,
        viewForSupplementaryElementOfKind kind: String,
        at indexPath: IndexPath
    ) -> UICollectionReusableView {
        guard
            kind == UICollectionView.elementKindSectionHeader,
            sections.indices.contains(indexPath.section),
            let header = collectionView.dequeueReusableSupplementaryView(
                ofKind: kind,
                withReuseIdentifier: HistorySectionHeaderView.reuseIdentifier,
                for: indexPath
            ) as? HistorySectionHeaderView
        else {
            return UICollectionReusableView()
        }

        header.configure(title: sections[indexPath.section].title)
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

extension BrowsingHistoryViewController: UICollectionViewDelegate {

    func collectionView(_ collectionView: UICollectionView, didSelectItemAt indexPath: IndexPath) {
        collectionView.deselectItem(at: indexPath, animated: true)
        guard let photo = photo(at: indexPath) else { return }

        if isSelecting {
            toggleSelection(of: photo)
            return
        }

        let contextPhotos = sections.flatMap { $0.entries.map(\.photo) }
        navigationController?.pushViewController(
            PhotoDetailViewController(
                photo: photo,
                favoritesStore: favoritesStore,
                contextPhotos: contextPhotos
            ),
            animated: true
        )
    }

    func collectionView(
        _ collectionView: UICollectionView,
        contextMenuConfigurationForItemAt indexPath: IndexPath,
        point: CGPoint
    ) -> UIContextMenuConfiguration? {
        guard !isSelecting, let photo = photo(at: indexPath) else { return nil }
        return UIContextMenuConfiguration(identifier: nil, previewProvider: nil) { [weak self] _ in
            let remove = UIAction(
                title: localized("history.remove"),
                image: UIImage(systemName: "clock.badge.xmark"),
                attributes: .destructive
            ) { _ in
                self?.removeEntry(photo)
            }
            return UIMenu(children: [remove])
        }
    }
}

/// 历史页日期分区标题，例如「今天」「昨天」或具体日期。
private final class HistorySectionHeaderView: UICollectionReusableView {

    static let reuseIdentifier = "HistorySectionHeaderView"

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
