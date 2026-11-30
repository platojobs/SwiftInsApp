import UIKit

final class CardView: UIView {

    override init(frame: CGRect) {
        super.init(frame: frame)
        backgroundColor = AppTheme.cardBackground
        layer.cornerRadius = AppTheme.Metrics.cardRadius
        layer.cornerCurve = .continuous
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }
}
