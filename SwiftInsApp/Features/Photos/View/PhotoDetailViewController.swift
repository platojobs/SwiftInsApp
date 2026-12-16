import Combine
import Kingfisher
import SafariServices
import SnapKit
import UIKit

final class PhotoDetailViewController: BaseViewController {

    private var viewModel: PhotoDetailViewModel
    private let favoritesStore: any FavoritesStoring
    private let collectionsStore: any CollectionsStoring
    private let exportService: any PhotoExporting
    private let historyStore: any BrowsingHistoryStoring
    private let contextPhotos: [Photo]
    private var cancellables = Set<AnyCancellable>()
    private var viewModelCancellables = Set<AnyCancellable>()
    private var isExporting = false
    private var feedbackHideWorkItem: DispatchWorkItem?

    private let imageView = UIImageView()
    private let infoCard = CardView()
    private let authorButton = UIButton(type: .system)
    private let metaLabel = UILabel()
    private let statusLabel = UILabel()
    private let detailRetryButton = UIButton(type: .system)
    private let saveButton = UIButton(type: .system)
    private let openButton = UIButton(type: .system)
    private let expandButton = UIButton(type: .custom)
    private let expandBadge = UIView()
    private let expandIcon = UIImageView()
    private let imageRetryButton = UIButton(type: .system)
    private let feedbackLabel = UILabel()
    private lazy var favoriteButton = UIBarButtonItem(
        image: UIImage(systemName: "heart"),
        style: .plain,
        target: self,
        action: #selector(toggleFavorite)
    )
    private lazy var shareButton = UIBarButtonItem(
        image: UIImage(systemName: "square.and.arrow.up"),
        style: .plain,
        target: self,
        action: #selector(sharePhoto)
    )
    private lazy var collectionButton = UIBarButtonItem(
        image: UIImage(systemName: "folder.badge.plus"),
        style: .plain,
        target: self,
        action: #selector(presentAddToCollection)
    )

    init(
        photo: Photo,
        favoritesStore: any FavoritesStoring = FavoritesStore.shared,
        collectionsStore: any CollectionsStoring = CollectionsStore.shared,
        exportService: any PhotoExporting = PhotoExportService(),
        historyStore: any BrowsingHistoryStoring = BrowsingHistoryStore.shared,
        contextPhotos: [Photo] = []
    ) {
        self.viewModel = PhotoDetailViewModel(photo: photo)
        self.favoritesStore = favoritesStore
        self.collectionsStore = collectionsStore
        self.exportService = exportService
        self.historyStore = historyStore
        self.contextPhotos = contextPhotos
        super.init(nibName: nil, bundle: nil)
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        title = localized("detail.title")
        setupNavigationItems()
        setupViews()
        setupSwipeGestures()
        bindViewModel()
        bindFavorites()
        render(viewModel.photo)
        historyStore.record(viewModel.photo)

        Task { [weak self] in
            await self?.viewModel.load()
        }
    }

    private func setupNavigationItems() {
        shareButton.accessibilityLabel = localized("common.share")
        collectionButton.accessibilityIdentifier = "addToCollection"
        collectionButton.accessibilityLabel = localized("collections.addPhoto")
        navigationItem.rightBarButtonItems = [favoriteButton, shareButton, collectionButton]
        updateFavoriteAppearance()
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
        let isFavorite = favoritesStore.isFavorite(viewModel.photo.id)
        let configuration = UIImage.SymbolConfiguration(pointSize: 17, weight: .semibold)
        let symbol = isFavorite ? "heart.fill" : "heart"
        favoriteButton.image = UIImage(systemName: symbol, withConfiguration: configuration)
        favoriteButton.tintColor = isFavorite ? .systemPink : AppTheme.secondaryText
        favoriteButton.accessibilityLabel = localized(
            isFavorite ? "common.unfavorite" : "common.favorite"
        )
    }

    @objc private func toggleFavorite() {
        UIImpactFeedbackGenerator(style: .light).impactOccurred()
        favoritesStore.toggle(viewModel.photo)
    }

