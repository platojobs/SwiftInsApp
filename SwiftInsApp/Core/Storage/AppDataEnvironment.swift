import Foundation

/// App 本地数据目录与 UI 测试数据隔离规则。
///
/// UI 测试默认在每次启动时清空收藏、收藏夹、浏览历史、关注作者与各项偏好，
/// 保证用例单独运行与全量运行的初始状态一致，也不影响开发者本机的数据；
/// 需要验证「重启后仍然保留」的用例，第二次启动时带上 `-uitest-keep-data`。
enum AppDataEnvironment {

    /// UI 测试用启动参数：在保留已有数据的前提下重启。
    static let keepDataLaunchArgument = "-uitest-keep-data"

    /// 是否处于 UI 测试环境：带任意 `-uitest-` 启动参数即视为测试。
    static var isUITesting: Bool {
        ProcessInfo.processInfo.arguments.contains { $0.hasPrefix("-uitest-") }
    }

    /// 本地数据的根目录：测试环境单独用一个目录，与正式数据完全分开。
    static var storageDirectory: URL {
        let base = FileManager.default.urls(
            for: .applicationSupportDirectory,
            in: .userDomainMask
        )[0]
        return base.appendingPathComponent(
            isUITesting ? "SwiftInsAppUITests" : "SwiftInsApp",
            isDirectory: true
        )
    }

    /// 启动时清理上一条用例留下的数据与偏好；只在 UI 测试环境下生效。
    static func resetUITestDataIfNeeded() {
        guard
            isUITesting,
            !ProcessInfo.processInfo.arguments.contains(keepDataLaunchArgument)
        else { return }

        try? FileManager.default.removeItem(at: storageDirectory)

        if let bundleID = Bundle.main.bundleIdentifier {
            UserDefaults.standard.removePersistentDomain(forName: bundleID)
        }
    }
}
