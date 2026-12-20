import Foundation

/// 每日精选提醒的通知标识：调度与点击回调共用。
enum DailyPicksNotification {
    static let identifier = "dailyPicks.reminder"
}

/// 每日精选提醒：开启后每天固定时间在本地推送一条通知，点开直接回到今日精选。
@MainActor
final class DailyPicksReminder {

    static let shared = DailyPicksReminder()

    static let storageKey = "dailyPicks.reminder.enabled"
    /// 每天提醒的时间：09:00。
    static let hour = 9
    static let minute = 0

    private(set) var isEnabled: Bool

    private let scheduler: any NotificationScheduling
    private let defaults: UserDefaults

    /// 默认值在 init 内解析：UI 测试用替身替换系统通知，避免权限弹窗打断用例。
    init(scheduler: (any NotificationScheduling)? = nil, defaults: UserDefaults = .standard) {
        self.defaults = defaults
        self.scheduler = scheduler
            ?? (AppEnvironment.usesStubNotifications ? StubNotificationScheduler() : UserNotificationScheduler())
        self.isEnabled = defaults.bool(forKey: Self.storageKey)
    }

    /// 开启：先申请通知权限，被拒绝或调度失败都保持关闭。
    func enable() async -> Bool {
        guard await scheduler.requestAuthorization() else { return false }

        do {
            try await scheduler.scheduleDaily(
                identifier: DailyPicksNotification.identifier,
                title: localized("reminder.notification.title"),
                body: localized("reminder.notification.body"),
                hour: Self.hour,
                minute: Self.minute
            )
        } catch {
            return false
        }

        defaults.set(true, forKey: Self.storageKey)
        isEnabled = true
        return true
    }

    func disable() {
        scheduler.cancel(identifier: DailyPicksNotification.identifier)
        defaults.set(false, forKey: Self.storageKey)
        isEnabled = false
    }
}
