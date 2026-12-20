import Combine
import Kingfisher
import SafariServices
import SnapKit
import UIKit

final class PhotoDetailViewController: BaseViewController {

    private var viewModel: PhotoDetailViewModel
    private let favoritesStore: any FavoritesStoring
    private let collectionsStore: any CollectionsStoring
    private let followedAuthorsStore: any FollowedAuthorsStoring
    private let exportService: any PhotoExporting
    private let historyStore: any BrowsingHistoryStoring
    private let contextPhotos: [Photo]
    private var cancellables = Set<AnyCancellable>()
    private var viewModelCancellables = Set<AnyCancellable>()
    private var isExporting = false
    private var feedbackHideWorkItem: DispatchWorkItem?

    private let imageView = UIImageView()
    private let scrollView = UIScrollView()
    private let contentView = UIView()
    private let contentStack = UIStackView()
    private let authorWorks = AuthorWorksCarousel(title: localized("detail.moreFromAuthor"))
    /// 相似图片：按比例、尺寸与作者从目录里挑出的相近作品。
    private let similarPhotos = AuthorWorksCarousel(
        title: localized("detail.similarPhotos"),
        identifier: "detail.similarPhotos"
    )
    private let catalogStore: AuthorCatalogStore
    private let infoCard = CardView()
    /// 主色板：从展示图里提取的高频颜色，点按色块可复制色值。
    private let paletteCard = CardView()
    private let paletteStack = UIStackView()
    private var paletteColors: [PaletteColor] = []
    private let authorButton = UIButton(type: .system)
    private let metaLabel = UILabel()
    private let statusLabel = UILabel()
    private let detailRetryButton = UIButton(type: .system)
    private let saveButton = UIButton(type: .system)
    private let openButton = UIButton(type: .system)
    private let copyLinkButton = UIButton(type: .system)
    private let copyInfoButton = UIButton(type: .system)
    private let wallpaperButton = UIButton(type: .system)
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
        catalogStore: AuthorCatalogStore = .shared,
        followedAuthorsStore: (any FollowedAuthorsStoring)? = nil,
        contextPhotos: [Photo] = []
    ) {
        self.viewModel = PhotoDetailViewModel(photo: photo)
        self.favoritesStore = favoritesStore
        self.collectionsStore = collectionsStore
        self.followedAuthorsStore = followedAuthorsStore ?? FollowedAuthorsStore.shared
        self.exportService = exportService
        self.historyStore = historyStore
        self.catalogStore = catalogStore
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
        bindFollowState()
        render(viewModel.photo)
        historyStore.record(viewModel.photo)
        loadCatalogSections()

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
        authorButton.menu = makeAuthorMenu()
        authorButton.showsMenuAsPrimaryAction = false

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

        var copyConfiguration = UIButton.Configuration.plain()
        copyConfiguration.title = localized("detail.copyLink")
        copyConfiguration.image = UIImage(systemName: "link")
        copyConfiguration.imagePlacement = .leading
        copyConfiguration.imagePadding = 6
        copyConfiguration.baseForegroundColor = AppTheme.accent
        copyConfiguration.contentInsets = .zero
        copyConfiguration.titleTextAttributesTransformer = UIConfigurationTextAttributesTransformer { incoming in
            var outgoing = incoming
            outgoing.font = .appFont(
                size: 14,
                weight: .semibold,
                textStyle: .subheadline,
                maximumPointSize: 18
            )
            return outgoing
        }
        copyLinkButton.configuration = copyConfiguration
        copyLinkButton.contentHorizontalAlignment = .leading
        copyLinkButton.accessibilityIdentifier = "detail.copyLink"
        copyLinkButton.addTarget(self, action: #selector(copyLink), for: .touchUpInside)

        var copyInfoConfiguration = UIButton.Configuration.plain()
        copyInfoConfiguration.image = UIImage(
            systemName: "doc.on.doc",
            withConfiguration: UIImage.SymbolConfiguration(pointSize: 16, weight: .semibold)
        )
        copyInfoConfiguration.baseForegroundColor = AppTheme.accent
        copyInfoConfiguration.contentInsets = .zero
        copyInfoButton.configuration = copyInfoConfiguration
        copyInfoButton.accessibilityIdentifier = "detail.copyInfo"
        copyInfoButton.accessibilityLabel = localized("detail.copyInfo")
        copyInfoButton.addTarget(self, action: #selector(copyPhotoInfo), for: .touchUpInside)

        var wallpaperConfiguration = UIButton.Configuration.plain()
        wallpaperConfiguration.title = localized("wallpaper.entry")
        wallpaperConfiguration.image = UIImage(systemName: "crop")
        wallpaperConfiguration.imagePlacement = .leading
        wallpaperConfiguration.imagePadding = 6
        wallpaperConfiguration.baseForegroundColor = AppTheme.accent
        wallpaperConfiguration.contentInsets = .zero
        wallpaperConfiguration.titleTextAttributesTransformer = UIConfigurationTextAttributesTransformer { incoming in
            var outgoing = incoming
            outgoing.font = .appFont(
                size: 14,
                weight: .semibold,
                textStyle: .subheadline,
                maximumPointSize: 18
            )
            return outgoing
        }
        wallpaperButton.configuration = wallpaperConfiguration
        wallpaperButton.contentHorizontalAlignment = .trailing
        wallpaperButton.accessibilityIdentifier = "detail.wallpaper"
        wallpaperButton.addTarget(self, action: #selector(presentWallpaper), for: .touchUpInside)

        // 链接与壁纸入口并排：左侧复制链接，中间复制图片信息，右侧进入壁纸生成页。
        let linkStack = UIStackView(
            arrangedSubviews: [copyLinkButton, UIView(), copyInfoButton, wallpaperButton]
        )
        linkStack.axis = .horizontal
        linkStack.alignment = .center
        linkStack.spacing = 12

        let actionStack = UIStackView(arrangedSubviews: [saveButton, openButton])
        actionStack.axis = .horizontal
        actionStack.distribution = .fillEqually
        actionStack.spacing = 12

        configurePaletteCard()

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

        authorWorks.onSelect = { [weak self] photo in
            self?.display(photo)
        }
        similarPhotos.onSelect = { [weak self] photo in
            self?.display(photo)
        }

        [imageView, infoCard, paletteCard, actionStack, linkStack, feedbackLabel, authorWorks, similarPhotos]
            .forEach(contentStack.addArrangedSubview)

        scrollView.alwaysBounceVertical = true
        scrollView.showsVerticalScrollIndicator = true
        scrollView.contentInsetAdjustmentBehavior = .never

        contentStack.axis = .vertical
        contentStack.alignment = .fill
        contentStack.spacing = 8
        contentStack.setCustomSpacing(16, after: imageView)
        contentStack.setCustomSpacing(20, after: infoCard)
        contentStack.setCustomSpacing(16, after: paletteCard)
        contentStack.setCustomSpacing(12, after: actionStack)
        contentStack.setCustomSpacing(12, after: linkStack)
        contentStack.setCustomSpacing(12, after: feedbackLabel)

        view.addSubview(scrollView)
        scrollView.addSubview(contentView)
        contentView.addSubview(contentStack)
        contentView.addSubview(expandButton)
        contentView.addSubview(imageRetryButton)

        scrollView.snp.makeConstraints { make in
            make.edges.equalTo(view.safeAreaLayoutGuide)
        }

        contentView.snp.makeConstraints { make in
            make.edges.equalTo(scrollView.contentLayoutGuide)
            make.width.equalTo(scrollView.frameLayoutGuide)
        }

        contentStack.snp.makeConstraints { make in
            make.top.equalToSuperview().offset(12)
            make.leading.trailing.equalToSuperview().inset(AppTheme.Metrics.screenPadding)
            make.bottom.equalToSuperview().offset(-24)
        }

        imageView.snp.makeConstraints { make in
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

        actionStack.snp.makeConstraints { make in
            make.height.equalTo(50)
        }

        linkStack.snp.makeConstraints { make in
            make.height.equalTo(32)
        }
    }

    private func setupSwipeGestures() {
        let pan = UIPanGestureRecognizer(target: self, action: #selector(handleHorizontalPan(_:)))
        pan.delegate = self
        pan.cancelsTouchesInView = false
        view.addGestureRecognizer(pan)
    }

    private var panStartPoint: CGPoint = .zero

    @objc private func handleHorizontalPan(_ gesture: UIPanGestureRecognizer) {
        switch gesture.state {
        case .began:
            panStartPoint = gesture.location(in: view)
            return
        case .ended:
            break
        default:
            return
        }

        // 从横滑作品条上开始的滑动交给它自己处理，不切换详情页图片。
        let startPoint = panStartPoint
        let startedInCarousel = [authorWorks, similarPhotos].contains { carousel in
            !carousel.isHidden && carousel.bounds.contains(carousel.convert(startPoint, from: view))
        }
        if startedInCarousel {
            return
        }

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

        // 从底部作品条跳过来时回到顶部，先看到大图。
        scrollView.setContentOffset(.zero, animated: true)
        renderCatalogSections()

        Task { [weak self] in
            await self?.viewModel.load()
        }
    }

    /// 加载作者目录并按当前图片渲染「该作者其他作品」与「相似图片」；目录只在首次加载时请求。
    private func loadCatalogSections() {
        Task { [weak self] in
            guard let self else { return }
            await self.catalogStore.loadIfNeeded()
            self.renderCatalogSections()
        }
    }

    private func renderCatalogSections() {
        renderAuthorWorks()
        renderSimilarPhotos()
    }

    /// 列出该作者在目录中的其他作品（排除当前这张），最多 12 张。
    private func renderAuthorWorks() {
        let current = viewModel.photo
        let others = catalogStore.photos(for: current.author)
            .filter { $0.id != current.id }
            .prefix(12)
        authorWorks.update(photos: Array(others))
    }

    /// 从全量目录里挑出与当前图片比例、尺寸或作者相近的作品，最多 12 张。
    private func renderSimilarPhotos() {
        let similar = SimilarPhotoRecommender.recommend(
            for: viewModel.photo,
            from: catalogStore.allPhotos,
            limit: 12
        )
        similarPhotos.update(photos: similar)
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
        // 作者随换图变化，作者菜单里的关注状态也要跟着刷新。
        updateAuthorMenu()
        metaLabel.text = localized("detail.metaFormat", photo.resolutionText, photo.id)
        imageRetryButton.isHidden = true
        // 换图时先收起旧的主色板，等新图加载完成再重新提取。
        paletteColors = []
        paletteCard.isHidden = true
        imageView.kf.setImage(
            with: photo.previewURL,
            options: [.transition(.fade(0.25))]
        ) { [weak self] result in
            guard let self, self.viewModel.photo.id == photo.id else { return }
            switch result {
            case .success(let value):
                self.updatePalette(from: value.image)
            case .failure:
                self.imageRetryButton.isHidden = false
            }
        }
    }

    /// 主色板卡片：标题与说明固定，色块在图片加载完成后按需填充。
    private func configurePaletteCard() {
        paletteCard.isHidden = true
        paletteCard.accessibilityIdentifier = "detailPalette"

        let cardStack = UIStackView()
        cardStack.axis = .vertical
        cardStack.spacing = 10

        let titleLabel = UILabel()
        titleLabel.text = localized("detail.palette.title")
        titleLabel.font = .appFont(
            size: 16,
            weight: .semibold,
            textStyle: .headline,
            maximumPointSize: 22
        )
        titleLabel.adjustsFontForContentSizeCategory = true
        titleLabel.textColor = AppTheme.primaryText

        let hintLabel = UILabel()
        hintLabel.text = localized("detail.palette.hint")
        hintLabel.font = .appFont(
            size: 13,
            textStyle: .footnote,
            maximumPointSize: 18
        )
        hintLabel.adjustsFontForContentSizeCategory = true
        hintLabel.textColor = AppTheme.secondaryText
        hintLabel.numberOfLines = 0

        paletteStack.axis = .horizontal
        paletteStack.alignment = .top
        paletteStack.distribution = .fillEqually
        paletteStack.spacing = 12

        cardStack.addArrangedSubview(titleLabel)
        cardStack.addArrangedSubview(hintLabel)
        cardStack.addArrangedSubview(paletteStack)
        cardStack.setCustomSpacing(4, after: titleLabel)

        paletteCard.addSubview(cardStack)
        cardStack.snp.makeConstraints { make in
            make.edges.equalToSuperview().inset(16)
        }
    }

    private func updatePalette(from image: UIImage) {
        let colors = ColorPaletteExtractor.palette(from: image)
        paletteColors = colors
        paletteStack.arrangedSubviews.forEach { view in
            paletteStack.removeArrangedSubview(view)
            view.removeFromSuperview()
        }

        guard !colors.isEmpty else {
            paletteCard.isHidden = true
            return
        }

        for (index, color) in colors.enumerated() {
            paletteStack.addArrangedSubview(makeSwatch(color, index: index))
        }
        paletteCard.isHidden = false
    }

    /// 单个色块：展示颜色与色值，点按复制十六进制文案。
    private func makeSwatch(_ color: PaletteColor, index: Int) -> UIView {
        let container = UIView()
        container.tag = index
        container.isAccessibilityElement = true
        container.accessibilityTraits = .button
        container.accessibilityIdentifier = "paletteColor\(index)"
        container.accessibilityLabel = color.hex
        container.accessibilityHint = localized("detail.palette.hint")
        container.addGestureRecognizer(
            UITapGestureRecognizer(target: self, action: #selector(handlePaletteTap(_:)))
        )

        let colorView = UIView()
        colorView.backgroundColor = color.uiColor
        colorView.layer.cornerRadius = 12
        colorView.layer.cornerCurve = .continuous
        colorView.layer.borderWidth = 1 / UIScreen.main.scale
        colorView.layer.borderColor = AppTheme.separator.cgColor
        colorView.isUserInteractionEnabled = false

        let hexLabel = UILabel()
        hexLabel.text = color.hex
        hexLabel.font = .appFont(
            size: 12,
            weight: .medium,
            textStyle: .caption1,
            maximumPointSize: 16
        )
        hexLabel.adjustsFontForContentSizeCategory = true
        hexLabel.textColor = AppTheme.secondaryText
        hexLabel.textAlignment = .center
        hexLabel.isUserInteractionEnabled = false

        container.addSubview(colorView)
        container.addSubview(hexLabel)

        colorView.snp.makeConstraints { make in
            make.top.centerX.equalToSuperview()
            make.width.height.equalTo(36)
        }

        hexLabel.snp.makeConstraints { make in
            make.top.equalTo(colorView.snp.bottom).offset(6)
            make.leading.trailing.bottom.equalToSuperview()
        }

        return container
    }

    @objc private func handlePaletteTap(_ gesture: UITapGestureRecognizer) {
        guard
            let index = gesture.view?.tag,
            paletteColors.indices.contains(index)
        else { return }

        let hex = paletteColors[index].hex
        UIPasteboard.general.string = hex
        UIImpactFeedbackGenerator(style: .light).impactOccurred()
        showFeedback(localized("detail.palette.copied", hex))
    }

    @objc private func retryImageLoad() {
        render(viewModel.photo)
    }

    @objc private func openOriginal() {
        let safari = SFSafariViewController(url: viewModel.photo.downloadUrl)
        safari.preferredControlTintColor = AppTheme.accent
        present(safari, animated: true)
    }

    /// 复制图片的来源链接，方便粘贴到聊天或备忘中。
    @objc private func copyLink() {
        UIPasteboard.general.string = viewModel.photo.url.absoluteString
        UIImpactFeedbackGenerator(style: .light).impactOccurred()
        showFeedback(localized("detail.linkCopied"))
    }

    /// 复制作者、尺寸、Picsum ID 与来源链接，一次粘贴即可带上完整出处。
    @objc private func copyPhotoInfo() {
        UIPasteboard.general.string = PhotoInfoText.make(for: viewModel.photo)
        UIImpactFeedbackGenerator(style: .light).impactOccurred()
        showFeedback(localized("detail.copyInfoCopied"))
    }

    private func bindFollowState() {
        followedAuthorsStore.authorsPublisher
            .receive(on: RunLoop.main)
            .sink { [weak self] _ in
                self?.updateAuthorMenu()
            }
            .store(in: &cancellables)
    }

    /// 长按作者名弹出的快捷菜单：复制作者名、关注 / 取消关注、查看全部作品。
    private func makeAuthorMenu() -> UIMenu {
        let author = viewModel.photo.author
        let isFollowing = followedAuthorsStore.isFollowing(author)

        let copy = UIAction(
            title: localized("detail.authorCopy"),
            image: UIImage(systemName: "doc.on.doc")
        ) { [weak self] _ in
            self?.copyAuthorName()
        }

        let follow = UIAction(
            title: localized(isFollowing ? "authors.unfollow" : "authors.follow"),
            image: UIImage(systemName: isFollowing ? "person.badge.minus" : "person.badge.plus"),
            state: isFollowing ? .on : .off
        ) { [weak self] _ in
            self?.toggleAuthorFollow()
        }

        let works = UIAction(
            title: localized("detail.authorWorks"),
            image: UIImage(systemName: "square.grid.2x2")
        ) { [weak self] _ in
            self?.openAuthorPhotos()
        }

        return UIMenu(title: localized("detail.authorActions"), children: [copy, follow, works])
    }

    private func updateAuthorMenu() {
        authorButton.menu = makeAuthorMenu()
    }

    @objc private func copyAuthorName() {
        let author = viewModel.photo.author
        UIPasteboard.general.string = author
        UIImpactFeedbackGenerator(style: .light).impactOccurred()
        // 菜单收起后用户需要多看一眼提示，这里停留得比普通操作久一些。
        showFeedback(localized("detail.authorCopied", author), duration: 6)
    }

    /// 在详情页直接关注 / 取消关注当前作者，和作者作品页共用同一份关注列表。
    @objc private func toggleAuthorFollow() {
        let author = viewModel.photo.author
        let isFollowing = followedAuthorsStore.isFollowing(author)
        followedAuthorsStore.toggle(author)
        UIImpactFeedbackGenerator(style: .light).impactOccurred()
        showFeedback(
            localized(isFollowing ? "authors.unfollowed.toast" : "authors.followed.toast", author),
            duration: 6
        )
        updateAuthorMenu()
    }

    /// 进入壁纸生成页：按屏幕 / 方形 / 经典 / 原始比例裁切后可保存或分享。
    @objc private func presentWallpaper() {
        let controller = WallpaperViewController(
            photo: viewModel.photo,
            exportService: exportService
        )
        let navigation = UINavigationController(rootViewController: controller)
        navigation.modalPresentationStyle = .pageSheet
        present(navigation, animated: true)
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
        CollectionPicker.present(
            from: self,
            photo: viewModel.photo,
            store: collectionsStore
        ) { [weak self] collection in
            self?.showFeedback(localized("collections.added", collection.name))
        }
    }

    private func showFeedback(_ text: String, duration: TimeInterval = 1.8) {
        feedbackLabel.text = text
        feedbackLabel.isHidden = false

        feedbackHideWorkItem?.cancel()
        let workItem = DispatchWorkItem { [weak self] in
            self?.feedbackLabel.isHidden = true
        }
        feedbackHideWorkItem = workItem
        DispatchQueue.main.asyncAfter(deadline: .now() + duration, execute: workItem)
    }

    @objc private func openViewer() {
        let photos = contextPhotos.isEmpty ? [viewModel.photo] : contextPhotos
        let index = photos.firstIndex(where: { $0.id == viewModel.photo.id }) ?? 0
        let viewer = PhotoViewerViewController(
            photos: photos,
            initialIndex: index,
            favoritesStore: favoritesStore,
            collectionsStore: collectionsStore,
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
