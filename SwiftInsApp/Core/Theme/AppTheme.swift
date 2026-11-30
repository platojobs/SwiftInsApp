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
