import SnapKit
import UIKit

final class StateOverlayView: UIView {

    var onRetry: (() -> Void)?

    private let spinner = UIActivityIndicatorView(style: .large)
    private let iconView = UIImageView()
    private let titleLabel = UILabel()
    private let messageLabel = UILabel()
    private let actionButton = UIButton(type: .system)
    private let contentStack = UIStackView()

    override init(frame: CGRect) {
        super.init(frame: frame)
        setup()
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    func showLoading(_ title: String = localized("common.loading")) {
        spinner.startAnimating()
        spinner.isHidden = false
        contentStack.isHidden = true
        isHidden = false
    }

    func showEmpty(
        title: String,
        message: String,
        icon: String = "photo.on.rectangle.angled"
    ) {
        spinner.stopAnimating()
        spinner.isHidden = true
        iconView.image = UIImage(systemName: icon)
        titleLabel.text = title
        messageLabel.text = message
        actionButton.isHidden = true
        contentStack.isHidden = false
        isHidden = false
    }

    func showError(title: String = localized("common.loadFailed"), message: String) {
        spinner.stopAnimating()
        spinner.isHidden = true
        iconView.image = UIImage(systemName: "exclamationmark.triangle")
        titleLabel.text = title
        messageLabel.text = message
        actionButton.setTitle(localized("common.retry"), for: .normal)
        actionButton.isHidden = false
        contentStack.isHidden = false
        isHidden = false
    }

    func hide() {
        spinner.stopAnimating()
        spinner.isHidden = true
        isHidden = true
    }

    private func setup() {
        backgroundColor = AppTheme.background
        isHidden = true

        iconView.tintColor = AppTheme.tertiaryText
        iconView.contentMode = .scaleAspectFit
        iconView.preferredSymbolConfiguration = UIImage.SymbolConfiguration(pointSize: 40, weight: .regular)

        titleLabel.font = .appFont(
            size: 17,
            weight: .semibold,
            textStyle: .headline,
            maximumPointSize: 24
        )
        titleLabel.adjustsFontForContentSizeCategory = true
        titleLabel.textColor = AppTheme.primaryText
        titleLabel.textAlignment = .center
        titleLabel.numberOfLines = 0

        messageLabel.font = .appFont(
            size: 14,
            textStyle: .subheadline,
            maximumPointSize: 20
        )
        messageLabel.adjustsFontForContentSizeCategory = true
        messageLabel.textColor = AppTheme.secondaryText
        messageLabel.textAlignment = .center
        messageLabel.numberOfLines = 0

        actionButton.titleLabel?.font = .appFont(
            size: 15,
            weight: .semibold,
            textStyle: .body,
            maximumPointSize: 20
        )
        actionButton.titleLabel?.adjustsFontForContentSizeCategory = true
        actionButton.setTitleColor(AppTheme.accent, for: .normal)
        actionButton.addTarget(self, action: #selector(handleAction), for: .touchUpInside)
        actionButton.isHidden = true

        contentStack.axis = .vertical
        contentStack.alignment = .center
        contentStack.spacing = 10
        contentStack.setCustomSpacing(18, after: messageLabel)
        [iconView, titleLabel, messageLabel, actionButton].forEach(contentStack.addArrangedSubview)

        addSubview(spinner)
        addSubview(contentStack)

        spinner.snp.makeConstraints { make in
            make.center.equalToSuperview()
        }

        contentStack.snp.makeConstraints { make in
            make.center.equalToSuperview()
            make.leading.greaterThanOrEqualToSuperview().offset(32)
            make.trailing.lessThanOrEqualToSuperview().offset(-32)
        }
    }

    @objc private func handleAction() {
        onRetry?()
    }
}
