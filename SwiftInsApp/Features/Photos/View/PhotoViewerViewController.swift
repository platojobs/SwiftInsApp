import Combine
import Kingfisher
import SnapKit
import UIKit

/// 全屏图片查看器：支持左右翻页、幻灯片自动播放、收藏、保存 / 分享、双指缩放、双击放大 / 还原、长按收藏、下滑关闭。
final class PhotoViewerViewController: UIViewController {

    /// 幻灯片可选的每张停留时长（秒）。
    private static let intervalOptions: [TimeInterval] = [3, 5, 10]
    private static let intervalKey = "viewer.slideshowInterval"

    /// 查看器内翻页完成后回调当前图片，便于上层详情页同步展示最后浏览的图片。
    var onPhotoChanged: ((Photo) -> Void)?

    private let photos: [Photo]
    private var currentIndex: Int
    private let favoritesStore: any FavoritesStoring
    private let collectionsStore: any CollectionsStoring
    private let exportService: any PhotoExporting
    private let historyStore: any BrowsingHistoryStoring
    private var cancellables = Set<AnyCancellable>()
    private var isExporting = false
    private let pageController = UIPageViewController(
        transitionStyle: .scroll,
        navigationOrientation: .horizontal,
        options: nil
    )
    private let closeButton = UIButton(type: .system)
    private let intervalButton = UIButton(type: .system)
    private let collectionButton = UIButton(type: .system)
    private let pageLabel = UILabel()
    private let actionBar = UIStackView()
    private let playbackButton = UIButton(type: .system)
    private let favoriteButton = UIButton(type: .system)
    private let saveButton = UIButton(type: .system)
    private let shareButton = UIButton(type: .system)
    private let feedbackLabel = UILabel()
    /// 底部缩略图条：点按即可跳到对应图片，翻页时同步高亮。
    private lazy var stripView = PhotoStripView(photos: photos, currentIndex: currentIndex)
    private var feedbackHideWorkItem: DispatchWorkItem?
    private var isChromeHidden = false
    private var isPlayingSlideshow = false
    private var slideshowTimer: Timer?
    /// 幻灯片每张停留时长，用户可在查看器内切换并记住选择。
    private var slideshowInterval: TimeInterval = {
        let stored = UserDefaults.standard.double(forKey: PhotoViewerViewController.intervalKey)
        return stored > 0 ? stored : 3
    }()

    init(
        photos: [Photo],
        initialIndex: Int,
        favoritesStore: any FavoritesStoring = FavoritesStore.shared,
        collectionsStore: any CollectionsStoring = CollectionsStore.shared,
        exportService: any PhotoExporting = PhotoExportService(),
        historyStore: any BrowsingHistoryStoring = BrowsingHistoryStore.shared
    ) {
        self.photos = photos
        self.currentIndex = min(max(initialIndex, 0), max(photos.count - 1, 0))
        self.favoritesStore = favoritesStore
        self.collectionsStore = collectionsStore
        self.exportService = exportService
        self.historyStore = historyStore
        super.init(nibName: nil, bundle: nil)
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override var prefersStatusBarHidden: Bool { true }
    override var preferredStatusBarStyle: UIStatusBarStyle { .lightContent }

    /// 查看器内允许横屏浏览，横竖屏都能满屏看图。
    override var supportedInterfaceOrientations: UIInterfaceOrientationMask { .allButUpsideDown }

    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        AppOrientation.allowsLandscape = true
        setNeedsUpdateOfSupportedInterfaceOrientations()
    }

    private var currentPage: PhotoViewerPageViewController? {
        pageController.viewControllers?.first as? PhotoViewerPageViewController
    }

    private var currentPhoto: Photo? {
        photos.indices.contains(currentIndex) ? photos[currentIndex] : nil
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .black
        setupPages()
        setupCloseButton()
        setupIntervalButton()
        setupCollectionButton()
        setupPageLabel()
        setupActionBar()
        setupStrip()
        bindFavorites()
        observeAppLifecycle()
        updatePageLabel()
        updateFavoriteAppearance()
        recordCurrentPhoto()
    }

