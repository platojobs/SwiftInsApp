import Foundation
import Network

/// 网络状态监听：只关心「能否联网」，回调在线 / 离线两种结果。
protocol NetworkStatusMonitoring: AnyObject {
    func start(handler: @escaping (Bool) -> Void)
    func stop()
}

/// 基于 `NWPathMonitor` 的默认实现：回调在后台队列触发，由调用方切回主线程。
final class PathNetworkMonitor: NetworkStatusMonitoring {

    private let monitor = NWPathMonitor()
    private let queue = DispatchQueue(label: "com.platojobs.SwiftInsApp.network")
    private var handler: ((Bool) -> Void)?
    private var isStarted = false

    func start(handler: @escaping (Bool) -> Void) {
        guard !isStarted else { return }
        isStarted = true
        self.handler = handler

        monitor.pathUpdateHandler = { [weak self] path in
            self?.handler?(path.status == .satisfied)
        }
        monitor.start(queue: queue)
    }

    func stop() {
        guard isStarted else { return }
        isStarted = false
        handler = nil
        monitor.cancel()
    }
}
