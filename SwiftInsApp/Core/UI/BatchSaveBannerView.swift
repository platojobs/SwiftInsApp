import SnapKit
import UIKit

/// 批量保存进度条：展示「正在保存 3/12」等进度，右侧提供取消或「重试失败项」入口。
final class BatchSaveBannerView: UIView {

    private let spinner = UIActivityIndicatorView(style: .medium)
    private let label = UILabel()
    private let actionButton = UIButton(type: .system)
    private var hideWorkItem: DispatchWorkItem?
    private var action: (() -> Void)?

    init() {
        super.init(frame: .zero)

        backgroundColor = UIColor.black.withAlphaComponent(0.82)
        layer.cornerRadius = 12
        layer.cornerCurve = .continuous
        isHidden = true
        accessibilityIdentifier = "batchSave.banner"

        spinner.color = .white
        spinner.hidesWhenStopped = true
        spinner.setContentHuggingPriority(.required, for: .horizontal)

        label.font = .appFont(
            size: 13,
            weight: .medium,
            textStyle: .footnote,
            maximumPointSize: 18
        )
        label.adjustsFontForContentSizeCategory = true
        label.textColor = .white
        label.numberOfLines = 0
        label.accessibilityIdentifier = "batchSave.text"

        var configuration = UIButton.Configuration.plain()
        configuration.baseForegroundColor = .systemYellow
        configuration.contentInsets = NSDirectionalEdgeInsets(
            top: 2,
            leading: 6,
            bottom: 2,
            trailing: 0
        )
        configuration.titleTextAttributesTransformer = UIConfigurationTextAttributesTransformer { incoming in
            var outgoing = incoming
            outgoing.font = .appFont(
                size: 13,
                weight: .semibold,
                textStyle: .footnote,
                maximumPointSize: 18
            )
            return outgoing
        }
        actionButton.configuration = configuration
        actionButton.setContentHuggingPriority(.required, for: .horizontal)
        actionButton.setContentCompressionResistancePriority(.required, for: .horizontal)
        actionButton.accessibilityIdentifier = "batchSave.action"
        actionButton.addTarget(self, action: #selector(handleAction), for: .touchUpInside)
        actionButton.isHidden = true

        let stackView = UIStackView(arrangedSubviews: [spinner, label, actionButton])
        stackView.axis = .horizontal
        stackView.alignment = .center
        stackView.spacing = 8
        addSubview(stackView)

        stackView.snp.makeConstraints { make in
            make.edges.equalToSuperview().inset(
                UIEdgeInsets(top: 8, left: 14, bottom: 8, right: 14)
            )
        }
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    /// 展示进度或结果。
    /// - Parameters:
    ///   - isRunning: 为 true 时左侧转圈，表示任务仍在进行。
    ///   - actionTitle: 传入后展示可点按的操作按钮，例如「取消」「重试失败项」。
    ///   - autoHideAfter: 大于 0 时到期自动收起，用于结果展示。
    func show(
        text: String,
        isRunning: Bool,
        actionTitle: String? = nil,
        autoHideAfter: TimeInterval = 0,
        onAction: (() -> Void)? = nil
    ) {
        hideWorkItem?.cancel()
        hideWorkItem = nil

        label.text = text
        action = onAction
        actionButton.isHidden = onAction == nil
        actionButton.configuration?.title = actionTitle

        if isRunning {
            spinner.startAnimating()
        } else {
            spinner.stopAnimating()
        }

        isHidden = false

        guard autoHideAfter > 0 else { return }
        let workItem = DispatchWorkItem { [weak self] in
            self?.hide()
        }
        hideWorkItem = workItem
        DispatchQueue.main.asyncAfter(deadline: .now() + autoHideAfter, execute: workItem)
    }

    func hide() {
        hideWorkItem?.cancel()
        hideWorkItem = nil
        action = nil
        spinner.stopAnimating()
        isHidden = true
    }

    @objc private func handleAction() {
        let action = action
        self.action = nil
        action?()
    }
}
