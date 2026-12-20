import Combine
import SnapKit
import UIKit

/// 数据概览页：把收藏、收藏夹与浏览历史汇总成一页可读的数字。
///
/// 数据直接从本地存储读取，并订阅三个存储的变化，收藏或浏览后返回本页数字会立即刷新。
final class LibraryStatsViewController: BaseViewController {

    private let favoritesStore: any FavoritesStoring
    private let collectionsStore: any CollectionsStoring
    private let historyStore: any BrowsingHistoryStoring
    private var cancellables = Set<AnyCancellable>()

    private let scrollView = UIScrollView()
    private let contentStack = UIStackView()

    private let emptyCard = CardView()
    private let favoriteValueLabel = UILabel()
    private let collectionValueLabel = UILabel()
    private let collectionPhotoValueLabel = UILabel()
    private let historyValueLabel = UILabel()
    private let authorCountLabel = UILabel()
    private let authorsEmptyLabel = UILabel()
    private let authorRowsStack = UIStackView()
    /// 与 `LibraryStats.Ratio.allCases` 顺序一致的数量文案。
    private var ratioValueLabels: [UILabel] = []

    init(
        favoritesStore: (any FavoritesStoring)? = nil,
        collectionsStore: (any CollectionsStoring)? = nil,
        historyStore: (any BrowsingHistoryStoring)? = nil
    ) {
        // 默认值在 init 内解析，避免在非隔离的默认参数里访问 MainActor 单例。
        self.favoritesStore = favoritesStore ?? FavoritesStore.shared
        self.collectionsStore = collectionsStore ?? CollectionsStore.shared
        self.historyStore = historyStore ?? BrowsingHistoryStore.shared
        super.init(nibName: nil, bundle: nil)
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        title = localized("stats.title")
        setupViews()
        buildContent()
        bindStores()
        refresh()
    }

    private func setupViews() {
        scrollView.alwaysBounceVertical = true
        contentStack.axis = .vertical
        contentStack.spacing = 16

        view.addSubview(scrollView)
        scrollView.addSubview(contentStack)

        scrollView.snp.makeConstraints { make in
            make.top.equalTo(view.safeAreaLayoutGuide.snp.top)
            make.leading.trailing.bottom.equalToSuperview()
        }

        contentStack.snp.makeConstraints { make in
            make.top.equalTo(scrollView.contentLayoutGuide.snp.top).offset(20)
            make.leading.equalTo(scrollView.contentLayoutGuide.snp.leading).offset(AppTheme.Metrics.screenPadding)
            make.trailing.equalTo(scrollView.contentLayoutGuide.snp.trailing).offset(-AppTheme.Metrics.screenPadding)
            make.bottom.equalTo(scrollView.contentLayoutGuide.snp.bottom).offset(-32)
            make.width.equalTo(scrollView.frameLayoutGuide.snp.width).offset(-AppTheme.Metrics.screenPadding * 2)
        }
    }

    private func buildContent() {
        contentStack.addArrangedSubview(makeEmptyCard())
        contentStack.addArrangedSubview(makeOverviewCard())
        contentStack.addArrangedSubview(makeAuthorsCard())
        contentStack.addArrangedSubview(makeRatioCard())
    }

    private func makeEmptyCard() -> UIView {
        let cardStack = UIStackView()
        cardStack.axis = .vertical
        cardStack.alignment = .leading
        cardStack.spacing = 6

        let titleLabel = UILabel()
        titleLabel.text = localized("stats.empty.title")
        titleLabel.font = .appFont(
            size: 15,
            weight: .semibold,
            textStyle: .subheadline,
            maximumPointSize: 21
        )
        titleLabel.adjustsFontForContentSizeCategory = true
        titleLabel.textColor = AppTheme.primaryText
        titleLabel.accessibilityIdentifier = "statsEmptyTitle"

        let messageLabel = UILabel()
        messageLabel.text = localized("stats.empty.message")
        messageLabel.font = .appFont(
            size: 13,
            textStyle: .footnote,
            maximumPointSize: 18
        )
        messageLabel.adjustsFontForContentSizeCategory = true
        messageLabel.textColor = AppTheme.secondaryText
        messageLabel.numberOfLines = 0

        cardStack.addArrangedSubview(titleLabel)
        cardStack.addArrangedSubview(messageLabel)

        emptyCard.addSubview(cardStack)
        cardStack.snp.makeConstraints { make in
            make.edges.equalToSuperview().inset(16)
        }

        return emptyCard
    }

