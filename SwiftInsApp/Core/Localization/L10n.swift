import Foundation

/// 本地化入口：文案存放于 Resources/<语言>.lproj/Localizable.strings。
/// 默认跟随系统语言，也可在关于页切换为简体中文或英文；缺少对应语言时回退为中文。
func localized(_ key: String) -> String {
    LanguageStore.shared.string(forKey: key)
}

func localized(_ key: String, _ arguments: CVarArg...) -> String {
    String(format: LanguageStore.shared.string(forKey: key), arguments: arguments)
}
