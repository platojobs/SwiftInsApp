import Combine
import Kingfisher
import SnapKit
import UIKit
import UniformTypeIdentifiers

final class AboutViewController: BaseViewController {

    private let scrollView = UIScrollView()
    private let contentStack = UIStackView()
    private let cacheSizeLabel = UILabel()
    private let cacheFeedbackLabel = UILabel()
    private let appearanceButton = UIButton(type: .system)
    private let languageButton = UIButton(type: .system)
    private let offlineButton = UIButton(type: .system)
    private let autoCacheSwitch = UISwitch()
    private let offlineProgressLabel = UILabel()
    private let offlineEmptyLabel = UILabel()
    private let offlineFeedbackLabel = UILabel()
    private let backupExportButton = UIButton(type: .system)
    private let backupImportButton = UIButton(type: .system)
    private let backupFeedbackLabel = UILabel()
    private let appLockSwitch = UISwitch()
    private let appLockFeedbackLabel = UILabel()
    private let reminderSwitch = UISwitch()
    private let reminderFeedbackLabel = UILabel()
    private var feedbackHideWorkItem: DispatchWorkItem?
    private var offlineFeedbackHideWorkItem: DispatchWorkItem?
    private var backupFeedbackHideWorkItem: DispatchWorkItem?
    private var appLockFeedbackHideWorkItem: DispatchWorkItem?
    private var reminderFeedbackHideWorkItem: DispatchWorkItem?
    private var cancellables = Set<AnyCancellable>()
    private var favorites: [Photo] = []

    private let favoritesStore: any FavoritesStoring
    private let collectionsStore: any CollectionsStoring
    private let historyStore: any BrowsingHistoryStoring
    private let offlinePrefetcher: OfflinePrefetcher

    init(
        favoritesStore: (any FavoritesStoring)? = nil,
        collectionsStore: (any CollectionsStoring)? = nil,
        historyStore: (any BrowsingHistoryStoring)? = nil,
        offlinePrefetcher: OfflinePrefetcher? = nil
    ) {
        // 默认值在 init 内解析，避免在非隔离的默认参数里访问 MainActor 单例。
        self.favoritesStore = favoritesStore ?? FavoritesStore.shared
        self.collectionsStore = collectionsStore ?? CollectionsStore.shared
        self.historyStore = historyStore ?? BrowsingHistoryStore.shared
        self.offlinePrefetcher = offlinePrefetcher ?? .shared
        super.init(nibName: nil, bundle: nil)
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        title = localized("tab.about")
        navigationItem.largeTitleDisplayMode = .always
        setupViews()
        buildContent()
        bindOfflineState()
        refreshOfflineState()
        refreshCacheSize()
    }

    private var versionText: String {
        let info = Bundle.main.infoDictionary
        let version = info?["CFBundleShortVersionString"] as? String ?? "1.0.0"
        let build = info?["CFBundleVersion"] as? String ?? "1"
        return "\(version) (\(build))"
    }

