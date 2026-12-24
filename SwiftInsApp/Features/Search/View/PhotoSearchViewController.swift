import Combine
import SnapKit
import UIKit

/// 搜索页：在 Picsum 全量图片目录中按作者名或 Picsum ID 查找。
final class PhotoSearchViewController: BaseViewController {

    private let viewModel: PhotoSearchViewModel
    private let favoritesStore: any FavoritesStoring
    private let collectionsStore: any CollectionsStoring
    private let exportService: any PhotoExporting
    private let historyStore: any SearchHistoryStoring
    private let initialQuery: String?
    private var cancellables = Set<AnyCancellable>()
    private let toast = FeedbackToast()
    private lazy var gridExporter = PhotoGridExporter(
        controller: self,
        service: exportService,
        toast: toast
    )
    private let exporter: FavoritesBatchExporter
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

    private let collectionView = UICollectionView(
        frame: .zero,
        collectionViewLayout: PhotoGridLayout.make()
    )
    private let overlayView = StateOverlayView()
    private let historyView = SearchHistoryView()
    private let authorCarouselView = AuthorCarouselView()
    private let idleStack = UIStackView()
    /// 待搜索态「查看全部作者」入口，容器只用于让胶囊按钮水平居中。
    private let authorsButton = UIButton(type: .system)
    private let authorsEntryContainer = UIView()
    private let searchController = UISearchController(searchResultsController: nil)
    /// 搜索栏下方的筛选 / 排序条，待搜索态隐藏。
    private let filterBar = UIStackView()
    /// 结果页顶部的「匹配作者」快捷入口，随关键词变化刷新。
    private let suggestionsScroll = UIScrollView()
    private let suggestionsStack = UIStackView()
    private var suggestionsHeightConstraint: Constraint?
    private var currentSuggestions: [PhotoAuthorSummary] = []
    private let suggestionsBarHeight: CGFloat = 52
    private let filterButton = UIButton(type: .system)
    private let sortButton = UIButton(type: .system)
    private var filterBarHeightConstraint: Constraint?
    private var isFilterBarVisible = false
    private let filterBarHeight: CGFloat = 52
    private lazy var densityMenu = GridDensityMenuController { [weak self] density in
        self?.applyGridDensity(density)
    }

    init(
        viewModel: PhotoSearchViewModel? = nil,
        favoritesStore: any FavoritesStoring = FavoritesStore.shared,
        collectionsStore: any CollectionsStoring = CollectionsStore.shared,
        exportService: any PhotoExporting = PhotoExportService(),
        historyStore: any SearchHistoryStoring = SearchHistoryStore.shared,
        initialQuery: String? = nil
    ) {
        self.viewModel = viewModel ?? PhotoSearchViewModel()
        self.favoritesStore = favoritesStore
        self.collectionsStore = collectionsStore
        self.exportService = exportService
        self.exporter = FavoritesBatchExporter(exportService: exportService)
        self.historyStore = historyStore
        self.initialQuery = initialQuery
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
        bindHistory()
        bindSaveQueue()
        render(viewModel.state)
        viewModel.prepareCatalog()
        applyInitialQueryIfNeeded()
    }

    private func setupNavigation() {
        title = initialQuery ?? localized("tab.search")
        navigationItem.largeTitleDisplayMode = .always

        searchController.searchResultsUpdater = self
        searchController.searchBar.delegate = self
        searchController.obscuresBackgroundDuringPresentation = false
        searchController.searchBar.placeholder = localized("search.placeholder")
        searchController.searchBar.autocapitalizationType = .none
        searchController.searchBar.autocorrectionType = .no
        searchController.searchBar.searchTextField.returnKeyType = .search

        navigationItem.searchController = searchController
        navigationItem.hidesSearchBarWhenScrolling = false
        selectButton.accessibilityIdentifier = "selectSearchResults"
        cancelButton.accessibilityIdentifier = "cancelSearchSelection"
        updateNavigationItems()
        definesPresentationContext = true
    }