    private func makeOverviewCard() -> UIView {
        let rows: [(String, UILabel)] = [
            ("stats.favorites", makeValueLabel(identifier: "statsFavoritesValue", target: favoriteValueLabel)),
            ("stats.collections", makeValueLabel(identifier: "statsCollectionsValue", target: collectionValueLabel)),
            ("stats.collectionPhotos", makeValueLabel(identifier: "statsCollectionPhotosValue", target: collectionPhotoValueLabel)),
            ("stats.history", makeValueLabel(identifier: "statsHistoryValue", target: historyValueLabel))
        ]

        return makeCard(titleKey: "stats.section.overview", rows: rows)
    }

    private func makeAuthorsCard() -> UIView {
        let card = CardView()

        let cardStack = UIStackView()
        cardStack.axis = .vertical
        cardStack.spacing = 10

        let titleLabel = UILabel()
        titleLabel.text = localized("stats.section.authors")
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

        authorCountLabel.font = .appFont(
            size: 13,
            textStyle: .footnote,
            maximumPointSize: 18
        )
        authorCountLabel.adjustsFontForContentSizeCategory = true
        authorCountLabel.textColor = AppTheme.secondaryText
        authorCountLabel.accessibilityIdentifier = "statsAuthorCount"
        cardStack.addArrangedSubview(authorCountLabel)

        authorRowsStack.axis = .vertical
        authorRowsStack.spacing = 10
        cardStack.addArrangedSubview(authorRowsStack)

        authorsEmptyLabel.text = localized("stats.authors.empty")
        authorsEmptyLabel.font = .appFont(
            size: 13,
            textStyle: .footnote,
            maximumPointSize: 18
        )
        authorsEmptyLabel.adjustsFontForContentSizeCategory = true
        authorsEmptyLabel.textColor = AppTheme.secondaryText
        authorsEmptyLabel.numberOfLines = 0
        authorsEmptyLabel.accessibilityIdentifier = "statsAuthorsEmpty"
        cardStack.addArrangedSubview(authorsEmptyLabel)

        card.addSubview(cardStack)
        cardStack.snp.makeConstraints { make in
            make.edges.equalToSuperview().inset(16)
        }

        return card
    }

    private func makeRatioCard() -> UIView {
        ratioValueLabels = LibraryStats.Ratio.allCases.map { _ in UILabel() }

        let rows: [(String, UILabel)] = zip(LibraryStats.Ratio.allCases, ratioValueLabels).map { pair in
            (
                pair.0.titleKey,
                makeValueLabel(identifier: ratioIdentifier(pair.0), target: pair.1)
            )
        }

        return makeCard(titleKey: "stats.section.ratios", rows: rows)
    }

    private func ratioIdentifier(_ ratio: LibraryStats.Ratio) -> String {
        switch ratio {
        case .landscape:
            return "statsRatioLandscapeValue"
        case .portrait:
            return "statsRatioPortraitValue"
        case .square:
            return "statsRatioSquareValue"
        }
    }

    /// 把外部传入的 label 填充为统一的行内数值样式，并按 identifier 暴露给 UI 测试。
    private func makeValueLabel(identifier: String, target: UILabel) -> UILabel {
        target.font = .appFont(
            size: 14,
            weight: .medium,
            textStyle: .subheadline,
            maximumPointSize: 20
        )
        target.adjustsFontForContentSizeCategory = true
        target.textColor = AppTheme.primaryText
        target.textAlignment = .right
        target.setContentHuggingPriority(.required, for: .horizontal)
        target.setContentCompressionResistancePriority(.required, for: .horizontal)
        target.accessibilityIdentifier = identifier
        return target
    }

