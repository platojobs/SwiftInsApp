import Combine
import Foundation

/// 界面语言偏好：切换后立即生效并写入本机，界面重建后按所选语言取文案。
///
/// 不做 `@MainActor` 隔离：`localized` 会被网络错误、导出错误等非隔离上下文调用，
/// 文案包的构建因此用锁保护，避免并发读取时重复创建。
final class LanguageStore {

    static let shared = LanguageStore()

    static let storageKey = "app.language"
    /// UI 测试用启动参数：忽略上一条用例留下的语言选择。
    static let resetLaunchArgument = "-uitest-reset-language"

    @Published private(set) var selection: AppLanguage

    private let defaults: UserDefaults
    private let lock = NSLock()
    private var cachedBundle: Bundle?

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        if ProcessInfo.processInfo.arguments.contains(Self.resetLaunchArgument) {
            defaults.removeObject(forKey: Self.storageKey)
        }
        selection = AppLanguage(rawValue: defaults.string(forKey: Self.storageKey) ?? "") ?? .system
    }

    /// 当前语言对应的文案包；跟随系统时用主包，由系统挑语言。
    var stringsBundle: Bundle {
        guard let languageCode = selection.languageCode else { return .main }

        lock.lock()
        defer { lock.unlock() }

        if let cachedBundle {
            return cachedBundle
        }

        let bundle = Bundle.main.path(forResource: languageCode, ofType: "lproj")
            .flatMap(Bundle.init(path:)) ?? .main
        cachedBundle = bundle
        return bundle
    }

    /// 取某个 key 在当前语言下的文案，缺失时回退到主包（开发语言）。
    func string(forKey key: String) -> String {
        let bundle = stringsBundle
        let text = bundle.localizedString(forKey: key, value: nil, table: nil)
        guard text == key, bundle !== Bundle.main else { return text }
        return Bundle.main.localizedString(forKey: key, value: key, table: nil)
    }

    /// 切换语言：只有选择变化时才写入并通知观察者重建界面。
    func select(_ language: AppLanguage) {
        guard language != selection else { return }

        selection = language
        defaults.set(language.rawValue, forKey: Self.storageKey)

        lock.lock()
        cachedBundle = nil
        lock.unlock()
    }
}