    private func updateNavigationItems() {
        if isSelecting {
            navigationItem.rightBarButtonItems = [cancelButton]
        } else if viewModel.results.isEmpty {
            navigationItem.rightBarButtonItem = densityMenu.item
        } else {
            navigationItem.rightBarButtonItems = [densityMenu.item, selectButton]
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
        selectAllButton.accessibilityIdentifier = "selectAllSearchResults"
        selectAllButton.addTarget(self, action: #selector(toggleSelectAll), for: .touchUpInside)

        saveButton.setTitle(localized("common.saveSelected"), for: .normal)
        saveButton.accessibilityIdentifier = "saveSelectedSearchResults"
        saveButton.addTarget(self, action: #selector(saveSelected), for: .touchUpInside)

        shareButton.setTitle(localized("common.shareSelected"), for: .normal)
        shareButton.accessibilityIdentifier = "shareSelectedSearchResults"
        shareButton.addTarget(self, action: #selector(shareSelected), for: .touchUpInside)

        var addConfiguration = UIButton.Configuration.plain()
        addConfiguration.image = UIImage(
            systemName: "folder.badge.plus",
            withConfiguration: UIImage.SymbolConfiguration(pointSize: 17, weight: .semibold)
        )
        addConfiguration.baseForegroundColor = AppTheme.accent
        addConfiguration.contentInsets = .zero
        addToCollectionButton.configuration = addConfiguration
        addToCollectionButton.accessibilityIdentifier = "addSelectedSearchResultsToCollection"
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

    private func applyGridDensity(_ density: PhotoGridDensity) {
        collectionView.setCollectionViewLayout(
            PhotoGridLayout.make(columns: density.columns),
            animated: false
        )
    }

    private func applyInitialQueryIfNeeded() {
        guard let initialQuery, !initialQuery.isEmpty else { return }
        searchController.searchBar.text = initialQuery
        viewModel.updateQuery(initialQuery)
    }

    private func setupViews() {
        collectionView.backgroundColor = .clear
        collectionView.alwaysBounceVertical = true
        collectionView.keyboardDismissMode = .onDrag
        collectionView.dataSource = self
        collectionView.delegate = self
        collectionView.register(PhotoCell.self, forCellWithReuseIdentifier: PhotoCell.reuseIdentifier)

        overlayView.onRetry = { [weak self] in
            self?.viewModel.retry()
        }

        historyView.onSelect = { [weak self] keyword in
            self?.applyHistoryKeyword(keyword)
        }

        historyView.onDelete = { [weak self] keyword in
            self?.historyStore.remove(keyword)
        }

        historyView.onClear = { [weak self] in
            self?.historyStore.clear()
        }

        authorCarouselView.onSelect = { [weak self] summary in
            self?.openAuthorPhotos(summary)
        }

        setupAuthorsEntry()

        idleStack.axis = .vertical
        idleStack.spacing = 20
        idleStack.addArrangedSubview(historyView)
        idleStack.addArrangedSubview(authorCarouselView)
        idleStack.addArrangedSubview(authorsEntryContainer)

        setupFilterBar()
        setupSuggestionsBar()

        view.addSubview(filterBar)
        view.addSubview(suggestionsScroll)
        view.addSubview(collectionView)
        view.addSubview(overlayView)
        view.addSubview(idleStack)

        filterBar.snp.makeConstraints { make in
            make.top.equalTo(view.safeAreaLayoutGuide)
            make.leading.trailing.equalToSuperview()
            filterBarHeightConstraint = make.height.equalTo(0).constraint
        }

        suggestionsScroll.snp.makeConstraints { make in
            make.top.equalTo(filterBar.snp.bottom)
            make.leading.trailing.equalToSuperview()
            suggestionsHeightConstraint = make.height.equalTo(0).constraint
        }

        collectionView.snp.makeConstraints { make in
            make.top.equalTo(suggestionsScroll.snp.bottom)
            make.leading.trailing.bottom.equalToSuperview()
        }

        overlayView.snp.makeConstraints { make in
            make.top.equalTo(suggestionsScroll.snp.bottom)
            make.leading.trailing.bottom.equalToSuperview()
        }

        idleStack.snp.makeConstraints { make in
            make.top.equalTo(view.safeAreaLayoutGuide).offset(8)
            make.leading.trailing.equalToSuperview()
        }
    }

    /// 待搜索态的热门作者轮播下方的「查看全部作者」入口。
    private func setupAuthorsEntry() {
        var configuration = UIButton.Configuration.tinted()
        configuration.title = localized("authors.all")
        configuration.image = UIImage(systemName: "person.2")
        configuration.imagePadding = 8
        configuration.cornerStyle = .capsule
        configuration.baseForegroundColor = AppTheme.accent
        configuration.contentInsets = NSDirectionalEdgeInsets(top: 10, leading: 18, bottom: 10, trailing: 18)
        configuration.titleTextAttributesTransformer = UIConfigurationTextAttributesTransformer { incoming in
            var outgoing = incoming
            outgoing.font = .appFont(
                size: 15,
                weight: .semibold,
                textStyle: .subheadline,
                maximumPointSize: 20
            )
            return outgoing
        }
        authorsButton.configuration = configuration
        authorsButton.accessibilityIdentifier = "search.authors.all"
        authorsButton.addTarget(self, action: #selector(openAuthorsCatalog), for: .touchUpInside)

        authorsEntryContainer.addSubview(authorsButton)

        authorsButton.snp.makeConstraints { make in
            make.top.bottom.equalToSuperview()
            make.centerX.equalToSuperview()
            make.leading.greaterThanOrEqualToSuperview().offset(20)
            make.trailing.lessThanOrEqualToSuperview().offset(-20)
        }
    }

    private func setupFilterBar() {
        filterBar.axis = .horizontal
        filterBar.spacing = 8
        filterBar.alignment = .center
        filterBar.distribution = .fillProportionally
        filterBar.isLayoutMarginsRelativeArrangement = true
        filterBar.layoutMargins = UIEdgeInsets(top: 8, left: 16, bottom: 8, right: 16)
        filterBar.isHidden = true

        configureMenuButton(
            filterButton,
            identifier: "search.filterButton",
            imageName: "aspectratio"
        )
        configureMenuButton(
            sortButton,
            identifier: "search.sortButton",
            imageName: "arrow.up.arrow.down"
        )

        filterBar.addArrangedSubview(filterButton)
        filterBar.addArrangedSubview(sortButton)

        refreshFilterButton()
        refreshSortButton()
    }

    /// 结果页顶部的「匹配作者」横向快捷入口，没有匹配作者时高度收为 0。
    private func setupSuggestionsBar() {
        suggestionsScroll.showsHorizontalScrollIndicator = false
        suggestionsScroll.alwaysBounceHorizontal = true
        suggestionsScroll.isHidden = true
        suggestionsScroll.accessibilityIdentifier = "search.authorSuggestions"

        suggestionsStack.axis = .horizontal
        suggestionsStack.spacing = 8
        suggestionsStack.alignment = .center

        suggestionsScroll.addSubview(suggestionsStack)
        suggestionsStack.snp.makeConstraints { make in
            make.leading.trailing.equalToSuperview().inset(16)
            make.top.bottom.equalToSuperview()
            make.height.equalToSuperview()
        }
    }

    private func updateSuggestionsBar(_ authors: [PhotoAuthorSummary]) {
        currentSuggestions = authors
        suggestionsStack.arrangedSubviews.forEach { $0.removeFromSuperview() }
        authors.forEach { suggestionsStack.addArrangedSubview(makeSuggestionButton($0)) }
        refreshSuggestionsBarVisibility()
    }

    private func makeSuggestionButton(_ summary: PhotoAuthorSummary) -> UIButton {
        var configuration = UIButton.Configuration.tinted()
        configuration.title = summary.name
        configuration.image = UIImage(systemName: "person.fill")
        configuration.imagePadding = 6
        configuration.cornerStyle = .capsule
        configuration.baseForegroundColor = AppTheme.accent
        configuration.titleTextAttributesTransformer = UIConfigurationTextAttributesTransformer { incoming in
            var outgoing = incoming
            outgoing.font = .appFont(
                size: 14,
                weight: .semibold,
                textStyle: .subheadline,
                maximumPointSize: 19
            )
            return outgoing
        }

        let button = UIButton(configuration: configuration)
        button.accessibilityIdentifier = "search.authorSuggestion"
        button.addAction(UIAction { [weak self] _ in
            self?.openAuthorPhotos(summary)
        }, for: .touchUpInside)
        return button
    }

    /// 没有匹配作者或处于选择模式时隐藏快捷入口，把空间还给网格。
    private func refreshSuggestionsBarVisibility() {
        let shows = !currentSuggestions.isEmpty && !isSelecting
        suggestionsScroll.isHidden = !shows
        suggestionsHeightConstraint?.update(offset: shows ? suggestionsBarHeight : 0)
    }

    private func configureMenuButton(_ button: UIButton, identifier: String, imageName: String) {
        var configuration = UIButton.Configuration.gray()
        configuration.image = UIImage(systemName: imageName)
        configuration.imagePlacement = .leading
        configuration.imagePadding = 6
        configuration.indicator = .popup
        configuration.cornerStyle = .capsule
        configuration.baseForegroundColor = AppTheme.accent
        configuration.titleTextAttributesTransformer = UIConfigurationTextAttributesTransformer { incoming in
            var outgoing = incoming
            outgoing.font = .appFont(
                size: 14,
                weight: .semibold,
                textStyle: .subheadline,
                maximumPointSize: 20
            )
            return outgoing
        }
        button.configuration = configuration
        button.showsMenuAsPrimaryAction = true
        button.accessibilityIdentifier = identifier
    }

    /// 重建筛选菜单并同步按钮标题，让当前比例始终可见。
    private func refreshFilterButton() {
        let current = viewModel.orientationFilter
        filterButton.configuration?.title = localized(current.titleKey)
        filterButton.accessibilityLabel = localized("search.filter.title")
        filterButton.menu = UIMenu(
            title: localized("search.filter.title"),
            children: PhotoOrientationFilter.allCases.map { option in
                UIAction(
                    title: localized(option.titleKey),
                    state: option == current ? .on : .off
                ) { [weak self] _ in
                    self?.viewModel.setOrientationFilter(option)
                }
            }
        )
    }

    private func refreshSortButton() {
        let current = viewModel.sortOption
        sortButton.configuration?.title = localized(current.titleKey)
        sortButton.accessibilityLabel = localized("search.sort.title")
        sortButton.menu = UIMenu(
            title: localized("search.sort.title"),
            children: PhotoSortOption.allCases.map { option in
                UIAction(
                    title: localized(option.titleKey),
                    state: option == current ? .on : .off
                ) { [weak self] _ in
                    self?.viewModel.setSortOption(option)
                }
            }
        )
    }

    /// 待搜索态隐藏筛选条，其余状态展开，并同步网格与空态的顶部位置。
    private func setFilterBarVisible(_ visible: Bool) {
        guard isFilterBarVisible != visible else { return }
        isFilterBarVisible = visible
        filterBar.isHidden = !visible
        filterBarHeightConstraint?.update(offset: visible ? filterBarHeight : 0)
    }

    private func openAuthorPhotos(_ summary: PhotoAuthorSummary) {
        let photos = viewModel.photos(forAuthor: summary.name)
        navigationController?.pushViewController(
            AuthorPhotosViewController(
                author: summary.name,
                photos: photos,
                favoritesStore: favoritesStore
            ),
            animated: true
        )
    }

    @objc private func openAuthorsCatalog() {
        navigationController?.pushViewController(
            AuthorsViewController(favoritesStore: favoritesStore),
            animated: true
        )
    }

    private func applyHistoryKeyword(_ keyword: String) {
        searchController.searchBar.text = keyword
        historyStore.record(keyword)
        viewModel.updateQuery(keyword)
        searchController.searchBar.resignFirstResponder()
    }

    private func bindViewModel() {
        viewModel.$results
            .receive(on: RunLoop.main)
            .sink { [weak self] results in
                guard let self else { return }
                // 换关键词后结果整体替换，选中项需要跟着收敛。
                self.selectedIDs.formIntersection(Set(results.map(\.id)))
                if results.isEmpty && self.isSelecting {
                    self.isSelecting = false
                }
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

        viewModel.$authors
            .receive(on: RunLoop.main)
            .sink { [weak self] authors in
                guard let self else { return }
                self.authorCarouselView.update(authors: authors)
                self.render(self.viewModel.state)
            }
            .store(in: &cancellables)

        viewModel.$orientationFilter
            .receive(on: RunLoop.main)
            .sink { [weak self] _ in
                self?.refreshFilterButton()
            }
            .store(in: &cancellables)

        viewModel.$suggestedAuthors
            .receive(on: RunLoop.main)
            .sink { [weak self] authors in
                self?.updateSuggestionsBar(authors)
            }
            .store(in: &cancellables)

        viewModel.$sortOption
            .receive(on: RunLoop.main)
            .sink { [weak self] _ in
                self?.refreshSortButton()
            }
            .store(in: &cancellables)
    }

    // MARK: - Selection

    private var selectedPhotos: [Photo] {
        viewModel.results.filter { selectedIDs.contains($0.id) }
    }

    @objc private func toggleSelectionMode() {
        isSelecting.toggle()
        selectedIDs.removeAll()
        updateNavigationItems()
        updateSelectionControls()
        refreshSuggestionsBarVisibility()
        collectionView.reloadData()
    }

    @objc private func toggleSelectAll() {
        let results = viewModel.results
        if !results.isEmpty && selectedIDs.count == results.count {
            selectedIDs.removeAll()
        } else {
            selectedIDs = Set(results.map(\.id))
        }
        collectionView.reloadData()
        updateSelectionControls()
    }

    private func updateSelectionControls() {
        let results = viewModel.results
        let isAllSelected = !results.isEmpty && selectedIDs.count == results.count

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

        if let index = viewModel.results.firstIndex(where: { $0.id == photo.id }) {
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

    private func bindFavorites() {        favoritesStore.favoritesPublisher
            .receive(on: RunLoop.main)
            .sink { [weak self] _ in
                self?.refreshVisibleFavoriteStates()
            }
            .store(in: &cancellables)
    }

    private func bindHistory() {
        historyStore.historyPublisher
            .receive(on: RunLoop.main)
            .sink { [weak self] history in
                guard let self else { return }
                self.historyView.update(history: history)
                if self.viewModel.state == .idle {
                    self.render(.idle)
                }
            }
            .store(in: &cancellables)
    }

    private func refreshVisibleFavoriteStates() {
        for indexPath in collectionView.indexPathsForVisibleItems {
            guard
                indexPath.item < viewModel.results.count,
                let cell = collectionView.cellForItem(at: indexPath) as? PhotoCell
            else { continue }
            cell.applyFavoriteState(favoritesStore.isFavorite(viewModel.results[indexPath.item].id))
        }
    }

    private func render(_ state: PhotoSearchViewModel.ViewState) {
        setFilterBarVisible(state != .idle)

        switch state {
        case .idle:
            let hasHistory = !historyStore.history.isEmpty
            historyView.update(history: historyStore.history)
            authorCarouselView.update(authors: viewModel.authors)
            let hasSuggestion = hasHistory || !viewModel.authors.isEmpty
            idleStack.isHidden = !hasSuggestion

            if hasSuggestion {
                overlayView.hide()
            } else {
                overlayView.showEmpty(
                    title: localized("search.idle.title"),
                    message: localized("search.idle.message"),
                    icon: "magnifyingglass"
                )
            }
        case .loading:
            idleStack.isHidden = true
            overlayView.showLoading()
        case .loaded:
            idleStack.isHidden = true
            overlayView.hide()
        case .empty:
            idleStack.isHidden = true
            // 开了比例筛选时说明是筛掉了结果，提示换个比例而不是换个作者。
            let isFiltered = viewModel.orientationFilter != .all
            overlayView.showEmpty(
                title: localized(isFiltered ? "search.empty.filtered.title" : "search.empty.title"),
                message: localized(isFiltered ? "search.empty.filtered.message" : "search.empty.message"),
                icon: isFiltered ? "line.3.horizontal.decrease.circle" : "magnifyingglass"
            )
        case .failed(let message):
            idleStack.isHidden = true
            overlayView.showError(message: message)
        }
    }
}

extension PhotoSearchViewController: UISearchResultsUpdating {

    func updateSearchResults(for searchController: UISearchController) {
        viewModel.updateQuery(searchController.searchBar.text ?? "")
    }
}

extension PhotoSearchViewController: UISearchBarDelegate {

    func searchBarSearchButtonClicked(_ searchBar: UISearchBar) {
        let keyword = (searchBar.text ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        guard !keyword.isEmpty else { return }
        historyStore.record(keyword)
        viewModel.updateQuery(keyword)
        searchBar.resignFirstResponder()
    }
}

extension PhotoSearchViewController: UICollectionViewDataSource {

    func collectionView(_ collectionView: UICollectionView, numberOfItemsInSection section: Int) -> Int {
        viewModel.results.count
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

        let photo = viewModel.results[indexPath.item]
        cell.configure(with: photo, isFavorite: favoritesStore.isFavorite(photo.id))
        cell.setSelecting(isSelecting, selected: selectedIDs.contains(photo.id))
        cell.onFavoriteTapped = { [weak self] tapped in
            UIImpactFeedbackGenerator(style: .light).impactOccurred()
            self?.favoritesStore.toggle(tapped)
        }
        return cell
    }
}

extension PhotoSearchViewController: UICollectionViewDelegate {

    func collectionView(_ collectionView: UICollectionView, didSelectItemAt indexPath: IndexPath) {
        collectionView.deselectItem(at: indexPath, animated: true)
        guard viewModel.results.indices.contains(indexPath.item) else { return }
        let photo = viewModel.results[indexPath.item]

        // 选择模式下点按只切换勾选，不进入详情。
        guard !isSelecting else {
            toggleSelection(of: photo)
            return
        }

        historyStore.record(searchController.searchBar.text ?? "")
        navigationController?.pushViewController(
            PhotoDetailViewController(
                photo: photo,
                favoritesStore: favoritesStore,
                collectionsStore: collectionsStore,
                contextPhotos: viewModel.results
            ),
            animated: true
        )
    }

    /// 长按搜索结果快捷操作：收藏 / 取消收藏，或直接加入收藏夹。
    func collectionView(
        _ collectionView: UICollectionView,
        contextMenuConfigurationForItemAt indexPath: IndexPath,
        point: CGPoint
    ) -> UIContextMenuConfiguration? {
        // 选择模式下长按不弹快捷菜单，避免与勾选操作冲突。
        guard !isSelecting, viewModel.results.indices.contains(indexPath.item) else { return nil }
        let photo = viewModel.results[indexPath.item]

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
