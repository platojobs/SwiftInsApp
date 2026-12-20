import UserNotifications

/// 通知代理：点按每日精选提醒时把跳转请求交给主界面；前台收到提醒也直接展示横幅。
final class AppNotificationDelegate: NSObject, UNUserNotificationCenterDelegate {

    func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        willPresent notification: UNNotification,
        withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void
    ) {
        completionHandler([.banner, .sound])
    }

    func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        didReceive response: UNNotificationResponse,
        withCompletionHandler completionHandler: @escaping () -> Void
    ) {
        if response.notification.request.identifier == DailyPicksNotification.identifier {
            Task { @MainActor in
                DailyPicksLauncher.shared.requestOpen()
            }
        }
        completionHandler()
    }
}
