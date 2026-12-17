import UIKit

/// 应用外观偏好：跟随系统、浅色或深色。
enum AppAppearance: String, CaseIterable {
    case system
    case light
    case dark

    var interfaceStyle: UIUserInterfaceStyle {
        switch self {
        case .system:
            return .unspecified
        case .light:
            return .light
        case .dark:
            return .dark
        }
    }

    var titleKey: String {
        switch self {
        case .system:
            return "appearance.system"
        case .light:
            return "appearance.light"
        case .dark:
            return "appearance.dark"
        }
    }
}

/// 外观偏好的本地存储：写入 UserDefaults，并立即应用到所有窗口。
@MainActor
enum AppAppearanceStore {

    private static let storageKey = "app.appearance"

    static var current: AppAppearance {
        get {
            AppAppearance(rawValue: UserDefaults.standard.string(forKey: storageKey) ?? "") ?? .system
        }
        set {
            UserDefaults.standard.set(newValue.rawValue, forKey: storageKey)
            apply()
        }
    }

    /// 把已保存的外观偏好应用到当前所有窗口，启动时调用一次即可。
    static func apply() {
        let style = current.interfaceStyle
        UIApplication.shared.connectedScenes
            .compactMap { $0 as? UIWindowScene }
            .flatMap(\.windows)
            .forEach { $0.overrideUserInterfaceStyle = style }
    }
}
