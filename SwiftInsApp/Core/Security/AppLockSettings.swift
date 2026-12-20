import Foundation

protocol AppLockSettingsStoring: AnyObject {

    var isEnabled: Bool { get set }
}

/// 隐私锁开关的持久化：只保存一个布尔值，重启后保持。
final class AppLockSettings: AppLockSettingsStoring {

    static let shared = AppLockSettings()

    private static let key = "appLock.enabled"

    private let defaults: UserDefaults

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
    }

    var isEnabled: Bool {
        get { defaults.bool(forKey: Self.key) }
        set { defaults.set(newValue, forKey: Self.key) }
    }
}
