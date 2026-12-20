import XCTest
@testable import SwiftInsApp

/// 网络状态：监听回调驱动离线状态，强制离线时不再启动监听。
@MainActor
final class ConnectivityStoreTests: XCTestCase {

    func testStartsOnlineAndGoesOffline() async {
        let monitor = FakeNetworkMonitor()
        let store = ConnectivityStore(monitor: monitor, forceOffline: false)

        XCTAssertTrue(monitor.isStarted, "默认应启动系统网络监听")
        XCTAssertFalse(store.isOffline)

        monitor.emit(isOnline: false)
        await waitUntil { store.isOffline }

        XCTAssertTrue(store.isOffline, "断网后应标记为离线")
    }

    func testReturnsOnlineAfterReconnect() async {
        let monitor = FakeNetworkMonitor()
        let store = ConnectivityStore(monitor: monitor, forceOffline: false)

        monitor.emit(isOnline: false)
        await waitUntil { store.isOffline }
        XCTAssertTrue(store.isOffline)

        monitor.emit(isOnline: true)
        await waitUntil { !store.isOffline }

        XCTAssertFalse(store.isOffline, "恢复联网后应撤掉离线状态")
    }

    func testForcedOfflineDoesNotStartMonitor() {
        let monitor = FakeNetworkMonitor()
        let store = ConnectivityStore(monitor: monitor, forceOffline: true)

        XCTAssertTrue(store.isOffline)
        XCTAssertFalse(monitor.isStarted, "强制离线时不再监听系统网络")
    }

    /// 等待主线程上的异步状态同步完成。
    private func waitUntil(
        timeout: TimeInterval = 2,
        _ condition: @escaping () -> Bool
    ) async {
        let deadline = Date().addingTimeInterval(timeout)
        while Date() < deadline {
            if condition() { return }
            try? await Task.sleep(nanoseconds: 20_000_000)
        }
    }
}

/// 手动触发状态变化的假监听，用于在单测里模拟断网与恢复。
private final class FakeNetworkMonitor: NetworkStatusMonitoring {

    private(set) var isStarted = false
    private var handler: ((Bool) -> Void)?

    func start(handler: @escaping (Bool) -> Void) {
        isStarted = true
        self.handler = handler
    }

    func stop() {
        isStarted = false
        handler = nil
    }

    func emit(isOnline: Bool) {
        handler?(isOnline)
    }
}
