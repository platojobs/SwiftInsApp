import SnapKit
import UIKit

/// 轻量提示条：没有固定反馈位的列表页用它展示一次性的操作结果，2 秒后自动隐藏。
final class FeedbackToast: UIView {

    private let label = UILabel()
    private var hideWorkItem: DispatchWorkItem?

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

        addSubview(label)
        label.snp.makeConstraints { make in
            make.edges.equalToSuperview().inset(
                UIEdgeInsets(top: 8, left: 14, bottom: 8, right: 14)
            )
        }
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    /// 展示提示文案；首次调用时把自己贴到容器底部，之后复用同一实例。
    func show(_ text: String, in container: UIView, duration: TimeInterval = 2) {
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
        isHidden = false

        hideWorkItem?.cancel()
        let workItem = DispatchWorkItem { [weak self] in
            self?.isHidden = true
        }
        hideWorkItem = workItem
        DispatchQueue.main.asyncAfter(deadline: .now() + duration, execute: workItem)
    }
}
