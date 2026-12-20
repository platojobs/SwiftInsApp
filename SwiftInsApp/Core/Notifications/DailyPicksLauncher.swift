import Foundation

/// 通知点击后的跳转请求：冷启动时回调可能早于主界面就绪，用待处理标记兜底，保证请求不丢。
@MainActor
final class DailyPicksLauncher {

    static let shared = DailyPicksLauncher()
    /// 主界面监听这个通知来弹出今日精选。
    static let requestNotification = Notification.Name("dailyPicks.openRequested")

    private(set) var hasPendingRequest = false

    func requestOpen() {
        hasPendingRequest = true
        NotificationCenter.default.post(name: Self.requestNotification, object: nil)
    }

    /// 取走一次待处理请求，避免同一次点击重复弹出。
    func consume() -> Bool {
        guard hasPendingRequest else { return false }
        hasPendingRequest = false
        return true
    }
}
