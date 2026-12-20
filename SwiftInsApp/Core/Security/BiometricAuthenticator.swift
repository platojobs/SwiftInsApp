import LocalAuthentication

@MainActor
protocol BiometricAuthenticating {

    /// 设备是否具备可用的验证方式（面容 ID / 触控 ID 或设备密码）。
    var isAvailable: Bool { get }

    /// 验证方式名称，用于界面文案。
    var biometryName: String { get }

    /// 触发一次系统验证，成功返回 true。
    func authenticate(reason: String) async -> Bool
}

/// 系统生物识别 / 密码验证的封装，便于在测试中替换。
struct BiometricAuthenticator: BiometricAuthenticating {

    var isAvailable: Bool {
        var error: NSError?
        return LAContext().canEvaluatePolicy(.deviceOwnerAuthentication, error: &error)
    }

    var biometryName: String {
        let context = LAContext()
        var error: NSError?
        context.canEvaluatePolicy(.deviceOwnerAuthentication, error: &error)

        switch context.biometryType {
        case .faceID:
            return localized("appLock.faceID")
        case .touchID:
            return localized("appLock.touchID")
        case .opticID:
            return localized("appLock.opticID")
        default:
            return localized("appLock.passcode")
        }
    }

    /// 允许系统在生物识别失败后退回设备密码，避免开了锁却打不开。
    func authenticate(reason: String) async -> Bool {
        let context = LAContext()
        return await withCheckedContinuation { continuation in
            context.evaluatePolicy(.deviceOwnerAuthentication, localizedReason: reason) { success, _ in
                continuation.resume(returning: success)
            }
        }
    }
}
