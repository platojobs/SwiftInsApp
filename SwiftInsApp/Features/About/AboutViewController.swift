import Kingfisher
import SnapKit
import UIKit

final class AboutViewController: BaseViewController {

    private let scrollView = UIScrollView()
    private let contentStack = UIStackView()
    private let cacheSizeLabel = UILabel()
    private let cacheFeedbackLabel = UILabel()
    private let appearanceButton = UIButton(type: .system)
    private var feedbackHideWorkItem: DispatchWorkItem?

    override func viewDidLoad() {
        super.viewDidLoad()
        title = localized("tab.about")
        navigationItem.largeTitleDisplayMode = .always
        setupViews()
        buildContent()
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

        contentStack.addArrangedSubview(makeCacheCard())

        contentStack.addArrangedSubview(makeAppearanceCard())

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
        guard let url = URL(string: "https://platojobs.github.io/SwiftInsApp/privacy-policy") else { return }
        UIApplication.shared.open(url)
    }
}
