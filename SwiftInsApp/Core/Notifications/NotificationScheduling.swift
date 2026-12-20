import Foundation
import UserNotifications

/// 通知调度抽象：单测与 UI 测试可注入替身，避免依赖系统通知权限弹窗。
protocol NotificationScheduling: AnyObject {
    func requestAuthorization() async -> Bool
    func scheduleDaily(identifier: String, title: String, body: String, hour: Int, minute: Int) async throws
    func cancel(identifier: String)
}

/// 系统通知实现：按每天固定时间重复提醒。
final class UserNotificationScheduler: NotificationScheduling {

    private let center: UNUserNotificationCenter

    init(center: UNUserNotificationCenter = .current()) {
        self.center = center
    }

    func requestAuthorization() async -> Bool {
        (try? await center.requestAuthorization(options: [.alert, .sound])) ?? false
    }

    func scheduleDaily(identifier: String, title: String, body: String, hour: Int, minute: Int) async throws {
        let content = UNMutableNotificationContent()
        content.title = title
        content.body = body
        content.sound = .default

        var components = DateComponents()
        components.hour = hour
        components.minute = minute
        let trigger = UNCalendarNotificationTrigger(dateMatching: components, repeats: true)
        try await center.add(UNNotificationRequest(identifier: identifier, content: content, trigger: trigger))
    }

    func cancel(identifier: String) {
        center.removePendingNotificationRequests(withIdentifiers: [identifier])
    }
}

/// UI 测试替身：直接视为已授权并忽略调度，不弹出系统通知权限对话框。
final class StubNotificationScheduler: NotificationScheduling {

    func requestAuthorization() async -> Bool {
        true
    }

    func scheduleDaily(identifier: String, title: String, body: String, hour: Int, minute: Int) async throws {}

    func cancel(identifier: String) {}
}
