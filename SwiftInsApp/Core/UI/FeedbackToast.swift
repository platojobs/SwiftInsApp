import SnapKit
import UIKit

/// 轻量提示条：没有固定反馈位的页面用它展示一次性操作结果，可附带「撤销」等单个操作，超时后自动隐藏。
final class FeedbackToast: UIView {

    private let label = UILabel()
    private let actionButton = UIButton(type: .system)
    private let stackView = UIStackView()
    private var hideWorkItem: DispatchWorkItem?
    private var action: (() -> Void)?

    init() {
        super.init(frame: .zero)

        backgroundColor = UIColor.black.withAlphaComponent(0.78)
        layer.cornerRadius = 12
        layer.cornerCurve = .continuous
        isHidden = true

        label.font = .appFont(
            size: 13,
            weight: .medium,
            textStyle: .footnote,
            maximumPointSize: 18
        )
        label.adjustsFontForContentSizeCategory = true
        label.textColor = .white
        label.textAlignment = .center
        label.numberOfLines = 0
        label.accessibilityIdentifier = "toast"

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
        actionButton.accessibilityIdentifier = "toast.action"
        actionButton.addTarget(self, action: #selector(handleAction), for: .touchUpInside)
        actionButton.isHidden = true

        stackView.axis = .horizontal
        stackView.alignment = .center
        stackView.spacing = 8
        stackView.addArrangedSubview(label)
        stackView.addArrangedSubview(actionButton)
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

    /// 展示提示文案；首次调用时把自己贴到容器底部，之后复用同一实例。
    /// - Parameters:
    ///   - actionTitle: 传入后展示可点按的操作按钮，例如「撤销」。
    ///   - onAction: 操作按钮的回调，点按后提示条立即隐藏。
    func show(
        _ text: String,
        in container: UIView,
        actionTitle: String? = nil,
        duration: TimeInterval = 2,
        onAction: (() -> Void)? = nil
    ) {
        if superview == nil {
            container.addSubview(self)
            snp.makeConstraints { make in
                make.centerX.equalToSuperview()
                make.bottom.equalTo(container.safeAreaLayoutGuide).offset(-84)
                make.leading.greaterThanOrEqualTo(container.safeAreaLayoutGuide).offset(20)
                make.trailing.lessThanOrEqualTo(container.safeAreaLayoutGuide).offset(-20)
            }
        }

        label.text = text
        action = onAction
        actionButton.isHidden = onAction == nil
        actionButton.configuration?.title = actionTitle
        isHidden = false

        hideWorkItem?.cancel()
        let workItem = DispatchWorkItem { [weak self] in
            self?.isHidden = true
            self?.action = nil
        }
        hideWorkItem = workItem
        DispatchQueue.main.asyncAfter(deadline: .now() + duration, execute: workItem)
    }

    @objc private func handleAction() {
        let action = action
        self.action = nil
        hideWorkItem?.cancel()
        isHidden = true
        action?()
    }
}
