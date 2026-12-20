import Combine
import Foundation

/// 隐私锁：开启后离开 App 再回来需要验证，验证通过前用锁屏遮住内容。
@MainActor
final class AppLockManager {

    static let shared = AppLockManager()

    /// 是否正处于锁定状态，界面据此展示 / 收起锁屏。
    @Published private(set) var isLocked: Bool
    /// 上一次验证失败或无法开启时的提示。
    @Published private(set) var errorMessage: String?
    @Published private(set) var isAuthenticating = false

    private let settings: any AppLockSettingsStoring
    private let authenticator: any BiometricAuthenticating

    /// 默认值在 init 内解析，避免在非隔离上下文访问 MainActor 隔离的类型。
    init(
        settings: any AppLockSettingsStoring = AppLockSettings.shared,
        authenticator: (any BiometricAuthenticating)? = nil
    ) {
        self.settings = settings
        self.authenticator = authenticator ?? BiometricAuthenticator()
        self.isLocked = settings.isEnabled
    }

    var isEnabled: Bool { settings.isEnabled }
    var biometryName: String { authenticator.biometryName }
    var isAvailable: Bool { authenticator.isAvailable }

    /// 开启隐私锁：先验证一次身份，避免出现「开了却解不开」。
    func enable() async -> Bool {
        guard authenticator.isAvailable else {
            errorMessage = localized("appLock.unavailable")
            return false
        }

        let success = await authenticator.authenticate(reason: localized("appLock.enableReason"))
        guard success else {
            errorMessage = localized("appLock.failed")
            return false
        }

        settings.isEnabled = true
        errorMessage = nil
        isLocked = false
        return true
    }

    func disable() {
        settings.isEnabled = false
        errorMessage = nil
        isLocked = false
    }

    /// 离开 App 时上锁；未开启隐私锁则什么都不做。
    func lockIfNeeded() {
        guard settings.isEnabled, !isLocked else { return }
        errorMessage = nil
        isLocked = true
    }

    /// 解锁：验证成功才撤掉锁屏，失败时保留锁屏并给出提示。
    @discardableResult
    func unlock() async -> Bool {
        guard isLocked, !isAuthenticating else { return false }

        isAuthenticating = true
        errorMessage = nil
        let success = await authenticator.authenticate(reason: localized("appLock.reason"))
        isAuthenticating = false

        if success {
            isLocked = false
        } else {
            errorMessage = localized("appLock.failed")
        }
        return success
    }
}
