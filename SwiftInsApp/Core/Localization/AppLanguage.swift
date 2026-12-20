import Foundation

/// 应用内语言偏好：跟随系统、简体中文或英文。
enum AppLanguage: String, CaseIterable {
    case system
    case chineseSimplified = "zh-Hans"
    case english = "en"

    /// 具体语言对应的 lproj 目录名；跟随系统时没有固定目录，交给主包处理。
    var languageCode: String? {
        self == .system ? nil : rawValue
    }

    /// 选项展示名：语言名用其自身语言书写，跟随系统一项随当前界面语言变化。
    var displayName: String {
        switch self {
        case .system:
            return localized("language.system")
        case .chineseSimplified:
            return "简体中文"
        case .english:
            return "English"
        }
    }

    /// 系统首选语言对应的具体语言；App 只提供中文与英文，其余语言回退到开发语言。
    static func resolved(from preferredLanguages: [String]) -> AppLanguage {
        guard let preferred = preferredLanguages.first?.lowercased() else {
            return .chineseSimplified
        }
        if preferred.hasPrefix("zh") {
            return .chineseSimplified
        }
        if preferred.hasPrefix("en") {
            return .english
        }
        return .chineseSimplified
    }
}
