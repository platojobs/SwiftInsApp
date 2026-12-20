import XCTest
@testable import SwiftInsApp

/// 每日精选提醒：通知权限、调度内容、开关持久化与通知点击后的跳转请求。
@MainActor
final class DailyPicksReminderTests: XCTestCase {

    private var suiteName = ""
    private var defaults: UserDefaults!

    override func setUp() {
        super.setUp()
        suiteName = "DailyPicksReminderTests-\(UUID().uuidString)"
        defaults = UserDefaults(suiteName: suiteName)
    }

    override func tearDown() {
        defaults.removePersistentDomain(forName: suiteName)
        defaults = nil
        super.tearDown()
    }

    func testEnableSchedulesDailyReminder() async {
        let scheduler = FakeNotificationScheduler()
        let reminder = DailyPicksReminder(scheduler: scheduler, defaults: defaults)

        let enabled = await reminder.enable()

        XCTAssertTrue(enabled)
        XCTAssertTrue(reminder.isEnabled)
        XCTAssertEqual(scheduler.scheduledRequests.count, 1)

        let request = scheduler.scheduledRequests.first
        XCTAssertEqual(request?.identifier, DailyPicksNotification.identifier)
        XCTAssertEqual(request?.hour, DailyPicksReminder.hour)
        XCTAssertEqual(request?.minute, DailyPicksReminder.minute)
        XCTAssertFalse(request?.title.isEmpty ?? true, "提醒通知应有标题")
        XCTAssertFalse(request?.body.isEmpty ?? true, "提醒通知应有正文")
        XCTAssertTrue(defaults.bool(forKey: DailyPicksReminder.storageKey), "开关状态应写入本机")
    }

    func testEnableWithoutPermissionKeepsReminderOff() async {
        let scheduler = FakeNotificationScheduler()
        scheduler.isAuthorized = false
        let reminder = DailyPicksReminder(scheduler: scheduler, defaults: defaults)

        let enabled = await reminder.enable()

        XCTAssertFalse(enabled)
        XCTAssertFalse(reminder.isEnabled)
        XCTAssertTrue(scheduler.scheduledRequests.isEmpty, "未授权时不应创建提醒")
        XCTAssertFalse(defaults.bool(forKey: DailyPicksReminder.storageKey))
    }

    func testScheduleFailureKeepsReminderOff() async {
        let scheduler = FakeNotificationScheduler()
        scheduler.scheduleError = URLError(.cannotConnectToHost)
        let reminder = DailyPicksReminder(scheduler: scheduler, defaults: defaults)

        let enabled = await reminder.enable()

        XCTAssertFalse(enabled)
        XCTAssertFalse(reminder.isEnabled)
        XCTAssertFalse(defaults.bool(forKey: DailyPicksReminder.storageKey))
    }

    func testDisableCancelsReminderAndPersists() async {
        let scheduler = FakeNotificationScheduler()
        let reminder = DailyPicksReminder(scheduler: scheduler, defaults: defaults)
        _ = await reminder.enable()

        reminder.disable()

        XCTAssertFalse(reminder.isEnabled)
        XCTAssertEqual(scheduler.cancelledIdentifiers, [DailyPicksNotification.identifier])
        XCTAssertFalse(defaults.bool(forKey: DailyPicksReminder.storageKey))
    }

    func testRestoresSavedState() {
        defaults.set(true, forKey: DailyPicksReminder.storageKey)

        let reminder = DailyPicksReminder(scheduler: FakeNotificationScheduler(), defaults: defaults)

        XCTAssertTrue(reminder.isEnabled, "重启后应恢复提醒开关")
    }

    func testLauncherConsumesRequestOnce() {
        let launcher = DailyPicksLauncher()

        XCTAssertFalse(launcher.consume(), "没有请求时不应消费")

        launcher.requestOpen()
        XCTAssertTrue(launcher.hasPendingRequest, "点击通知后应记下待处理请求")
        XCTAssertTrue(launcher.consume())
        XCTAssertFalse(launcher.consume(), "同一请求只消费一次")
    }
}

/// 记录调度内容的假通知中心，用于验证提醒参数。
private final class FakeNotificationScheduler: NotificationScheduling {

    struct Request {
        let identifier: String
        let title: String
        let body: String
        let hour: Int
        let minute: Int
    }

    var isAuthorized = true
    var scheduleError: Error?
    private(set) var scheduledRequests: [Request] = []
    private(set) var cancelledIdentifiers: [String] = []

    func requestAuthorization() async -> Bool {
        isAuthorized
    }

    func scheduleDaily(identifier: String, title: String, body: String, hour: Int, minute: Int) async throws {
        if let scheduleError {
            throw scheduleError
        }
        scheduledRequests.append(
            Request(identifier: identifier, title: title, body: body, hour: hour, minute: minute)
        )
    }

    func cancel(identifier: String) {
        cancelledIdentifiers.append(identifier)
    }
}
