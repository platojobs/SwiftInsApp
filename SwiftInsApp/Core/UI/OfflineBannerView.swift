import SnapKit
import UIKit

/// 断网提示条：浮在标签栏上方，提醒用户当前无网络；恢复联网后由外部收起。
final class OfflineBannerView: UIView {

    private let iconView = UIImageView()
    private let textLabel = UILabel()

    override init(frame: CGRect) {
        super.init(frame: frame)

        backgroundColor = AppTheme.cardBackground
        layer.cornerRadius = 14
        layer.cornerCurve = .continuous
        layer.shadowColor = UIColor.black.cgColor
        layer.shadowOpacity = 0.12
        layer.shadowRadius = 12
        layer.shadowOffset = CGSize(width: 0, height: 4)

        iconView.image = UIImage(systemName: "wifi.slash")
        iconView.tintColor = AppTheme.secondaryText
        iconView.contentMode = .scaleAspectFit

        textLabel.text = localized("offline.banner")
        textLabel.font = .appFont(
            size: 13,
            weight: .medium,
            textStyle: .footnote,
            maximumPointSize: 18
        )
        textLabel.adjustsFontForContentSizeCategory = true
        textLabel.textColor = AppTheme.primaryText
        textLabel.numberOfLines = 0

        let stackView = UIStackView(arrangedSubviews: [iconView, textLabel])
        stackView.axis = .horizontal
        stackView.alignment = .center
        stackView.spacing = 8
        addSubview(stackView)

        iconView.snp.makeConstraints { make in
            make.width.height.equalTo(18)
        }

        stackView.snp.makeConstraints { make in
            make.edges.equalToSuperview().inset(UIEdgeInsets(top: 10, left: 14, bottom: 10, right: 14))
        }

        isAccessibilityElement = true
        accessibilityIdentifier = "offlineBanner"
        accessibilityLabel = textLabel.text
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }
}
