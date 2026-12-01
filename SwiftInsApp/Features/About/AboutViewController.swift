import SnapKit
import UIKit

final class AboutViewController: BaseViewController {

    private let scrollView = UIScrollView()
    private let contentStack = UIStackView()

    override func viewDidLoad() {
        super.viewDidLoad()
        title = "关于"
        navigationItem.largeTitleDisplayMode = .always
        setupViews()
        buildContent()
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

        contentStack.addArrangedSubview(makeCard(title: "架构", rows: [
            ("架构模式", "MVVM + Repository"),
            ("界面实现", "UIKit 纯代码，无 Storyboard"),
            ("数据绑定", "Combine"),
            ("依赖管理", "Swift Package Manager"),
            ("最低系统", "iOS 16.0")
        ]))

        contentStack.addArrangedSubview(makeCard(title: "依赖与工具", rows: [
            ("Kingfisher", "图片加载与内存 / 磁盘缓存"),
            ("Moya", "网络请求抽象与插件"),
            ("SnapKit", "纯代码 Auto Layout"),
            ("Combine", "ViewModel 与 View 绑定")
        ]))

        contentStack.addArrangedSubview(makeCard(title: "数据来源", rows: [
            ("图片 API", "picsum.photos"),
            ("分页策略", "每页 20 张，滚动加载更多"),
            ("缓存策略", "Kingfisher 默认缓存"),
            ("图片导出", "保存到相册、系统分享")
        ]))

        let repoButton = makeRepositoryButton()
        contentStack.addArrangedSubview(repoButton)
        repoButton.snp.makeConstraints { make in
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
        nameLabel.font = .systemFont(ofSize: 24, weight: .bold)
        nameLabel.textColor = AppTheme.primaryText
        nameLabel.textAlignment = .center

        let subtitleLabel = UILabel()
        subtitleLabel.text = "版本 \(versionText) · Swift & UIKit"
        subtitleLabel.font = .systemFont(ofSize: 13)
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

    private func makeCard(title: String, rows: [(String, String)]) -> UIView {
        let card = CardView()

        let cardStack = UIStackView()
        cardStack.axis = .vertical
        cardStack.spacing = 10

        let titleLabel = UILabel()
        titleLabel.text = title
        titleLabel.font = .systemFont(ofSize: 16, weight: .semibold)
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
            keyLabel.font = .systemFont(ofSize: 14)
            keyLabel.textColor = AppTheme.secondaryText
            keyLabel.setContentHuggingPriority(.required, for: .horizontal)
            keyLabel.setContentCompressionResistancePriority(.required, for: .horizontal)

            let valueLabel = UILabel()
            valueLabel.text = value
            valueLabel.font = .systemFont(ofSize: 14, weight: .medium)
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
        configuration.title = "查看 GitHub 仓库"
        configuration.image = UIImage(systemName: "link")
        configuration.imagePlacement = .leading
        configuration.imagePadding = 8
        configuration.baseForegroundColor = AppTheme.accent
        configuration.cornerStyle = .large
        configuration.titleTextAttributesTransformer = UIConfigurationTextAttributesTransformer { incoming in
            var outgoing = incoming
            outgoing.font = .systemFont(ofSize: 16, weight: .semibold)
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
}
