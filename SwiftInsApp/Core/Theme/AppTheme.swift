import UIKit

enum AppTheme {

    enum Metrics {
        static let cornerRadius: CGFloat = 14
        static let cardRadius: CGFloat = 16
        static let screenPadding: CGFloat = 20
        static let itemSpacing: CGFloat = 12
    }

    static let accent = UIColor(hex: 0x2F6BFF)
    static var background: UIColor { .systemGroupedBackground }
    static var cardBackground: UIColor { .secondarySystemGroupedBackground }
    static var primaryText: UIColor { .label }
    static var secondaryText: UIColor { .secondaryLabel }
    static var tertiaryText: UIColor { .tertiaryLabel }
    static var separator: UIColor { .separator }
}

extension UIFont {

    /// 自定义字号按 Dynamic Type 缩放；通过上限避免紧凑布局在大字号下被撑破。
    static func appFont(
        size: CGFloat,
        weight: UIFont.Weight = .regular,
        textStyle: UIFont.TextStyle = .body,
        maximumPointSize: CGFloat
    ) -> UIFont {
        let base = UIFont.systemFont(ofSize: size, weight: weight)
        return UIFontMetrics(forTextStyle: textStyle)
            .scaledFont(for: base, maximumPointSize: maximumPointSize)
    }
}
