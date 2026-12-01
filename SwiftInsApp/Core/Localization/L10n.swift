import Foundation

/// 本地化入口：文案存放于 Resources/<语言>.lproj/Localizable.strings。
/// 开发语言为 zh-Hans，缺少对应语言时回退为中文。
func localized(_ key: String) -> String {
    NSLocalizedString(key, comment: "")
}

func localized(_ key: String, _ arguments: CVarArg...) -> String {
    String(format: NSLocalizedString(key, comment: ""), arguments: arguments)
}