    private func makeCard(titleKey: String, rows: [(String, UILabel)]) -> UIView {
        let card = CardView()

        let cardStack = UIStackView()
        cardStack.axis = .vertical
        cardStack.spacing = 10

        let titleLabel = UILabel()
        titleLabel.text = localized(titleKey)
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

        for (key, valueLabel) in rows {
            let row = UIStackView()
            row.axis = .horizontal
            row.alignment = .firstBaseline
            row.spacing = 12

            let keyLabel = UILabel()
            keyLabel.text = localized(key)
            keyLabel.font = .appFont(
                size: 14,
                textStyle: .subheadline,
                maximumPointSize: 20
            )
            keyLabel.adjustsFontForContentSizeCategory = true
            keyLabel.textColor = AppTheme.secondaryText
            keyLabel.setContentHuggingPriority(.required, for: .horizontal)
            keyLabel.setContentCompressionResistancePriority(.required, for: .horizontal)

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

    private func bindStores() {
        Publishers.Merge3(
            favoritesStore.favoritesPublisher.map { _ in () },
            collectionsStore.collectionsPublisher.map { _ in () },
            historyStore.entriesPublisher.map { _ in () }
        )
        .receive(on: RunLoop.main)
        .sink { [weak self] in
            self?.refresh()
        }
        .store(in: &cancellables)
    }

    private func refresh() {
        let stats = LibraryStats(
            favorites: favoritesStore.favorites,
            collections: collectionsStore.collections,
            history: historyStore.entries
        )

        emptyCard.isHidden = !stats.isEmpty
        favoriteValueLabel.text = "\(stats.favoriteCount)"
        collectionValueLabel.text = "\(stats.collectionCount)"
        collectionPhotoValueLabel.text = "\(stats.collectionPhotoCount)"
        historyValueLabel.text = "\(stats.historyCount)"
        authorCountLabel.text = localized("stats.authors.count", stats.authorCount)

        authorRowsStack.isHidden = stats.topAuthors.isEmpty
        authorsEmptyLabel.isHidden = !stats.topAuthors.isEmpty
        rebuildAuthorRows(stats.topAuthors)

        for (index, ratio) in LibraryStats.Ratio.allCases.enumerated() {
            guard ratioValueLabels.indices.contains(index) else { continue }
            ratioValueLabels[index].text = localized(
                "stats.ratio.value",
                stats.count(for: ratio),
                stats.percent(for: ratio)
            )
        }
    }

    private func rebuildAuthorRows(_ authors: [LibraryStats.AuthorCount]) {
        for subview in authorRowsStack.arrangedSubviews {
            authorRowsStack.removeArrangedSubview(subview)
            subview.removeFromSuperview()
        }

        for author in authors {
            let row = UIStackView()
            row.axis = .horizontal
            row.alignment = .firstBaseline
            row.spacing = 12

            let nameLabel = UILabel()
            nameLabel.text = author.author
            nameLabel.font = .appFont(
                size: 14,
                textStyle: .subheadline,
                maximumPointSize: 20
            )
            nameLabel.adjustsFontForContentSizeCategory = true
            nameLabel.textColor = AppTheme.primaryText

            let countLabel = UILabel()
            countLabel.text = localized("stats.author.value", author.count)
            countLabel.font = .appFont(
                size: 14,
                weight: .medium,
                textStyle: .subheadline,
                maximumPointSize: 20
            )
            countLabel.adjustsFontForContentSizeCategory = true
            countLabel.textColor = AppTheme.secondaryText
            countLabel.setContentHuggingPriority(.required, for: .horizontal)
            countLabel.setContentCompressionResistancePriority(.required, for: .horizontal)

            row.addArrangedSubview(nameLabel)
            row.addArrangedSubview(countLabel)
            authorRowsStack.addArrangedSubview(row)
        }
    }
}