    private func setupViews() {
        imageView.contentMode = .scaleAspectFill
        imageView.clipsToBounds = true
        imageView.backgroundColor = AppTheme.cardBackground
        imageView.layer.cornerRadius = AppTheme.Metrics.cardRadius
        imageView.layer.cornerCurve = .continuous
        imageView.kf.indicatorType = .activity

        var authorConfiguration = UIButton.Configuration.plain()
        authorConfiguration.baseForegroundColor = AppTheme.primaryText
        authorConfiguration.contentInsets = .zero
        authorConfiguration.image = UIImage(
            systemName: "chevron.right",
            withConfiguration: UIImage.SymbolConfiguration(pointSize: 12, weight: .semibold)
        )
        authorConfiguration.imagePlacement = .trailing
        authorConfiguration.imagePadding = 8
        authorConfiguration.titleAlignment = .leading
        authorConfiguration.titleTextAttributesTransformer = UIConfigurationTextAttributesTransformer { incoming in
            var outgoing = incoming
            outgoing.font = .appFont(
                size: 20,
                weight: .semibold,
                textStyle: .title3,
                maximumPointSize: 26
            )
            return outgoing
        }
        authorButton.configuration = authorConfiguration
        authorButton.contentHorizontalAlignment = .leading
        authorButton.accessibilityIdentifier = "authorLink"
        authorButton.addTarget(self, action: #selector(openAuthorPhotos), for: .touchUpInside)

        metaLabel.font = .appFont(
            size: 14,
            textStyle: .subheadline,
            maximumPointSize: 20
        )
        metaLabel.adjustsFontForContentSizeCategory = true
        metaLabel.textColor = AppTheme.secondaryText
        metaLabel.numberOfLines = 0
        metaLabel.accessibilityIdentifier = "detail.meta"

        statusLabel.font = .appFont(
            size: 13,
            textStyle: .footnote,
            maximumPointSize: 18
        )
        statusLabel.adjustsFontForContentSizeCategory = true
        statusLabel.textColor = .systemOrange
        statusLabel.numberOfLines = 0
        statusLabel.isHidden = true

        expandButton.accessibilityLabel = localized("detail.fullScreen")
        expandButton.addTarget(self, action: #selector(openViewer), for: .touchUpInside)

        expandBadge.backgroundColor = UIColor.black.withAlphaComponent(0.35)
        expandBadge.layer.cornerRadius = 15
        expandBadge.layer.cornerCurve = .continuous
        expandBadge.isUserInteractionEnabled = false

        expandIcon.image = UIImage(systemName: "arrow.up.left.and.arrow.down.right")
        expandIcon.tintColor = .white
        expandIcon.contentMode = .scaleAspectFit

        expandBadge.addSubview(expandIcon)
        expandButton.addSubview(expandBadge)

        var retryConfiguration = UIButton.Configuration.filled()
        retryConfiguration.image = UIImage(
            systemName: "arrow.clockwise",
            withConfiguration: UIImage.SymbolConfiguration(pointSize: 16, weight: .semibold)
        )
        retryConfiguration.baseBackgroundColor = UIColor.black.withAlphaComponent(0.45)
        retryConfiguration.baseForegroundColor = .white
        retryConfiguration.cornerStyle = .capsule
        imageRetryButton.configuration = retryConfiguration
        imageRetryButton.accessibilityIdentifier = "detail.imageRetry"
        imageRetryButton.accessibilityLabel = localized("photos.imageRetry")
        imageRetryButton.isHidden = true
        imageRetryButton.addTarget(self, action: #selector(retryImageLoad), for: .touchUpInside)

        var saveConfiguration = UIButton.Configuration.filled()
        saveConfiguration.title = localized("detail.save")
        saveConfiguration.image = UIImage(systemName: "square.and.arrow.down")
        saveConfiguration.imagePlacement = .leading
        saveConfiguration.imagePadding = 6
        saveConfiguration.baseBackgroundColor = AppTheme.accent
        saveConfiguration.cornerStyle = .large
        saveConfiguration.titleTextAttributesTransformer = UIConfigurationTextAttributesTransformer { incoming in
            var outgoing = incoming
            outgoing.font = .appFont(
                size: 16,
                weight: .semibold,
                textStyle: .callout,
                maximumPointSize: 20
            )
            return outgoing
        }
        saveConfiguration.preferredSymbolConfigurationForImage = UIImage.SymbolConfiguration(pointSize: 15, weight: .semibold)
        saveButton.configuration = saveConfiguration
        saveButton.addTarget(self, action: #selector(saveToLibrary), for: .touchUpInside)

        var openConfiguration = UIButton.Configuration.tinted()
        openConfiguration.title = localized("detail.viewOriginal")
        openConfiguration.image = UIImage(systemName: "safari")
        openConfiguration.imagePlacement = .leading
        openConfiguration.imagePadding = 6
        openConfiguration.baseForegroundColor = AppTheme.accent
        openConfiguration.cornerStyle = .large
        openConfiguration.titleTextAttributesTransformer = UIConfigurationTextAttributesTransformer { incoming in
            var outgoing = incoming
            outgoing.font = .appFont(
                size: 16,
                weight: .semibold,
                textStyle: .callout,
                maximumPointSize: 20
            )
            return outgoing
        }
        openConfiguration.preferredSymbolConfigurationForImage = UIImage.SymbolConfiguration(pointSize: 15, weight: .semibold)
        openButton.configuration = openConfiguration
        openButton.addTarget(self, action: #selector(openOriginal), for: .touchUpInside)

        let actionStack = UIStackView(arrangedSubviews: [saveButton, openButton])
        actionStack.axis = .horizontal
        actionStack.distribution = .fillEqually
        actionStack.spacing = 12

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
        feedbackLabel.isHidden = true
        feedbackLabel.accessibilityIdentifier = "detail.feedback"

        var detailRetryConfiguration = UIButton.Configuration.plain()
        detailRetryConfiguration.title = localized("common.retry")
        detailRetryConfiguration.image = UIImage(systemName: "arrow.clockwise")
        detailRetryConfiguration.imagePlacement = .leading
        detailRetryConfiguration.imagePadding = 6
        detailRetryConfiguration.baseForegroundColor = AppTheme.accent
        detailRetryConfiguration.contentInsets = .zero
        detailRetryConfiguration.titleTextAttributesTransformer = UIConfigurationTextAttributesTransformer { incoming in
            var outgoing = incoming
            outgoing.font = .appFont(
                size: 14,
                weight: .semibold,
                textStyle: .subheadline,
                maximumPointSize: 18
            )
            return outgoing
        }
        detailRetryButton.configuration = detailRetryConfiguration
        detailRetryButton.contentHorizontalAlignment = .leading
        detailRetryButton.accessibilityIdentifier = "detail.retry"
        detailRetryButton.isHidden = true
        detailRetryButton.addTarget(self, action: #selector(retryDetail), for: .touchUpInside)

        let infoStack = UIStackView(
            arrangedSubviews: [authorButton, metaLabel, statusLabel, detailRetryButton]
        )
        infoStack.axis = .vertical
        infoStack.spacing = 8
        infoCard.addSubview(infoStack)

        view.addSubview(imageView)
        view.addSubview(expandButton)
        view.addSubview(imageRetryButton)
        view.addSubview(infoCard)
        view.addSubview(actionStack)
        view.addSubview(feedbackLabel)

        imageView.snp.makeConstraints { make in
            make.top.equalTo(view.safeAreaLayoutGuide).offset(12)
            make.leading.trailing.equalToSuperview().inset(AppTheme.Metrics.screenPadding)
            make.height.equalTo(imageView.snp.width).multipliedBy(0.68)
        }

        expandButton.snp.makeConstraints { make in
            make.edges.equalTo(imageView)
        }

        imageRetryButton.snp.makeConstraints { make in
            make.center.equalTo(imageView)
            make.size.equalTo(44)
        }

        expandBadge.snp.makeConstraints { make in
            make.trailing.bottom.equalToSuperview().inset(10)
            make.width.height.equalTo(30)
        }

        expandIcon.snp.makeConstraints { make in
            make.center.equalToSuperview()
            make.width.height.equalTo(15)
        }

        infoStack.snp.makeConstraints { make in
            make.edges.equalToSuperview().inset(16)
        }

        infoCard.snp.makeConstraints { make in
            make.top.equalTo(imageView.snp.bottom).offset(16)
            make.leading.trailing.equalToSuperview().inset(AppTheme.Metrics.screenPadding)
        }

        actionStack.snp.makeConstraints { make in
            make.top.equalTo(infoCard.snp.bottom).offset(20)
            make.leading.trailing.equalToSuperview().inset(AppTheme.Metrics.screenPadding)
            make.height.equalTo(50)
        }

        feedbackLabel.snp.makeConstraints { make in
            make.top.equalTo(actionStack.snp.bottom).offset(12)
            make.leading.trailing.equalToSuperview().inset(AppTheme.Metrics.screenPadding)
        }
    }

    private func setupSwipeGestures() {
        let pan = UIPanGestureRecognizer(target: self, action: #selector(handleHorizontalPan(_:)))
        pan.delegate = self
        pan.cancelsTouchesInView = false
        view.addGestureRecognizer(pan)
    }

    @objc private func handleHorizontalPan(_ gesture: UIPanGestureRecognizer) {
        guard gesture.state == .ended else { return }
        let translation = gesture.translation(in: view)
        guard abs(translation.x) > 60, abs(translation.x) > abs(translation.y) else { return }
        showAdjacentPhoto(offset: translation.x < 0 ? 1 : -1)
    }

    /// 在当前位置切换到同一来源列表中的上一张 / 下一张，返回时仍直接回到列表。
    private func showAdjacentPhoto(offset: Int) {
        guard
            !contextPhotos.isEmpty,
            let currentIndex = contextPhotos.firstIndex(where: { $0.id == viewModel.photo.id }),
            contextPhotos.indices.contains(currentIndex + offset)
        else { return }

        display(contextPhotos[currentIndex + offset])
    }

    /// 展示指定图片：更新 ViewModel、界面与浏览历史，并异步刷新详情信息。
    private func display(_ photo: Photo) {
        viewModel = PhotoDetailViewModel(photo: photo)
        bindViewModel()
        render(photo)
        updateFavoriteAppearance()
        historyStore.record(photo)

        Task { [weak self] in
            await self?.viewModel.load()
        }
    }

    private func bindViewModel() {
        viewModelCancellables.removeAll()

        viewModel.$photo
            .receive(on: RunLoop.main)
            .sink { [weak self] photo in
                self?.render(photo)
            }
            .store(in: &viewModelCancellables)

        viewModel.$errorMessage
            .receive(on: RunLoop.main)
            .sink { [weak self] message in
                self?.statusLabel.text = message
                self?.statusLabel.isHidden = message == nil
                self?.detailRetryButton.isHidden = message == nil
            }
            .store(in: &viewModelCancellables)
    }

    @objc private func retryDetail() {
        Task { [weak self] in
            await self?.viewModel.load()
        }
    }

    private func render(_ photo: Photo) {
        authorButton.configuration?.title = photo.author
        metaLabel.text = localized("detail.metaFormat", photo.resolutionText, photo.id)
        imageRetryButton.isHidden = true
        imageView.kf.setImage(
            with: photo.previewURL,
            options: [.transition(.fade(0.25))]
        ) { [weak self] result in
            guard let self, self.viewModel.photo.id == photo.id else { return }
            if case .failure = result {
                self.imageRetryButton.isHidden = false
            }
        }
    }

    @objc private func retryImageLoad() {
        render(viewModel.photo)
    }

    @objc private func openOriginal() {
        let safari = SFSafariViewController(url: viewModel.photo.downloadUrl)
        safari.preferredControlTintColor = AppTheme.accent
        present(safari, animated: true)
    }

    @objc private func openAuthorPhotos() {
        let controller = PhotoSearchViewController(
            favoritesStore: favoritesStore,
            initialQuery: viewModel.photo.author
        )
        navigationController?.pushViewController(controller, animated: true)
    }

    /// 详情页的「添加到收藏夹」入口：列出已有收藏夹，也可以就地新建一个。
    @objc private func presentAddToCollection() {
        let photo = viewModel.photo
        let sheet = UIAlertController(
            title: localized("collections.addPhoto"),
            message: nil,
            preferredStyle: .actionSheet
        )

        collectionsStore.collections.forEach { collection in
            sheet.addAction(UIAlertAction(title: collection.name, style: .default) { [weak self] _ in
                self?.add(photo, to: collection)
            })
        }

        sheet.addAction(UIAlertAction(title: localized("collections.create"), style: .default) { [weak self] _ in
            self?.presentCreateCollection(with: photo)
        })
        sheet.addAction(UIAlertAction(title: localized("common.cancel"), style: .cancel))

        if let popover = sheet.popoverPresentationController {
            popover.sourceView = view
            popover.sourceRect = view.bounds
        }
        present(sheet, animated: true)
    }

    private func presentCreateCollection(with photo: Photo) {
        let alert = UIAlertController(
            title: localized("collections.create"),
            message: nil,
            preferredStyle: .alert
        )
        alert.addTextField { field in
            field.placeholder = localized("collections.namePlaceholder")
            field.clearButtonMode = .whileEditing
        }
        alert.addAction(UIAlertAction(title: localized("common.cancel"), style: .cancel))
        alert.addAction(UIAlertAction(title: localized("collections.createAction"), style: .default) { [weak self, weak alert] _ in
            let name = alert?.textFields?.first?.text?
                .trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            guard let self, !name.isEmpty else { return }
            let collection = self.collectionsStore.create(name: name)
            self.add(photo, to: collection)
        })
        present(alert, animated: true)
    }

    private func add(_ photo: Photo, to collection: PhotoCollection) {
        collectionsStore.add(photo, to: collection.id)
        UINotificationFeedbackGenerator().notificationOccurred(.success)
        showFeedback(localized("collections.added", collection.name))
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

    @objc private func openViewer() {
        let photos = contextPhotos.isEmpty ? [viewModel.photo] : contextPhotos
        let index = photos.firstIndex(where: { $0.id == viewModel.photo.id }) ?? 0
        let viewer = PhotoViewerViewController(
            photos: photos,
            initialIndex: index,
            favoritesStore: favoritesStore,
            exportService: exportService,
            historyStore: historyStore
        )
        viewer.onPhotoChanged = { [weak self] photo in
            guard let self, self.viewModel.photo.id != photo.id else { return }
            self.display(photo)
        }
        viewer.modalPresentationStyle = .fullScreen
        viewer.modalTransitionStyle = .crossDissolve
        present(viewer, animated: true)
    }

    @objc private func saveToLibrary() {
        guard beginExport() else { return }

        feedbackLabel.isHidden = true
        var configuration = saveButton.configuration
        configuration?.showsActivityIndicator = true
        configuration?.title = localized("detail.saving")
        saveButton.configuration = configuration
        saveButton.isEnabled = false

        Task { [weak self] in
            guard let self else { return }
            defer { self.finishExport() }

            do {
                let image = try await exportService.downloadOriginal(for: viewModel.photo)
                try await exportService.saveToPhotoLibrary(image)
                feedbackLabel.text = localized("detail.saved")
                feedbackLabel.isHidden = false
            } catch {
                presentExportError(error)
            }
        }
    }

    @objc private func sharePhoto() {
        guard beginExport() else { return }

        Task { [weak self] in
            guard let self else { return }
            defer { endExport() }

            do {
                let image = try await exportService.downloadOriginal(for: viewModel.photo)
                presentShareSheet(with: image)
            } catch {
                presentExportError(error)
            }
        }
    }

    private func beginExport() -> Bool {
        guard !isExporting else { return false }
        isExporting = true
        shareButton.isEnabled = false
        return true
    }

    private func endExport() {
        isExporting = false
        shareButton.isEnabled = true
    }

    private func finishExport() {
        endExport()

        var configuration = saveButton.configuration
        configuration?.showsActivityIndicator = false
        configuration?.title = localized("detail.save")
        saveButton.configuration = configuration
        saveButton.isEnabled = true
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
}

extension PhotoDetailViewController: UIGestureRecognizerDelegate {

    /// 允许与导航控制器自身的边缘手势同时识别，右滑切换图片不会被系统返回手势吞掉。
    func gestureRecognizer(
        _ gestureRecognizer: UIGestureRecognizer,
        shouldRecognizeSimultaneouslyWith otherGestureRecognizer: UIGestureRecognizer
    ) -> Bool {
        true
    }
}