    private func setupViews() {
        scrollView.alwaysBounceVertical = true
        contentStack.axis = .vertical
        contentStack.spacing = 16

        view.addSubview(scrollView)
        scrollView.addSubview(contentStack)

        scrollView.translatesAutoresizingMaskIntoConstraints = false
        contentStack.translatesAutoresizingMaskIntoConstraints = false

        NSLayoutConstraint.activate([
            scrollView.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor),
            scrollView.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            scrollView.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            scrollView.bottomAnchor.constraint(equalTo: view.bottomAnchor),

            contentStack.topAnchor.constraint(equalTo: scrollView.contentLayoutGuide.topAnchor, constant: 24),
            contentStack.leadingAnchor.constraint(equalTo: scrollView.contentLayoutGuide.leadingAnchor, constant: AppTheme.Metrics.screenPadding),
            contentStack.trailingAnchor.constraint(equalTo: scrollView.contentLayoutGuide.trailingAnchor, constant: -AppTheme.Metrics.screenPadding),
            contentStack.bottomAnchor.constraint(equalTo: scrollView.contentLayoutGuide.bottomAnchor, constant: -32),
            contentStack.widthAnchor.constraint(equalTo: scrollView.frameLayoutGuide.widthAnchor, constant: -AppTheme.Metrics.screenPadding * 2)
        ])
    }

    private func buildContent() {
        let header = makeHeader()
        contentStack.addArrangedSubview(header)
        contentStack.setCustomSpacing(28, after: header)

        contentStack.addArrangedSubview(makeStatsCard())

        contentStack.addArrangedSubview(makeCacheCard())

        contentStack.addArrangedSubview(makeOfflineCard())

        contentStack.addArrangedSubview(makeBackupCard())

        contentStack.addArrangedSubview(makeAppearanceCard())

        contentStack.addArrangedSubview(makeLanguageCard())

        contentStack.addArrangedSubview(makeAppLockCard())

        contentStack.addArrangedSubview(makeReminderCard())

        contentStack.addArrangedSubview(makeCard(title: localized("about.architecture"), rows: [
            (localized("about.architectureMode"), "MVVM + Repository"),
            (localized("about.uiImplementation"), localized("about.uiImplementation.value")),
            (localized("about.dataBinding"), "Combine"),
            (localized("about.dependencyManagement"), "Swift Package Manager"),
            (localized("about.minimumOS"), "iOS 16.0")
        ]))

        contentStack.addArrangedSubview(makeCard(title: localized("about.tools"), rows: [
            ("Kingfisher", localized("about.kingfisher.desc")),
            ("Moya", localized("about.moya.desc")),
            ("SnapKit", localized("about.snapkit.desc")),
            ("Combine", localized("about.combine.desc"))
        ]))

        contentStack.addArrangedSubview(makeCard(title: localized("about.dataSource"), rows: [
            (localized("about.imageAPI"), "picsum.photos"),
            (localized("about.pagination"), localized("about.pagination.value")),
            (localized("about.cache"), localized("about.cache.value")),
            (localized("about.export"), localized("about.export.value"))
        ]))

        let repoButton = makeRepositoryButton()
        contentStack.addArrangedSubview(repoButton)
        repoButton.snp.makeConstraints { make in
            make.height.equalTo(50)
        }

        let privacyButton = makePrivacyButton()
        contentStack.addArrangedSubview(privacyButton)
        privacyButton.snp.makeConstraints { make in
            make.height.equalTo(50)
        }
    }

    private func makeHeader() -> UIView {
        let container = UIView()

        let iconContainer = UIView()
        iconContainer.backgroundColor = AppTheme.accent.withAlphaComponent(0.12)
        iconContainer.layer.cornerRadius = 20
        iconContainer.layer.cornerCurve = .continuous

        let iconView = UIImageView(image: UIImage(systemName: "photo.stack"))
        iconView.tintColor = AppTheme.accent
        iconView.contentMode = .scaleAspectFit

        let nameLabel = UILabel()
        nameLabel.text = "SwiftIns"
        nameLabel.font = .appFont(
            size: 24,
            weight: .bold,
            textStyle: .title2,
            maximumPointSize: 32
        )
        nameLabel.adjustsFontForContentSizeCategory = true
        nameLabel.textColor = AppTheme.primaryText
        nameLabel.textAlignment = .center

        let subtitleLabel = UILabel()
        subtitleLabel.text = localized("about.version", versionText)
        subtitleLabel.font = .appFont(
            size: 13,
            textStyle: .footnote,
            maximumPointSize: 18
        )
        subtitleLabel.adjustsFontForContentSizeCategory = true
        subtitleLabel.textColor = AppTheme.secondaryText
        subtitleLabel.textAlignment = .center

        let headerStack = UIStackView(arrangedSubviews: [iconContainer, nameLabel, subtitleLabel])
        headerStack.axis = .vertical
        headerStack.alignment = .center
        headerStack.spacing = 8
        headerStack.setCustomSpacing(14, after: iconContainer)

        iconContainer.addSubview(iconView)
        container.addSubview(headerStack)

        iconContainer.snp.makeConstraints { make in
            make.width.height.equalTo(76)
        }

        iconView.snp.makeConstraints { make in
            make.center.equalToSuperview()
            make.width.height.equalTo(36)
        }

        headerStack.snp.makeConstraints { make in
            make.edges.equalToSuperview()
        }

        return container
    }

    /// 数据概览卡片：汇总收藏、收藏夹与浏览历史，点按进入概览页。
    private func makeStatsCard() -> UIView {
        let card = CardView()

        let cardStack = UIStackView()
        cardStack.axis = .vertical
        cardStack.spacing = 12

        let titleLabel = UILabel()
        titleLabel.text = localized("stats.title")
        titleLabel.font = .appFont(
            size: 16,
            weight: .semibold,
            textStyle: .headline,
            maximumPointSize: 22
        )
        titleLabel.adjustsFontForContentSizeCategory = true
        titleLabel.textColor = AppTheme.primaryText
        cardStack.addArrangedSubview(titleLabel)
        cardStack.setCustomSpacing(14, after: titleLabel)

        let descriptionLabel = UILabel()
        descriptionLabel.text = localized("stats.description")
        descriptionLabel.font = .appFont(
            size: 13,
            textStyle: .footnote,
            maximumPointSize: 18
        )
        descriptionLabel.adjustsFontForContentSizeCategory = true
        descriptionLabel.textColor = AppTheme.secondaryText
        descriptionLabel.numberOfLines = 0
        cardStack.addArrangedSubview(descriptionLabel)

        var configuration = UIButton.Configuration.tinted()
        configuration.title = localized("stats.open")
        configuration.image = UIImage(systemName: "chart.bar.doc.horizontal")
        configuration.imagePlacement = .leading
        configuration.imagePadding = 8
        configuration.baseForegroundColor = AppTheme.accent
        configuration.cornerStyle = .medium
        configuration.titleTextAttributesTransformer = UIConfigurationTextAttributesTransformer { incoming in
            var outgoing = incoming
            outgoing.font = .appFont(
                size: 15,
                weight: .semibold,
                textStyle: .callout,
                maximumPointSize: 20
            )
            return outgoing
        }
        configuration.preferredSymbolConfigurationForImage = UIImage.SymbolConfiguration(
            pointSize: 14,
            weight: .semibold
        )

        let button = UIButton(configuration: configuration)
        button.contentHorizontalAlignment = .leading
        button.accessibilityIdentifier = "openLibraryStats"
        button.addTarget(self, action: #selector(openLibraryStats), for: .touchUpInside)
        cardStack.addArrangedSubview(button)
        button.snp.makeConstraints { make in
            make.height.equalTo(44)
        }

        card.addSubview(cardStack)
        cardStack.snp.makeConstraints { make in
            make.edges.equalToSuperview().inset(16)
        }

        return card
    }

    @objc private func openLibraryStats() {
        let stats = LibraryStatsViewController(
            favoritesStore: favoritesStore,
            collectionsStore: collectionsStore,
            historyStore: historyStore
        )
        navigationController?.pushViewController(stats, animated: true)
    }

    private func makeCacheCard() -> UIView {
        let card = CardView()

        let cardStack = UIStackView()
        cardStack.axis = .vertical
        cardStack.spacing = 12

        let titleLabel = UILabel()
        titleLabel.text = localized("about.storage")
        titleLabel.font = .appFont(
            size: 16,
            weight: .semibold,
            textStyle: .headline,
            maximumPointSize: 22
        )
        titleLabel.adjustsFontForContentSizeCategory = true
        titleLabel.textColor = AppTheme.primaryText
        cardStack.addArrangedSubview(titleLabel)
        cardStack.setCustomSpacing(14, after: titleLabel)

        let row = UIStackView()
        row.axis = .horizontal
        row.alignment = .firstBaseline
        row.spacing = 12

        let keyLabel = UILabel()
        keyLabel.text = localized("about.cacheUsage")
        keyLabel.font = .appFont(
            size: 14,
            textStyle: .subheadline,
            maximumPointSize: 20
        )
        keyLabel.adjustsFontForContentSizeCategory = true
        keyLabel.textColor = AppTheme.secondaryText
        keyLabel.setContentHuggingPriority(.required, for: .horizontal)
        keyLabel.setContentCompressionResistancePriority(.required, for: .horizontal)

        cacheSizeLabel.text = localized("about.cacheCalculating")
        cacheSizeLabel.font = .appFont(
            size: 14,
            weight: .medium,
            textStyle: .subheadline,
            maximumPointSize: 20
        )
        cacheSizeLabel.adjustsFontForContentSizeCategory = true
        cacheSizeLabel.textColor = AppTheme.primaryText
        cacheSizeLabel.textAlignment = .right
        cacheSizeLabel.accessibilityIdentifier = "cacheSizeLabel"

        row.addArrangedSubview(keyLabel)
        row.addArrangedSubview(cacheSizeLabel)
        cardStack.addArrangedSubview(row)

        let clearButton = makeClearCacheButton()
        cardStack.addArrangedSubview(clearButton)
        clearButton.snp.makeConstraints { make in
            make.height.equalTo(44)
        }

        cacheFeedbackLabel.text = localized("about.clearCache.done")
        cacheFeedbackLabel.font = .appFont(
            size: 13,
            weight: .medium,
            textStyle: .footnote,
            maximumPointSize: 18
        )
        cacheFeedbackLabel.adjustsFontForContentSizeCategory = true
        cacheFeedbackLabel.textColor = AppTheme.accent
        cacheFeedbackLabel.isHidden = true
        cacheFeedbackLabel.accessibilityIdentifier = "cacheClearedFeedback"
        cardStack.addArrangedSubview(cacheFeedbackLabel)

        card.addSubview(cardStack)
        cardStack.snp.makeConstraints { make in
            make.edges.equalToSuperview().inset(16)
        }

        return card
    }

    private func makeClearCacheButton() -> UIButton {
        var configuration = UIButton.Configuration.tinted()
        configuration.title = localized("about.clearCache")
        configuration.image = UIImage(systemName: "trash")
        configuration.imagePlacement = .leading
        configuration.imagePadding = 8
        configuration.baseForegroundColor = AppTheme.accent
        configuration.cornerStyle = .medium
        configuration.titleTextAttributesTransformer = UIConfigurationTextAttributesTransformer { incoming in
            var outgoing = incoming
            outgoing.font = .appFont(
                size: 15,
                weight: .semibold,
                textStyle: .callout,
                maximumPointSize: 20
            )
            return outgoing
        }
        configuration.preferredSymbolConfigurationForImage = UIImage.SymbolConfiguration(pointSize: 14, weight: .semibold)

        let button = UIButton(configuration: configuration)
        button.accessibilityIdentifier = "clearCache"
        button.addTarget(self, action: #selector(confirmClearCache), for: .touchUpInside)
        return button
    }

    private func refreshCacheSize() {
        cacheSizeLabel.text = localized("about.cacheCalculating")
        ImageCache.default.calculateDiskStorageSize { [weak self] result in
            let bytes = (try? result.get()) ?? 0
            let text = ByteCountFormatter.string(fromByteCount: Int64(bytes), countStyle: .file)
            DispatchQueue.main.async {
                self?.cacheSizeLabel.text = text
            }
        }
    }

    @objc private func confirmClearCache() {
        let alert = UIAlertController(
            title: localized("about.clearCache.confirmTitle"),
            message: localized("about.clearCache.confirmMessage"),
            preferredStyle: .alert
        )
        alert.addAction(UIAlertAction(title: localized("common.cancel"), style: .cancel))
        alert.addAction(UIAlertAction(title: localized("about.clearCache.confirm"), style: .destructive) { [weak self] _ in
            self?.clearCache()
        })
        present(alert, animated: true)
    }

    private func clearCache() {
        ImageCache.default.clearMemoryCache()
        ImageCache.default.clearDiskCache { [weak self] in
            DispatchQueue.main.async {
                self?.refreshCacheSize()
                self?.showCacheClearedFeedback()
            }
        }
    }

    private func showCacheClearedFeedback() {
        feedbackHideWorkItem?.cancel()
        cacheFeedbackLabel.isHidden = false

        let workItem = DispatchWorkItem { [weak self] in
            self?.cacheFeedbackLabel.isHidden = true
        }
        feedbackHideWorkItem = workItem
        DispatchQueue.main.asyncAfter(deadline: .now() + 3, execute: workItem)
    }

    /// 离线浏览卡片：把收藏图片缓存到本机，断网后收藏页、详情页与全屏查看器依然能看到图片。
    private func makeOfflineCard() -> UIView {
        let card = CardView()

        let cardStack = UIStackView()
        cardStack.axis = .vertical
        cardStack.spacing = 12

        let titleLabel = UILabel()
        titleLabel.text = localized("offline.title")
        titleLabel.font = .appFont(
            size: 16,
            weight: .semibold,
            textStyle: .headline,
            maximumPointSize: 22
        )
        titleLabel.adjustsFontForContentSizeCategory = true
        titleLabel.textColor = AppTheme.primaryText
        cardStack.addArrangedSubview(titleLabel)
        cardStack.setCustomSpacing(14, after: titleLabel)

        let descriptionLabel = UILabel()
        descriptionLabel.text = localized("offline.description")
        descriptionLabel.font = .appFont(
            size: 13,
            textStyle: .footnote,
            maximumPointSize: 18
        )
        descriptionLabel.adjustsFontForContentSizeCategory = true
        descriptionLabel.textColor = AppTheme.secondaryText
        descriptionLabel.numberOfLines = 0
        cardStack.addArrangedSubview(descriptionLabel)

        cardStack.addArrangedSubview(makeAutoCacheRow())

        var configuration = UIButton.Configuration.filled()
        configuration.image = UIImage(systemName: "arrow.down.circle")
        configuration.imagePlacement = .leading
        configuration.imagePadding = 8
        configuration.baseBackgroundColor = AppTheme.accent
        configuration.cornerStyle = .medium
        configuration.titleTextAttributesTransformer = UIConfigurationTextAttributesTransformer { incoming in
            var outgoing = incoming
            outgoing.font = .appFont(
                size: 15,
                weight: .semibold,
                textStyle: .callout,
                maximumPointSize: 20
            )
            return outgoing
        }
        configuration.preferredSymbolConfigurationForImage = UIImage.SymbolConfiguration(pointSize: 14, weight: .semibold)
        offlineButton.configuration = configuration
        offlineButton.accessibilityIdentifier = "about.offlineButton"
        offlineButton.addTarget(self, action: #selector(handleOfflineButtonTapped), for: .touchUpInside)
        cardStack.addArrangedSubview(offlineButton)
        offlineButton.snp.makeConstraints { make in
            make.height.equalTo(44)
        }

        offlineProgressLabel.font = .appFont(
            size: 13,
            weight: .medium,
            textStyle: .footnote,
            maximumPointSize: 18
        )
        offlineProgressLabel.adjustsFontForContentSizeCategory = true
        offlineProgressLabel.textColor = AppTheme.secondaryText
        offlineProgressLabel.numberOfLines = 0
        offlineProgressLabel.isHidden = true
        offlineProgressLabel.accessibilityIdentifier = "about.offlineProgress"
        cardStack.addArrangedSubview(offlineProgressLabel)

        offlineEmptyLabel.text = localized("offline.empty")
        offlineEmptyLabel.font = .appFont(
            size: 13,
            textStyle: .footnote,
            maximumPointSize: 18
        )
        offlineEmptyLabel.adjustsFontForContentSizeCategory = true
        offlineEmptyLabel.textColor = AppTheme.secondaryText
        offlineEmptyLabel.numberOfLines = 0
        offlineEmptyLabel.isHidden = true
        offlineEmptyLabel.accessibilityIdentifier = "about.offlineEmpty"
        cardStack.addArrangedSubview(offlineEmptyLabel)

        offlineFeedbackLabel.font = .appFont(
            size: 13,
            weight: .medium,
            textStyle: .footnote,
            maximumPointSize: 18
        )
        offlineFeedbackLabel.adjustsFontForContentSizeCategory = true
        offlineFeedbackLabel.textColor = AppTheme.accent
        offlineFeedbackLabel.numberOfLines = 0
        offlineFeedbackLabel.isHidden = true
        offlineFeedbackLabel.accessibilityIdentifier = "about.offlineFeedback"
        cardStack.addArrangedSubview(offlineFeedbackLabel)

        card.addSubview(cardStack)
        cardStack.snp.makeConstraints { make in
            make.edges.equalToSuperview().inset(16)
        }

        return card
    }

    /// 「自动缓存新收藏」开关：开启后新收藏的图片会立刻写入本机缓存。
    private func makeAutoCacheRow() -> UIView {
        let titleLabel = UILabel()
        titleLabel.text = localized("offline.autoCache.title")
        titleLabel.font = .appFont(
            size: 14,
            weight: .medium,
            textStyle: .subheadline,
            maximumPointSize: 20
        )
        titleLabel.adjustsFontForContentSizeCategory = true
        titleLabel.textColor = AppTheme.primaryText
        titleLabel.numberOfLines = 0

        let messageLabel = UILabel()
        messageLabel.text = localized("offline.autoCache.message")
        messageLabel.font = .appFont(
            size: 12,
            textStyle: .caption1,
            maximumPointSize: 16
        )
        messageLabel.adjustsFontForContentSizeCategory = true
        messageLabel.textColor = AppTheme.secondaryText
        messageLabel.numberOfLines = 0

        let textStack = UIStackView(arrangedSubviews: [titleLabel, messageLabel])
        textStack.axis = .vertical
        textStack.spacing = 4

        autoCacheSwitch.isOn = OfflineCacheSettings.isAutoCacheEnabled
        autoCacheSwitch.onTintColor = AppTheme.accent
        autoCacheSwitch.accessibilityIdentifier = "offlineAutoCache"
        autoCacheSwitch.accessibilityLabel = localized("offline.autoCache.title")
        autoCacheSwitch.setContentHuggingPriority(.required, for: .horizontal)
        autoCacheSwitch.setContentCompressionResistancePriority(.required, for: .horizontal)
        autoCacheSwitch.addTarget(
            self,
            action: #selector(handleAutoCacheToggled),
            for: .valueChanged
        )

        let row = UIStackView(arrangedSubviews: [textStack, autoCacheSwitch])
        row.axis = .horizontal
        row.alignment = .center
        row.spacing = 12
        return row
    }

    @objc private func handleAutoCacheToggled() {
        OfflineCacheSettings.isAutoCacheEnabled = autoCacheSwitch.isOn
        if !autoCacheSwitch.isOn {
            // 关掉开关后立刻停下还在进行的自动缓存，不再占用网络。
            offlinePrefetcher.cancelAutomatic()
        }
        showOfflineFeedback(
            localized(autoCacheSwitch.isOn ? "offline.autoCache.on" : "offline.autoCache.off")
        )
    }

    /// 观察收藏与预取进度，让按钮标题、可用状态与进度标签保持同步。
    private func bindOfflineState() {        favoritesStore.favoritesPublisher
            .receive(on: RunLoop.main)
            .sink { [weak self] photos in
                self?.favorites = photos
                self?.refreshOfflineState()
            }
            .store(in: &cancellables)

        offlinePrefetcher.$isRunning
            .receive(on: RunLoop.main)
            .sink { [weak self] _ in
                self?.refreshOfflineState()
            }
            .store(in: &cancellables)

        offlinePrefetcher.$completed
            .receive(on: RunLoop.main)
            .sink { [weak self] _ in
                self?.refreshOfflineState()
            }
            .store(in: &cancellables)
    }

    private func refreshOfflineState() {
        let isRunning = offlinePrefetcher.isRunning

        offlineButton.configuration?.title = localized(isRunning ? "offline.cancel" : "offline.start")
        offlineButton.configuration?.image = UIImage(
            systemName: isRunning ? "xmark.circle" : "arrow.down.circle"
        )
        // 预取进行中始终可以点「取消」；空闲时只有存在收藏才可用。
        offlineButton.isEnabled = isRunning || !favorites.isEmpty
        offlineButton.accessibilityValue = isRunning
            ? localized("offline.progress", offlinePrefetcher.completed, offlinePrefetcher.total)
            : nil

        offlineProgressLabel.isHidden = !isRunning
        if isRunning {
            offlineProgressLabel.text = localized(
                "offline.progress",
                offlinePrefetcher.completed,
                offlinePrefetcher.total
            )
        }

        offlineEmptyLabel.isHidden = isRunning || !favorites.isEmpty
    }

    @objc private func handleOfflineButtonTapped() {
        if offlinePrefetcher.isRunning {
            offlinePrefetcher.cancel()
            refreshOfflineState()
            showOfflineFeedback(localized("offline.cancelled"))
            return
        }

        // 取一份快照，预取过程中收藏被清空也不会影响正在进行的任务。
        let photos = favorites
        guard !photos.isEmpty else { return }

        offlinePrefetcher.prefetch(photos: photos) { [weak self] result in
            self?.handlePrefetchFinished(result)
        }
        refreshOfflineState()
    }

    private func handlePrefetchFinished(_ result: OfflinePrefetchResult) {
        refreshOfflineState()
        refreshCacheSize()

        if result.failed > 0 {
            showOfflineFeedback(localized("offline.partial", result.succeeded, result.failed))
        } else {
            showOfflineFeedback(localized("offline.done", result.succeeded))
        }
    }

    private func showOfflineFeedback(_ text: String) {
        offlineFeedbackHideWorkItem?.cancel()
        offlineFeedbackLabel.text = text
        offlineFeedbackLabel.isHidden = false

        let workItem = DispatchWorkItem { [weak self] in
            self?.offlineFeedbackLabel.isHidden = true
        }
        offlineFeedbackHideWorkItem = workItem
        DispatchQueue.main.asyncAfter(deadline: .now() + 3, execute: workItem)
    }

    /// 备份与恢复卡片：把收藏、收藏夹与浏览历史导出成 JSON 文件，换机或重装后再导入。
    private func makeBackupCard() -> UIView {
        let card = CardView()

        let cardStack = UIStackView()
        cardStack.axis = .vertical
        cardStack.spacing = 12

        let titleLabel = UILabel()
        titleLabel.text = localized("backup.title")
        titleLabel.font = .appFont(
            size: 16,
            weight: .semibold,
            textStyle: .headline,
            maximumPointSize: 22
        )
        titleLabel.adjustsFontForContentSizeCategory = true
        titleLabel.textColor = AppTheme.primaryText
        cardStack.addArrangedSubview(titleLabel)
        cardStack.setCustomSpacing(14, after: titleLabel)

        let descriptionLabel = UILabel()
        descriptionLabel.text = localized("backup.description")
        descriptionLabel.font = .appFont(
            size: 13,
            textStyle: .footnote,
            maximumPointSize: 18
        )
        descriptionLabel.adjustsFontForContentSizeCategory = true
        descriptionLabel.textColor = AppTheme.secondaryText
        descriptionLabel.numberOfLines = 0
        cardStack.addArrangedSubview(descriptionLabel)

        configureBackupButton(
            backupExportButton,
            titleKey: "backup.export",
            imageName: "square.and.arrow.up",
            identifier: "backupExport",
            action: #selector(exportBackup)
        )
        cardStack.addArrangedSubview(backupExportButton)
        backupExportButton.snp.makeConstraints { make in
            make.height.equalTo(44)
        }

        configureBackupButton(
            backupImportButton,
            titleKey: "backup.import",
            imageName: "square.and.arrow.down",
            identifier: "backupImport",
            action: #selector(importBackup)
        )
        backupImportButton.isEnabled = true
        cardStack.addArrangedSubview(backupImportButton)
        backupImportButton.snp.makeConstraints { make in
            make.height.equalTo(44)
        }

        backupFeedbackLabel.font = .appFont(
            size: 13,
            weight: .medium,
            textStyle: .footnote,
            maximumPointSize: 18
        )
        backupFeedbackLabel.adjustsFontForContentSizeCategory = true
        backupFeedbackLabel.textColor = AppTheme.accent
        backupFeedbackLabel.numberOfLines = 0
        backupFeedbackLabel.isHidden = true
        backupFeedbackLabel.accessibilityIdentifier = "backupFeedback"
        cardStack.addArrangedSubview(backupFeedbackLabel)

        card.addSubview(cardStack)
        cardStack.snp.makeConstraints { make in
            make.edges.equalToSuperview().inset(16)
        }

        return card
    }

    private func configureBackupButton(
        _ button: UIButton,
        titleKey: String,
        imageName: String,
        identifier: String,
        action: Selector
    ) {
        var configuration = UIButton.Configuration.tinted()
        configuration.title = localized(titleKey)
        configuration.image = UIImage(systemName: imageName)
        configuration.imagePlacement = .leading
        configuration.imagePadding = 8
        configuration.baseForegroundColor = AppTheme.accent
        configuration.cornerStyle = .medium
        configuration.titleTextAttributesTransformer = UIConfigurationTextAttributesTransformer { incoming in
            var outgoing = incoming
            outgoing.font = .appFont(
                size: 15,
                weight: .semibold,
                textStyle: .callout,
                maximumPointSize: 20
            )
            return outgoing
        }
        configuration.preferredSymbolConfigurationForImage = UIImage.SymbolConfiguration(
            pointSize: 14,
            weight: .semibold
        )
        button.configuration = configuration
        button.accessibilityIdentifier = identifier
        button.addTarget(self, action: action, for: .touchUpInside)
    }

    /// 导出：把当前三类本地数据打包成 JSON，再交给系统分享面板保存到「文件」或发送给他人。
    @objc private func exportBackup() {
        let snapshot = AppBackupSnapshot(
            favorites: favoritesStore.favorites,
            collections: collectionsStore.collections,
            history: historyStore.entries
        )

        guard !snapshot.isEmpty else {
            presentBackupAlert(
                title: localized("backup.export"),
                message: localized("backup.empty")
            )
            return
        }

        do {
            let fileURL = try BackupCodec.writeFile(snapshot)
            let activity = UIActivityViewController(
                activityItems: [fileURL],
                applicationActivities: nil
            )
            activity.popoverPresentationController?.sourceView = backupExportButton
            activity.popoverPresentationController?.sourceRect = backupExportButton.bounds
            activity.completionWithItemsHandler = { [weak self] _, completed, _, error in
                guard completed, error == nil else { return }
                self?.showBackupFeedback(
                    localized(
                        "backup.exported",
                        snapshot.favorites.count,
                        snapshot.collections.count,
                        snapshot.history.count
                    )
                )
            }
            present(activity, animated: true)
        } catch {
            presentBackupAlert(
                title: localized("backup.exportFailed"),
                message: error.localizedDescription
            )
        }
    }

    /// 导入：选择 JSON 文件后先解析校验，再让用户决定合并还是覆盖。
    @objc private func importBackup() {
        let picker = UIDocumentPickerViewController(forOpeningContentTypes: [.json], asCopy: true)
        picker.delegate = self
        picker.allowsMultipleSelection = false
        present(picker, animated: true)
    }

    private func handlePickedBackup(at url: URL) {
        // 文件选择器返回的地址需要显式开启安全作用域访问。
        let isAccessing = url.startAccessingSecurityScopedResource()
        defer {
            if isAccessing {
                url.stopAccessingSecurityScopedResource()
            }
        }

        guard let data = try? Data(contentsOf: url), !data.isEmpty else {
            presentBackupAlert(
                title: localized("backup.importFailed"),
                message: BackupError.emptyFile.errorDescription
            )
            return
        }

        do {
            let snapshot = try BackupCodec.decode(data)
            confirmRestore(snapshot)
        } catch {
            presentBackupAlert(
                title: localized("backup.importFailed"),
                message: error.localizedDescription
            )
        }
    }

    private func confirmRestore(_ snapshot: AppBackupSnapshot) {
        let exportedAt = Self.backupDateFormatter.string(from: snapshot.exportedAt)
        let alert = UIAlertController(
            title: localized("backup.confirm.title"),
            message: localized(
                "backup.confirm.message",
                exportedAt,
                snapshot.favorites.count,
                snapshot.collections.count,
                snapshot.history.count
            ),
            preferredStyle: .actionSheet
        )

        alert.addAction(UIAlertAction(title: localized("backup.strategy.merge"), style: .default) { [weak self] _ in
            self?.restore(snapshot, strategy: .merge)
        })
        alert.addAction(UIAlertAction(title: localized("backup.strategy.replace"), style: .destructive) { [weak self] _ in
            self?.restore(snapshot, strategy: .replace)
        })
        alert.addAction(UIAlertAction(title: localized("common.cancel"), style: .cancel))

        if let popover = alert.popoverPresentationController {
            popover.sourceView = backupImportButton
            popover.sourceRect = backupImportButton.bounds
        }
        present(alert, animated: true)
    }

    private func restore(_ snapshot: AppBackupSnapshot, strategy: BackupRestorer.Strategy) {
        let summary = BackupRestorer.apply(
            snapshot,
            strategy: strategy,
            favoritesStore: favoritesStore,
            collectionsStore: collectionsStore,
            historyStore: historyStore
        )
        showBackupFeedback(
            localized(
                "backup.restored",
                summary.favorites,
                summary.collections,
                summary.history
            )
        )
    }

    private func presentBackupAlert(title: String, message: String?) {
        let alert = UIAlertController(title: title, message: message, preferredStyle: .alert)
        alert.addAction(UIAlertAction(title: localized("common.ok"), style: .cancel))
        present(alert, animated: true)
    }

    private func showBackupFeedback(_ text: String) {
        backupFeedbackHideWorkItem?.cancel()
        backupFeedbackLabel.text = text
        backupFeedbackLabel.isHidden = false

        let workItem = DispatchWorkItem { [weak self] in
            self?.backupFeedbackLabel.isHidden = true
        }
        backupFeedbackHideWorkItem = workItem
        DispatchQueue.main.asyncAfter(deadline: .now() + 4, execute: workItem)
    }

    private static let backupDateFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.dateStyle = .medium
        formatter.timeStyle = .short
        return formatter
    }()

    /// 外观设置卡片：在跟随系统 / 浅色 / 深色之间切换，选择会立即生效并保存。
    private func makeAppearanceCard() -> UIView {
        let card = CardView()

        let cardStack = UIStackView()
        cardStack.axis = .vertical
        cardStack.spacing = 12

        let titleLabel = UILabel()
        titleLabel.text = localized("appearance.title")
        titleLabel.font = .appFont(
            size: 16,
            weight: .semibold,
            textStyle: .headline,
            maximumPointSize: 22
        )
        titleLabel.adjustsFontForContentSizeCategory = true
        titleLabel.textColor = AppTheme.primaryText
        cardStack.addArrangedSubview(titleLabel)
        cardStack.setCustomSpacing(14, after: titleLabel)

        var configuration = UIButton.Configuration.tinted()
        configuration.image = UIImage(systemName: "circle.lefthalf.filled")
        configuration.imagePlacement = .leading
        configuration.imagePadding = 8
        configuration.baseForegroundColor = AppTheme.accent
        configuration.cornerStyle = .medium
        configuration.indicator = .popup
        configuration.titleTextAttributesTransformer = UIConfigurationTextAttributesTransformer { incoming in
            var outgoing = incoming
            outgoing.font = .appFont(
                size: 15,
                weight: .semibold,
                textStyle: .callout,
                maximumPointSize: 20
            )
            return outgoing
        }
        configuration.preferredSymbolConfigurationForImage = UIImage.SymbolConfiguration(pointSize: 14, weight: .semibold)
        appearanceButton.configuration = configuration
        appearanceButton.contentHorizontalAlignment = .leading
        appearanceButton.showsMenuAsPrimaryAction = true
        appearanceButton.accessibilityIdentifier = "appearanceButton"
        refreshAppearanceButton()
        cardStack.addArrangedSubview(appearanceButton)
        appearanceButton.snp.makeConstraints { make in
            make.height.equalTo(44)
        }

        card.addSubview(cardStack)
        cardStack.snp.makeConstraints { make in
            make.edges.equalToSuperview().inset(16)
        }

        return card
    }

    /// 隐私锁卡片：开启后离开 App 再回来需要先验证身份。
    private func makeAppLockCard() -> UIView {
        let card = CardView()

        let cardStack = UIStackView()
        cardStack.axis = .vertical
        cardStack.spacing = 12

        let titleLabel = UILabel()
        titleLabel.text = localized("appLock.title")
        titleLabel.font = .appFont(
            size: 16,
            weight: .semibold,
            textStyle: .headline,
            maximumPointSize: 22
        )
        titleLabel.adjustsFontForContentSizeCategory = true
        titleLabel.textColor = AppTheme.primaryText
        cardStack.addArrangedSubview(titleLabel)
        cardStack.setCustomSpacing(14, after: titleLabel)

        let rowTitle = UILabel()
        rowTitle.text = localized("appLock.switch.title")
        rowTitle.font = .appFont(
            size: 14,
            weight: .medium,
            textStyle: .subheadline,
            maximumPointSize: 20
        )
        rowTitle.adjustsFontForContentSizeCategory = true
        rowTitle.textColor = AppTheme.primaryText
        rowTitle.numberOfLines = 0

        let rowMessage = UILabel()
        rowMessage.text = localized("appLock.switch.message")
        rowMessage.font = .appFont(
            size: 12,
            textStyle: .caption1,
            maximumPointSize: 16
        )
        rowMessage.adjustsFontForContentSizeCategory = true
        rowMessage.textColor = AppTheme.secondaryText
        rowMessage.numberOfLines = 0

        let textStack = UIStackView(arrangedSubviews: [rowTitle, rowMessage])
        textStack.axis = .vertical
        textStack.spacing = 4

        appLockSwitch.isOn = AppLockManager.shared.isEnabled
        appLockSwitch.onTintColor = AppTheme.accent
        appLockSwitch.accessibilityIdentifier = "appLockSwitch"
        appLockSwitch.accessibilityLabel = localized("appLock.title")
        appLockSwitch.setContentHuggingPriority(.required, for: .horizontal)
        appLockSwitch.setContentCompressionResistancePriority(.required, for: .horizontal)
        appLockSwitch.addTarget(self, action: #selector(handleAppLockToggled), for: .valueChanged)

        let row = UIStackView(arrangedSubviews: [textStack, appLockSwitch])
        row.axis = .horizontal
        row.alignment = .center
        row.spacing = 12
        cardStack.addArrangedSubview(row)

        appLockFeedbackLabel.font = .appFont(
            size: 12,
            textStyle: .caption1,
            maximumPointSize: 16
        )
        appLockFeedbackLabel.adjustsFontForContentSizeCategory = true
        appLockFeedbackLabel.textColor = AppTheme.secondaryText
        appLockFeedbackLabel.numberOfLines = 0
        appLockFeedbackLabel.isHidden = true
        cardStack.addArrangedSubview(appLockFeedbackLabel)

        card.addSubview(cardStack)
        cardStack.snp.makeConstraints { make in
            make.edges.equalToSuperview().inset(16)
        }

        return card
    }

    @objc private func handleAppLockToggled() {
        guard appLockSwitch.isOn else {
            AppLockManager.shared.disable()
            showAppLockFeedback(localized("appLock.disabled"))
            return
        }

        // 开启前要先验证一次身份，验证期间锁住开关避免重复触发。
        appLockSwitch.isEnabled = false
        Task { [weak self] in
            let enabled = await AppLockManager.shared.enable()
            guard let self else { return }
            self.appLockSwitch.isEnabled = true
            self.appLockSwitch.isOn = enabled

            if enabled {
                self.showAppLockFeedback(localized("appLock.enabled"))
            } else {
                self.presentAppLockError()
            }
        }
    }

    private func presentAppLockError() {
        let alert = UIAlertController(
            title: localized("appLock.title"),
            message: AppLockManager.shared.errorMessage ?? localized("appLock.failed"),
            preferredStyle: .alert
        )
        alert.addAction(UIAlertAction(title: localized("common.ok"), style: .cancel))
        present(alert, animated: true)
    }

    private func showAppLockFeedback(_ text: String) {
        appLockFeedbackHideWorkItem?.cancel()
        appLockFeedbackLabel.text = text
        appLockFeedbackLabel.isHidden = false

        let workItem = DispatchWorkItem { [weak self] in
            self?.appLockFeedbackLabel.isHidden = true
        }
        appLockFeedbackHideWorkItem = workItem
        DispatchQueue.main.asyncAfter(deadline: .now() + 3, execute: workItem)
    }

    /// 每日精选提醒卡片：开启后每天 9:00 在本地推送一条提醒，点开直接回到今日精选。
    private func makeReminderCard() -> UIView {
        let card = CardView()

        let cardStack = UIStackView()
        cardStack.axis = .vertical
        cardStack.spacing = 12

        let titleLabel = UILabel()
        titleLabel.text = localized("reminder.title")
        titleLabel.font = .appFont(
            size: 16,
            weight: .semibold,
            textStyle: .headline,
            maximumPointSize: 22
        )
        titleLabel.adjustsFontForContentSizeCategory = true
        titleLabel.textColor = AppTheme.primaryText
        cardStack.addArrangedSubview(titleLabel)
        cardStack.setCustomSpacing(14, after: titleLabel)

        let descriptionLabel = UILabel()
        descriptionLabel.text = localized("reminder.description")
        descriptionLabel.font = .appFont(
            size: 13,
            textStyle: .footnote,
            maximumPointSize: 18
        )
        descriptionLabel.adjustsFontForContentSizeCategory = true
        descriptionLabel.textColor = AppTheme.secondaryText
        descriptionLabel.numberOfLines = 0
        cardStack.addArrangedSubview(descriptionLabel)

        let rowTitle = UILabel()
        rowTitle.text = localized("reminder.switch.title")
        rowTitle.font = .appFont(
            size: 14,
            weight: .medium,
            textStyle: .subheadline,
            maximumPointSize: 20
        )
        rowTitle.adjustsFontForContentSizeCategory = true
        rowTitle.textColor = AppTheme.primaryText
        rowTitle.numberOfLines = 0

        reminderSwitch.isOn = DailyPicksReminder.shared.isEnabled
        reminderSwitch.onTintColor = AppTheme.accent
        reminderSwitch.accessibilityIdentifier = "dailyPicksReminderSwitch"
        reminderSwitch.accessibilityLabel = localized("reminder.switch.title")
        reminderSwitch.setContentHuggingPriority(.required, for: .horizontal)
        reminderSwitch.setContentCompressionResistancePriority(.required, for: .horizontal)
        reminderSwitch.addTarget(self, action: #selector(handleReminderToggled), for: .valueChanged)

        let row = UIStackView(arrangedSubviews: [rowTitle, reminderSwitch])
        row.axis = .horizontal
        row.alignment = .center
        row.spacing = 12
        cardStack.addArrangedSubview(row)

        reminderFeedbackLabel.font = .appFont(
            size: 12,
            textStyle: .caption1,
            maximumPointSize: 16
        )
        reminderFeedbackLabel.adjustsFontForContentSizeCategory = true
        reminderFeedbackLabel.textColor = AppTheme.secondaryText
        reminderFeedbackLabel.numberOfLines = 0
        reminderFeedbackLabel.isHidden = true
        reminderFeedbackLabel.accessibilityIdentifier = "reminderFeedback"
        cardStack.addArrangedSubview(reminderFeedbackLabel)

        card.addSubview(cardStack)
        cardStack.snp.makeConstraints { make in
            make.edges.equalToSuperview().inset(16)
        }

        return card
    }

    @objc private func handleReminderToggled() {
        guard reminderSwitch.isOn else {
            DailyPicksReminder.shared.disable()
            showReminderFeedback(localized("reminder.disabled"))
            return
        }

        // 开启要先申请通知权限和创建提醒，期间锁住开关避免重复触发。
        reminderSwitch.isEnabled = false
        Task { [weak self] in
            let enabled = await DailyPicksReminder.shared.enable()
            guard let self else { return }
            self.reminderSwitch.isEnabled = true
            self.reminderSwitch.isOn = enabled
            self.showReminderFeedback(
                localized(enabled ? "reminder.enabled" : "reminder.failed")
            )
        }
    }

    private func showReminderFeedback(_ text: String) {
        reminderFeedbackHideWorkItem?.cancel()
        reminderFeedbackLabel.text = text
        reminderFeedbackLabel.isHidden = false

        let workItem = DispatchWorkItem { [weak self] in
            self?.reminderFeedbackLabel.isHidden = true
        }
        reminderFeedbackHideWorkItem = workItem
        DispatchQueue.main.asyncAfter(deadline: .now() + 3, execute: workItem)
    }

    private func refreshAppearanceButton() {
        let current = AppAppearanceStore.current
        appearanceButton.configuration?.title = localized(current.titleKey)
        appearanceButton.menu = UIMenu(
            title: localized("appearance.title"),
            children: AppAppearance.allCases.map { option in
                UIAction(
                    title: localized(option.titleKey),
                    state: option == current ? .on : .off
                ) { [weak self] _ in
                    AppAppearanceStore.current = option
                    self?.refreshAppearanceButton()
                }
            }
        )
    }

    /// 语言设置卡片：跟随系统 / 简体中文 / English，切换后整个界面立即重建。
    private func makeLanguageCard() -> UIView {
        let card = CardView()

        let cardStack = UIStackView()
        cardStack.axis = .vertical
        cardStack.spacing = 12

        let titleLabel = UILabel()
        titleLabel.text = localized("language.title")
        titleLabel.font = .appFont(
            size: 16,
            weight: .semibold,
            textStyle: .headline,
            maximumPointSize: 22
        )
        titleLabel.adjustsFontForContentSizeCategory = true
        titleLabel.textColor = AppTheme.primaryText
        cardStack.addArrangedSubview(titleLabel)
        cardStack.setCustomSpacing(14, after: titleLabel)

        let descriptionLabel = UILabel()
        descriptionLabel.text = localized("language.description")
        descriptionLabel.font = .appFont(
            size: 13,
            textStyle: .footnote,
            maximumPointSize: 18
        )
        descriptionLabel.adjustsFontForContentSizeCategory = true
        descriptionLabel.textColor = AppTheme.secondaryText
        descriptionLabel.numberOfLines = 0
        cardStack.addArrangedSubview(descriptionLabel)

        var configuration = UIButton.Configuration.tinted()
        configuration.image = UIImage(systemName: "globe")
        configuration.imagePlacement = .leading
        configuration.imagePadding = 8
        configuration.baseForegroundColor = AppTheme.accent
        configuration.cornerStyle = .medium
        configuration.indicator = .popup
        configuration.titleTextAttributesTransformer = UIConfigurationTextAttributesTransformer { incoming in
            var outgoing = incoming
            outgoing.font = .appFont(
                size: 15,
                weight: .semibold,
                textStyle: .callout,
                maximumPointSize: 20
            )
            return outgoing
        }
        configuration.preferredSymbolConfigurationForImage = UIImage.SymbolConfiguration(pointSize: 14, weight: .semibold)
        languageButton.configuration = configuration
        languageButton.contentHorizontalAlignment = .leading
        languageButton.showsMenuAsPrimaryAction = true
        languageButton.accessibilityIdentifier = "languageButton"
        refreshLanguageButton()
        cardStack.addArrangedSubview(languageButton)
        languageButton.snp.makeConstraints { make in
            make.height.equalTo(44)
        }

        card.addSubview(cardStack)
        cardStack.snp.makeConstraints { make in
            make.edges.equalToSuperview().inset(16)
        }

        return card
    }

    /// 语言按钮：展示当前选择，菜单切换后由 SceneDelegate 重建界面，无需在这里刷新。
    private func refreshLanguageButton() {
        let current = LanguageStore.shared.selection
        let title = current.displayName
        languageButton.configuration?.title = title
        languageButton.accessibilityValue = title
        languageButton.menu = UIMenu(
            title: localized("language.title"),
            children: AppLanguage.allCases.map { language in
                UIAction(
                    title: language.displayName,
                    state: language == current ? .on : .off
                ) { _ in
                    LanguageStore.shared.select(language)
                }
            }
        )
    }

    private func makeCard(title: String, rows: [(String, String)]) -> UIView {
        let card = CardView()

        let cardStack = UIStackView()
        cardStack.axis = .vertical
        cardStack.spacing = 10

        let titleLabel = UILabel()
        titleLabel.text = title
        titleLabel.font = .appFont(
            size: 16,
            weight: .semibold,
            textStyle: .headline,
            maximumPointSize: 22
        )
        titleLabel.adjustsFontForContentSizeCategory = true
        titleLabel.textColor = AppTheme.primaryText
        cardStack.addArrangedSubview(titleLabel)
        cardStack.setCustomSpacing(14, after: titleLabel)

        for (key, value) in rows {
            let row = UIStackView()
            row.axis = .horizontal
            row.alignment = .firstBaseline
            row.spacing = 12

            let keyLabel = UILabel()
            keyLabel.text = key
            keyLabel.font = .appFont(
                size: 14,
                textStyle: .subheadline,
                maximumPointSize: 20
            )
            keyLabel.adjustsFontForContentSizeCategory = true
            keyLabel.textColor = AppTheme.secondaryText
            keyLabel.setContentHuggingPriority(.required, for: .horizontal)
            keyLabel.setContentCompressionResistancePriority(.required, for: .horizontal)

            let valueLabel = UILabel()
            valueLabel.text = value
            valueLabel.font = .appFont(
                size: 14,
                weight: .medium,
                textStyle: .subheadline,
                maximumPointSize: 20
            )
            valueLabel.adjustsFontForContentSizeCategory = true
            valueLabel.textColor = AppTheme.primaryText
            valueLabel.textAlignment = .right
            valueLabel.numberOfLines = 0

            row.addArrangedSubview(keyLabel)
            row.addArrangedSubview(valueLabel)
            cardStack.addArrangedSubview(row)
        }

        card.addSubview(cardStack)
        cardStack.snp.makeConstraints { make in
            make.edges.equalToSuperview().inset(16)
        }

        return card
    }

    private func makeRepositoryButton() -> UIButton {
        var configuration = UIButton.Configuration.tinted()
        configuration.title = localized("about.repository")
        configuration.image = UIImage(systemName: "link")
        configuration.imagePlacement = .leading
        configuration.imagePadding = 8
        configuration.baseForegroundColor = AppTheme.accent
        configuration.cornerStyle = .large
        configuration.titleTextAttributesTransformer = UIConfigurationTextAttributesTransformer { incoming in
            var outgoing = incoming
            outgoing.font = .appFont(
                size: 16,
                weight: .semibold,
                textStyle: .callout,
                maximumPointSize: 20
            )
            return outgoing
        }
        configuration.preferredSymbolConfigurationForImage = UIImage.SymbolConfiguration(pointSize: 16, weight: .semibold)

        let button = UIButton(configuration: configuration)
        button.addTarget(self, action: #selector(openRepository), for: .touchUpInside)
        return button
    }

    @objc private func openRepository() {
        guard let url = URL(string: "https://github.com/platojobs/SwiftInsApp") else { return }
        UIApplication.shared.open(url)
    }

    private func makePrivacyButton() -> UIButton {
        var configuration = UIButton.Configuration.tinted()
        configuration.title = localized("about.privacy")
        configuration.image = UIImage(systemName: "hand.raised")
        configuration.imagePlacement = .leading
        configuration.imagePadding = 8
        configuration.baseForegroundColor = AppTheme.accent
        configuration.cornerStyle = .large
        configuration.titleTextAttributesTransformer = UIConfigurationTextAttributesTransformer { incoming in
            var outgoing = incoming
            outgoing.font = .appFont(
                size: 16,
                weight: .semibold,
                textStyle: .callout,
                maximumPointSize: 20
            )
            return outgoing
        }
        configuration.preferredSymbolConfigurationForImage = UIImage.SymbolConfiguration(pointSize: 16, weight: .semibold)

        let button = UIButton(configuration: configuration)
        button.accessibilityIdentifier = "openPrivacyPolicy"
        button.addTarget(self, action: #selector(openPrivacyPolicy), for: .touchUpInside)
        return button
    }

    @objc private func openPrivacyPolicy() {
        guard let url = URL(string: "https://platojobs.github.io/SwiftInsApp/app-store/privacy-policy.html") else { return }
        UIApplication.shared.open(url)
    }
}

extension AboutViewController: UIDocumentPickerDelegate {

    func documentPicker(
        _ controller: UIDocumentPickerViewController,
        didPickDocumentsAt urls: [URL]
    ) {
        guard let url = urls.first else { return }
        handlePickedBackup(at: url)
    }
}