    private func recordCurrentPhoto() {
        guard let photo = currentPhoto else { return }
        historyStore.record(photo)
    }

    private func setupPages() {
        pageController.dataSource = self
        pageController.delegate = self
        pageController.view.backgroundColor = .black

        addChild(pageController)
        view.addSubview(pageController.view)
        pageController.view.snp.makeConstraints { make in
            make.edges.equalToSuperview()
        }
        pageController.didMove(toParent: self)

        if let page = makePage(at: currentIndex) {
            pageController.setViewControllers([page], direction: .forward, animated: false)
        }

        let swipeDown = UISwipeGestureRecognizer(target: self, action: #selector(handleSwipeDown))
        swipeDown.direction = .down
        swipeDown.delegate = self
        view.addGestureRecognizer(swipeDown)
    }

    private func setupCloseButton() {
        var configuration = UIButton.Configuration.filled()
        configuration.image = UIImage(
            systemName: "xmark",
            withConfiguration: UIImage.SymbolConfiguration(pointSize: 14, weight: .bold)
        )
        configuration.baseBackgroundColor = UIColor.black.withAlphaComponent(0.45)
        configuration.baseForegroundColor = .white
        configuration.cornerStyle = .capsule
        closeButton.configuration = configuration
        closeButton.accessibilityLabel = localized("common.close")
        closeButton.addTarget(self, action: #selector(handleClose), for: .touchUpInside)

        view.addSubview(closeButton)
        closeButton.snp.makeConstraints { make in
            make.top.equalTo(view.safeAreaLayoutGuide).offset(12)
            make.leading.equalTo(view.safeAreaLayoutGuide).offset(16)
            make.width.height.equalTo(40)
        }
    }

    private func setupIntervalButton() {
        var configuration = UIButton.Configuration.filled()
        configuration.image = UIImage(
            systemName: "timer",
            withConfiguration: UIImage.SymbolConfiguration(pointSize: 14, weight: .bold)
        )
        configuration.baseBackgroundColor = UIColor.black.withAlphaComponent(0.45)
        configuration.baseForegroundColor = .white
        configuration.cornerStyle = .capsule
        intervalButton.configuration = configuration
        intervalButton.accessibilityIdentifier = "viewer.interval"
        intervalButton.accessibilityLabel = localized("viewer.interval.title")
        intervalButton.showsMenuAsPrimaryAction = true
        updateIntervalMenu()

        view.addSubview(intervalButton)
        intervalButton.snp.makeConstraints { make in
            make.centerY.equalTo(closeButton)
            make.leading.equalTo(closeButton.snp.trailing).offset(10)
            make.width.height.equalTo(40)
        }
    }

    private func updateIntervalMenu() {
        intervalButton.menu = UIMenu(
            title: localized("viewer.interval.title"),
            children: Self.intervalOptions.map { option in
                UIAction(
                    title: localized("viewer.interval.seconds", Int(option)),
                    state: option == slideshowInterval ? .on : .off
                ) { [weak self] _ in
                    self?.applySlideshowInterval(option)
                }
            }
        )
        intervalButton.accessibilityValue = localized(
            "viewer.interval.seconds",
            Int(slideshowInterval)
        )
    }

    /// 切换幻灯片间隔：写入本地偏好，播放中则按新间隔重新计时。
    private func applySlideshowInterval(_ interval: TimeInterval) {
        guard interval != slideshowInterval else { return }
        slideshowInterval = interval
        UserDefaults.standard.set(interval, forKey: Self.intervalKey)
        updateIntervalMenu()

        if isPlayingSlideshow {
            scheduleNextSlide()
        }
    }

    private func setupCollectionButton() {
        var configuration = UIButton.Configuration.filled()
        configuration.image = UIImage(
            systemName: "folder.badge.plus",
            withConfiguration: UIImage.SymbolConfiguration(pointSize: 14, weight: .bold)
        )
        configuration.baseBackgroundColor = UIColor.black.withAlphaComponent(0.45)
        configuration.baseForegroundColor = .white
        configuration.cornerStyle = .capsule
        collectionButton.configuration = configuration
        collectionButton.accessibilityIdentifier = "viewer.collection"
        collectionButton.accessibilityLabel = localized("collections.addPhoto")
        collectionButton.addTarget(self, action: #selector(presentAddToCollection), for: .touchUpInside)

        view.addSubview(collectionButton)
        collectionButton.snp.makeConstraints { make in
            make.top.equalTo(view.safeAreaLayoutGuide).offset(12)
            make.trailing.equalTo(view.safeAreaLayoutGuide).offset(-16)
            make.width.height.equalTo(40)
        }
    }

    /// 查看器内同样可以直接把当前图片加入收藏夹。
    @objc private func presentAddToCollection() {
        guard let photo = currentPhoto else { return }
        CollectionPicker.present(
            from: self,
            photo: photo,
            store: collectionsStore
        ) { [weak self] collection in
            self?.showFeedback(localized("collections.added", collection.name))
        }
    }

    private func setupPageLabel() {
        pageLabel.font = .appFont(
            size: 14,
            weight: .semibold,
            textStyle: .subheadline,
            maximumPointSize: 18
        )
        pageLabel.adjustsFontForContentSizeCategory = true
        pageLabel.textColor = .white
        pageLabel.textAlignment = .center
        pageLabel.backgroundColor = UIColor.black.withAlphaComponent(0.45)
        pageLabel.layer.cornerRadius = 14
        pageLabel.layer.cornerCurve = .continuous
        pageLabel.clipsToBounds = true
        pageLabel.accessibilityIdentifier = "viewer.page"
        pageLabel.isHidden = photos.count <= 1

        view.addSubview(pageLabel)
        pageLabel.snp.makeConstraints { make in
            make.top.equalTo(view.safeAreaLayoutGuide).offset(18)
            make.centerX.equalTo(view.safeAreaLayoutGuide)
            make.width.greaterThanOrEqualTo(64)
            make.height.equalTo(28)
        }
    }

    private func updatePageLabel() {
        pageLabel.text = "\(currentIndex + 1) / \(photos.count)"
        // 视觉上保留紧凑的「1 / 6」，VoiceOver 读出更完整的语义。
        pageLabel.accessibilityValue = localized(
            "viewer.page.value",
            currentIndex + 1,
            photos.count
        )
    }

    private func setupActionBar() {
        configureActionButton(
            playbackButton,
            symbol: "play.fill",
            identifier: "viewer.playback",
            action: #selector(toggleSlideshow)
        )
        playbackButton.isHidden = photos.count <= 1
        updatePlaybackAppearance()

        configureActionButton(
            favoriteButton,
            symbol: "heart",
            identifier: "viewer.favorite",
            action: #selector(toggleFavorite)
        )
        configureActionButton(
            saveButton,
            symbol: "square.and.arrow.down",
            identifier: "viewer.save",
            action: #selector(savePhoto)
        )
        configureActionButton(
            shareButton,
            symbol: "square.and.arrow.up",
            identifier: "viewer.share",
            action: #selector(sharePhoto)
        )

        actionBar.axis = .horizontal
        actionBar.alignment = .center
        actionBar.spacing = 20
        [playbackButton, favoriteButton, saveButton, shareButton].forEach(actionBar.addArrangedSubview)

        feedbackLabel.font = .appFont(
            size: 13,
            weight: .medium,
            textStyle: .footnote,
            maximumPointSize: 18
        )
        feedbackLabel.adjustsFontForContentSizeCategory = true
        feedbackLabel.textColor = .white
        feedbackLabel.textAlignment = .center
        feedbackLabel.layer.shadowColor = UIColor.black.cgColor
        feedbackLabel.layer.shadowOpacity = 0.8
        feedbackLabel.layer.shadowRadius = 3
        feedbackLabel.layer.shadowOffset = CGSize(width: 0, height: 1)
        feedbackLabel.accessibilityIdentifier = "viewer.feedback"
        feedbackLabel.isHidden = true

        view.addSubview(actionBar)
        view.addSubview(feedbackLabel)

        actionBar.snp.makeConstraints { make in
            make.centerX.equalToSuperview()
            make.bottom.equalTo(view.safeAreaLayoutGuide).offset(-20)
        }

        feedbackLabel.snp.makeConstraints { make in
            make.centerX.equalToSuperview()
            make.leading.greaterThanOrEqualTo(view.safeAreaLayoutGuide).offset(20)
            make.trailing.lessThanOrEqualTo(view.safeAreaLayoutGuide).offset(-20)
        }
    }

    private func setupStrip() {
        stripView.onSelect = { [weak self] index in
            self?.jump(to: index)
        }

        view.addSubview(stripView)
        stripView.snp.makeConstraints { make in
            make.leading.trailing.equalTo(view.safeAreaLayoutGuide).inset(16)
            make.bottom.equalTo(actionBar.snp.top).offset(-14)
            make.height.equalTo(56)
        }

        // 提示文案浮在缩略图条上方，避免遮挡。
        feedbackLabel.snp.makeConstraints { make in
            make.bottom.equalTo(stripView.snp.top).offset(-10)
        }
    }

    /// 点按缩略图直接跳到对应图片：停止幻灯片，并同步页码、收藏状态与浏览历史。
    private func jump(to index: Int) {
        guard photos.indices.contains(index), index != currentIndex else { return }
        guard let page = makePage(at: index) else { return }

        stopSlideshow()
        let direction: UIPageViewController.NavigationDirection = index > currentIndex
            ? .forward
            : .reverse
        currentIndex = index
        pageController.setViewControllers([page], direction: direction, animated: false)
        updatePageLabel()
        updateFavoriteAppearance()
        recordCurrentPhoto()
        stripView.setCurrentIndex(index, animated: true)
        onPhotoChanged?(photos[index])
    }

    private func configureActionButton(
        _ button: UIButton,
        symbol: String,
        identifier: String,
        action: Selector
    ) {
        var configuration = UIButton.Configuration.filled()
        configuration.image = UIImage(
            systemName: symbol,
            withConfiguration: UIImage.SymbolConfiguration(pointSize: 18, weight: .semibold)
        )
        configuration.baseBackgroundColor = UIColor.black.withAlphaComponent(0.45)
        configuration.baseForegroundColor = .white
        configuration.cornerStyle = .capsule
        button.configuration = configuration
        button.accessibilityIdentifier = identifier
        button.addTarget(self, action: action, for: .touchUpInside)

        button.snp.makeConstraints { make in
            make.width.height.equalTo(52)
        }
    }

    private func bindFavorites() {
        favoritesStore.favoritesPublisher
            .receive(on: RunLoop.main)
            .sink { [weak self] _ in
                self?.updateFavoriteAppearance()
            }
            .store(in: &cancellables)
    }

    private func updateFavoriteAppearance() {
        guard let photo = currentPhoto else { return }
        let isFavorite = favoritesStore.isFavorite(photo.id)
        var configuration = favoriteButton.configuration
        configuration?.image = UIImage(
            systemName: isFavorite ? "heart.fill" : "heart",
            withConfiguration: UIImage.SymbolConfiguration(pointSize: 18, weight: .semibold)
        )
        configuration?.baseForegroundColor = isFavorite ? .systemPink : .white
        favoriteButton.configuration = configuration
        favoriteButton.accessibilityLabel = localized(
            isFavorite ? "common.unfavorite" : "common.favorite"
        )
    }

    // MARK: - Slideshow

    private func observeAppLifecycle() {
        NotificationCenter.default.addObserver(
            self,
            selector: #selector(handleAppDidEnterBackground),
            name: UIApplication.didEnterBackgroundNotification,
            object: nil
        )
    }

    @objc private func handleAppDidEnterBackground() {
        stopSlideshow()
    }

    override func viewWillDisappear(_ animated: Bool) {
        super.viewWillDisappear(animated)
        stopSlideshow()

        // 关闭查看器后立刻收回横屏并转回竖屏，避免其他页面停留在横屏布局。
        AppOrientation.allowsLandscape = false
        setNeedsUpdateOfSupportedInterfaceOrientations()
        AppOrientation.rotate(to: .portrait, in: view)
    }

    @objc private func toggleSlideshow() {
        if isPlayingSlideshow {
            stopSlideshow()
        } else {
            startSlideshow()
        }
    }

    private func startSlideshow() {
        guard photos.count > 1, !isPlayingSlideshow else { return }
        isPlayingSlideshow = true
        updatePlaybackAppearance()
        scheduleNextSlide()
    }

    private func stopSlideshow() {
        guard isPlayingSlideshow else { return }
        isPlayingSlideshow = false
        slideshowTimer?.invalidate()
        slideshowTimer = nil
        updatePlaybackAppearance()
    }

    private func scheduleNextSlide() {
        slideshowTimer?.invalidate()
        slideshowTimer = Timer.scheduledTimer(
            withTimeInterval: slideshowInterval,
            repeats: false
        ) { [weak self] _ in
            self?.advanceToNextSlide()
        }
    }

    /// 自动翻到下一张，播放到末尾后回到第一张继续循环。
    private func advanceToNextSlide() {
        guard isPlayingSlideshow, photos.count > 1 else { return }

        let nextIndex = (currentIndex + 1) % photos.count
        guard let page = makePage(at: nextIndex) else { return }

        currentIndex = nextIndex
        pageController.setViewControllers(
            [page],
            direction: .forward,
            animated: true
        ) { [weak self] _ in
            guard let self, self.isPlayingSlideshow else { return }
            self.updatePageLabel()
            self.updateFavoriteAppearance()
            self.recordCurrentPhoto()
            self.stripView.setCurrentIndex(nextIndex, animated: true)
            self.onPhotoChanged?(self.photos[nextIndex])
            self.scheduleNextSlide()
        }
    }

    private func updatePlaybackAppearance() {
        var configuration = playbackButton.configuration
        configuration?.image = UIImage(
            systemName: isPlayingSlideshow ? "pause.fill" : "play.fill",
            withConfiguration: UIImage.SymbolConfiguration(pointSize: 18, weight: .semibold)
        )
        playbackButton.configuration = configuration
        playbackButton.accessibilityLabel = localized(
            isPlayingSlideshow ? "viewer.pause" : "viewer.play"
        )
    }

    @objc private func toggleFavorite() {
        guard let photo = currentPhoto else { return }
        UIImpactFeedbackGenerator(style: .light).impactOccurred()
        favoritesStore.toggle(photo)
    }

    /// 长按画面直接收藏 / 取消收藏：给出更明确的触感与提示文案，省去移到底部按钮。
    private func toggleFavoriteFromLongPress(_ photo: Photo) {
        UIImpactFeedbackGenerator(style: .medium).impactOccurred()
        favoritesStore.toggle(photo)
        showFeedback(
            localized(
                favoritesStore.isFavorite(photo.id) ? "viewer.favorited" : "viewer.unfavorited"
            )
        )
    }

    @objc private func savePhoto() {
        guard let photo = currentPhoto, beginExport() else { return }
        showFeedback(localized("detail.saving"))

        Task { [weak self] in
            guard let self else { return }
            defer { self.endExport() }

            do {
                let image = try await self.exportService.downloadOriginal(for: photo)
                try await self.exportService.saveToPhotoLibrary(image)
                self.showFeedback(localized("detail.saved"))
            } catch {
                self.presentExportError(error)
            }
        }
    }

    @objc private func sharePhoto() {
        guard let photo = currentPhoto, beginExport() else { return }

        Task { [weak self] in
            guard let self else { return }
            defer { self.endExport() }

            do {
                let image = try await self.exportService.downloadOriginal(for: photo)
                self.presentShareSheet(with: image)
            } catch {
                self.presentExportError(error)
            }
        }
    }

    private func beginExport() -> Bool {
        guard !isExporting else { return false }
        isExporting = true
        setActionButtonsEnabled(false)
        return true
    }

    private func endExport() {
        isExporting = false
        setActionButtonsEnabled(true)
    }

    private func setActionButtonsEnabled(_ enabled: Bool) {
        favoriteButton.isEnabled = enabled
        saveButton.isEnabled = enabled
        shareButton.isEnabled = enabled
    }

    private func showFeedback(_ message: String) {
        feedbackLabel.text = message
        feedbackLabel.isHidden = false

        feedbackHideWorkItem?.cancel()
        let workItem = DispatchWorkItem { [weak self] in
            self?.feedbackLabel.isHidden = true
        }
        feedbackHideWorkItem = workItem
        DispatchQueue.main.asyncAfter(deadline: .now() + 2.5, execute: workItem)
    }

    private func presentShareSheet(with image: UIImage) {
        let activityViewController = UIActivityViewController(
            activityItems: [image],
            applicationActivities: nil
        )
        activityViewController.popoverPresentationController?.sourceView = view
        activityViewController.popoverPresentationController?.sourceRect = view.bounds
        present(activityViewController, animated: true)
    }

    private func presentExportError(_ error: Error) {
        let message = (error as? LocalizedError)?.errorDescription ?? error.localizedDescription
        let alert = UIAlertController(
            title: localized("common.actionFailed"),
            message: message,
            preferredStyle: .alert
        )

        if let exportError = error as? PhotoExportError, case .permissionDenied = exportError {
            alert.addAction(UIAlertAction(title: localized("common.settings"), style: .default) { _ in
                guard let url = URL(string: UIApplication.openSettingsURLString) else { return }
                UIApplication.shared.open(url)
            })
        }

        alert.addAction(UIAlertAction(title: localized("common.ok"), style: .cancel))
        present(alert, animated: true)
    }

    private func makePage(at index: Int) -> PhotoViewerPageViewController? {
        guard photos.indices.contains(index) else { return nil }
        let photo = photos[index]
        let page = PhotoViewerPageViewController(photo: photo)
        page.onSingleTap = { [weak self] in
            self?.toggleChrome()
        }
        page.onLongPress = { [weak self] in
            self?.toggleFavoriteFromLongPress(photo)
        }
        return page
    }

    /// 单击画面隐藏 / 恢复页码、关闭与操作按钮，获得更沉浸的查看体验。
    private func toggleChrome() {
        isChromeHidden.toggle()
        let hidden = isChromeHidden
        let chromeViews: [UIView] = [
            closeButton,
            intervalButton,
            collectionButton,
            pageLabel,
            stripView,
            actionBar
        ]
        chromeViews.forEach { $0.isUserInteractionEnabled = !hidden }

        if hidden {
            feedbackHideWorkItem?.cancel()
            feedbackLabel.isHidden = true
        }

        UIView.animate(withDuration: 0.2, animations: {
            chromeViews.forEach { $0.alpha = hidden ? 0 : 1 }
        }, completion: { _ in
            self.closeButton.isHidden = hidden
            self.intervalButton.isHidden = hidden
            self.collectionButton.isHidden = hidden
            self.pageLabel.isHidden = hidden || self.photos.count <= 1
            self.stripView.isHidden = hidden || self.photos.count <= 1
            self.actionBar.isHidden = hidden
        })
    }

    @objc private func handleClose() {
        dismiss(animated: true)
    }

    @objc private func handleSwipeDown() {
        guard (currentPage?.isZoomed ?? false) == false else { return }
        dismiss(animated: true)
    }
}

extension PhotoViewerViewController: UIPageViewControllerDataSource {

    func pageViewController(
        _ pageViewController: UIPageViewController,
        viewControllerBefore viewController: UIViewController
    ) -> UIViewController? {
        guard
            let page = viewController as? PhotoViewerPageViewController,
            let index = photos.firstIndex(where: { $0.id == page.photo.id }),
            index > 0
        else { return nil }
        return makePage(at: index - 1)
    }

    func pageViewController(
        _ pageViewController: UIPageViewController,
        viewControllerAfter viewController: UIViewController
    ) -> UIViewController? {
        guard
            let page = viewController as? PhotoViewerPageViewController,
            let index = photos.firstIndex(where: { $0.id == page.photo.id }),
            index < photos.count - 1
        else { return nil }
        return makePage(at: index + 1)
    }
}

extension PhotoViewerViewController: UIPageViewControllerDelegate {

    func pageViewController(
        _ pageViewController: UIPageViewController,
        didFinishAnimating finished: Bool,
        previousViewControllers: [UIViewController],
        transitionCompleted completed: Bool
    ) {
        guard
            completed,
            let page = pageViewController.viewControllers?.first as? PhotoViewerPageViewController,
            let index = photos.firstIndex(where: { $0.id == page.photo.id })
        else { return }
        // 手动翻页后停止幻灯片，把节奏交回用户。
        stopSlideshow()
        currentIndex = index
        updatePageLabel()
        updateFavoriteAppearance()
        recordCurrentPhoto()
        stripView.setCurrentIndex(index, animated: true)
        onPhotoChanged?(photos[index])
    }
}

extension PhotoViewerViewController: UIGestureRecognizerDelegate {

    /// 允许下滑手势与页面内滚动视图的拖动手势同时识别，未放大时才能下滑关闭。
    func gestureRecognizer(
        _ gestureRecognizer: UIGestureRecognizer,
        shouldRecognizeSimultaneouslyWith otherGestureRecognizer: UIGestureRecognizer
    ) -> Bool {
        true
    }
}

/// 单页大图：负责缩放与双击交互，翻页由外层的 PageViewController 管理。
private final class PhotoViewerPageViewController: UIViewController {

    let photo: Photo
    var onSingleTap: (() -> Void)?
    /// 长按画面：由外层处理收藏切换。
    var onLongPress: (() -> Void)?

    private let scrollView = UIScrollView()
    private let imageView = UIImageView()
    private let retryButton = UIButton(type: .system)

    var isZoomed: Bool { scrollView.zoomScale > 1.01 }

    init(photo: Photo) {
        self.photo = photo
        super.init(nibName: nil, bundle: nil)
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .black
        setupScrollView()
        loadImage()
    }

    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        if scrollView.zoomScale == 1 {
            imageView.frame = scrollView.bounds
            scrollView.contentSize = scrollView.bounds.size
        }
    }

    private func setupScrollView() {
        scrollView.delegate = self
        scrollView.minimumZoomScale = 1
        scrollView.maximumZoomScale = 4
        scrollView.showsHorizontalScrollIndicator = false
        scrollView.showsVerticalScrollIndicator = false
        scrollView.contentInsetAdjustmentBehavior = .never
        scrollView.backgroundColor = .black

        imageView.contentMode = .scaleAspectFit
        imageView.clipsToBounds = true
        imageView.accessibilityIdentifier = "viewer.image"

        view.addSubview(scrollView)
        scrollView.addSubview(imageView)

        scrollView.snp.makeConstraints { make in
            make.edges.equalToSuperview()
        }

        let doubleTap = UITapGestureRecognizer(target: self, action: #selector(handleDoubleTap(_:)))
        doubleTap.numberOfTapsRequired = 2
        scrollView.addGestureRecognizer(doubleTap)

        // 长按收藏：与缩放、拖动手势并行识别，按住时的轻微位移不会打断识别。
        let longPress = UILongPressGestureRecognizer(
            target: self,
            action: #selector(handleLongPress(_:))
        )
        longPress.minimumPressDuration = 0.4
        longPress.delegate = self
        scrollView.addGestureRecognizer(longPress)

        // 单击要等长按失败再响应，否则长按松手时会把控件一起隐藏。
        let singleTap = UITapGestureRecognizer(target: self, action: #selector(handleSingleTap))
        singleTap.require(toFail: doubleTap)
        singleTap.require(toFail: longPress)
        scrollView.addGestureRecognizer(singleTap)

        var retryConfiguration = UIButton.Configuration.filled()
        retryConfiguration.image = UIImage(
            systemName: "arrow.clockwise",
            withConfiguration: UIImage.SymbolConfiguration(pointSize: 18, weight: .semibold)
        )
        retryConfiguration.baseBackgroundColor = UIColor.black.withAlphaComponent(0.45)
        retryConfiguration.baseForegroundColor = .white
        retryConfiguration.cornerStyle = .capsule
        retryButton.configuration = retryConfiguration
        retryButton.accessibilityIdentifier = "viewer.retry"
        retryButton.accessibilityLabel = localized("photos.imageRetry")
        retryButton.isHidden = true
        retryButton.addTarget(self, action: #selector(handleRetry), for: .touchUpInside)

        view.addSubview(retryButton)
        retryButton.snp.makeConstraints { make in
            make.center.equalToSuperview()
            make.size.equalTo(48)
        }
    }

    @objc private func handleSingleTap() {
        onSingleTap?()
    }

    @objc private func handleLongPress(_ gesture: UILongPressGestureRecognizer) {
        guard gesture.state == .began else { return }
        onLongPress?()
    }

    private func loadImage() {
        retryButton.isHidden = true
        imageView.kf.indicatorType = .activity
        imageView.kf.setImage(
            with: photo.previewURL,
            options: [.transition(.fade(0.2))]
        ) { [weak self] result in
            guard let self else { return }
            if case .failure = result {
                self.retryButton.isHidden = false
            }
        }
    }

    @objc private func handleRetry() {
        loadImage()
    }

    @objc private func handleDoubleTap(_ gesture: UITapGestureRecognizer) {
        if scrollView.zoomScale > 1.05 {
            scrollView.setZoomScale(1, animated: true)
            return
        }

        let location = gesture.location(in: imageView)
        let size = CGSize(
            width: scrollView.bounds.width / 2.5,
            height: scrollView.bounds.height / 2.5
        )
        let zoomRect = CGRect(
            x: location.x - size.width / 2,
            y: location.y - size.height / 2,
            width: size.width,
            height: size.height
        )
        scrollView.zoom(to: zoomRect, animated: true)
    }
}

extension PhotoViewerPageViewController: UIGestureRecognizerDelegate {

    /// 允许长按与滚动视图的拖动、缩放手势同时识别，避免按住时被缩放手势抢走。
    func gestureRecognizer(
        _ gestureRecognizer: UIGestureRecognizer,
        shouldRecognizeSimultaneouslyWith otherGestureRecognizer: UIGestureRecognizer
    ) -> Bool {
        true
    }
}

extension PhotoViewerPageViewController: UIScrollViewDelegate {

    func viewForZooming(in scrollView: UIScrollView) -> UIView? {
        imageView
    }

    func scrollViewDidZoom(_ scrollView: UIScrollView) {
        let horizontalInset = max((scrollView.bounds.width - scrollView.contentSize.width) / 2, 0)
        let verticalInset = max((scrollView.bounds.height - scrollView.contentSize.height) / 2, 0)
        scrollView.contentInset = UIEdgeInsets(
            top: verticalInset,
            left: horizontalInset,
            bottom: verticalInset,
            right: horizontalInset
        )
    }
}
