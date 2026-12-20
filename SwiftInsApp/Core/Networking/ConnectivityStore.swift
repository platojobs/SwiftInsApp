import Combine
import Foundation

/// 全 App 共享的网络状态：离线时界面给出提示，恢复联网后由各页自行决定是否重新加载。
@MainActor
final class ConnectivityStore {

    static let shared = ConnectivityStore()

    @Published private(set) var isOffline: Bool = false

    private let monitor: (any NetworkStatusMonitoring)?

    /// 默认值在 init 内解析：UI 测试可用启动参数直接构造离线状态，真实环境监听系统网络。
    init(monitor: (any NetworkStatusMonitoring)? = nil, forceOffline: Bool? = nil) {
        let isForcedOffline = forceOffline ?? AppEnvironment.forcesOffline
        isOffline = isForcedOffline

        guard !isForcedOffline else {
            self.monitor = nil
            return
        }

        let monitor = monitor ?? PathNetworkMonitor()
        self.monitor = monitor
        monitor.start { [weak self] isOnline in
            Task { @MainActor in
                self?.apply(isOnline: isOnline)
            }
        }
    }

    deinit {
        monitor?.stop()
    }

    /// 系统只在状态真正变化时才回调，这里再去重一次，避免重复刷新界面。
    private func apply(isOnline: Bool) {
        let offline = !isOnline
        guard offline != isOffline else { return }
        isOffline = offline
    }
}
