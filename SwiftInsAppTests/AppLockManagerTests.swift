import XCTest
@testable import SwiftInsApp

/// 隐私锁：开启前验证、离开时上锁、解锁失败保留锁屏、关闭后不再上锁。
@MainActor
final class AppLockManagerTests: XCTestCase {

    private var suiteName = ""
    private var defaults: UserDefaults!

    override func setUp() {
        super.setUp()
        suiteName = "app-lock-tests-\(UUID().uuidString)"
        defaults = UserDefaults(suiteName: suiteName)
    }

    override func tearDown() {
        defaults.removePersistentDomain(forName: suiteName)
        defaults = nil
        super.tearDown()
    }

    func testEnabledLockStartsLockedAfterRelaunch() async {
        let settings = AppLockSettings(defaults: defaults)
        let manager = AppLockManager(settings: settings, authenticator: StubBiometricAuthenticator())

        let enabled = await manager.enable()
        XCTAssertTrue(enabled)
        XCTAssertTrue(settings.isEnabled, "验证通过后应写入开关")
        XCTAssertFalse(manager.isLocked, "刚开启时不需要立刻解锁")

        // 换一个实例模拟重启：开关仍开启时启动即锁定。
        let relaunched = AppLockManager(
            settings: AppLockSettings(defaults: defaults),
            authenticator: StubBiometricAuthenticator()
        )
        XCTAssertTrue(relaunched.isLocked)
    }

    func testEnableFailsWhenAuthenticationFails() async {
        let settings = AppLockSettings(defaults: defaults)
        let authenticator = StubBiometricAuthenticator()
        authenticator.result = false
        let manager = AppLockManager(settings: settings, authenticator: authenticator)

        let enabled = await manager.enable()

        XCTAssertFalse(enabled, "验证失败不应开启隐私锁")
        XCTAssertFalse(settings.isEnabled)
        XCTAssertEqual(manager.errorMessage, localized("appLock.failed"))
    }

    func testEnableFailsWithoutAvailableVerification() async {
        let settings = AppLockSettings(defaults: defaults)
        let authenticator = StubBiometricAuthenticator()
        authenticator.isAvailable = false
        let manager = AppLockManager(settings: settings, authenticator: authenticator)

        let enabled = await manager.enable()

        XCTAssertFalse(enabled)
        XCTAssertFalse(settings.isEnabled)
        XCTAssertEqual(manager.errorMessage, localized("appLock.unavailable"))
        XCTAssertEqual(authenticator.authenticateCount, 0, "设备不具备验证方式时不必发起验证")
    }

    func testLockIfNeededOnlyWhenEnabled() {
        let settings = AppLockSettings(defaults: defaults)
        let manager = AppLockManager(settings: settings, authenticator: StubBiometricAuthenticator())

        manager.lockIfNeeded()
        XCTAssertFalse(manager.isLocked, "未开启隐私锁时进入后台不应锁定")

        settings.isEnabled = true
        manager.lockIfNeeded()
        XCTAssertTrue(manager.isLocked)
    }

    func testUnlockSuccessClearsLock() async {
        let settings = AppLockSettings(defaults: defaults)
        settings.isEnabled = true
        let authenticator = StubBiometricAuthenticator()
        let manager = AppLockManager(settings: settings, authenticator: authenticator)
        XCTAssertTrue(manager.isLocked)

        let unlocked = await manager.unlock()

        XCTAssertTrue(unlocked)
        XCTAssertFalse(manager.isLocked)
        XCTAssertNil(manager.errorMessage)
        XCTAssertEqual(authenticator.authenticateCount, 1)
    }

    func testUnlockFailureKeepsLockAndShowsError() async {
        let settings = AppLockSettings(defaults: defaults)
        settings.isEnabled = true
        let authenticator = StubBiometricAuthenticator()
        authenticator.result = false
        let manager = AppLockManager(settings: settings, authenticator: authenticator)

        let unlocked = await manager.unlock()

        XCTAssertFalse(unlocked)
        XCTAssertTrue(manager.isLocked, "验证失败应继续挡住内容")
        XCTAssertEqual(manager.errorMessage, localized("appLock.failed"))
    }

    func testDisableClearsLockState() async {
        let settings = AppLockSettings(defaults: defaults)
        settings.isEnabled = true
        let manager = AppLockManager(settings: settings, authenticator: StubBiometricAuthenticator())
        XCTAssertTrue(manager.isLocked)

        manager.disable()

        XCTAssertFalse(settings.isEnabled)
        XCTAssertFalse(manager.isLocked)
        XCTAssertNil(manager.errorMessage)

        manager.lockIfNeeded()
        XCTAssertFalse(manager.isLocked, "关闭隐私锁后进入后台不应再上锁")
    }
}

/// 可控制结果的验证器替身。
@MainActor
private final class StubBiometricAuthenticator: BiometricAuthenticating {

    var isAvailable = true
    var biometryName = "面容 ID"
    var result = true
    private(set) var authenticateCount = 0

    func authenticate(reason: String) async -> Bool {
        authenticateCount += 1
        return result
    }
}
