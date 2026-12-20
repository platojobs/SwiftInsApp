import XCTest

/// 每日精选提醒：关于页开关可开启 / 关闭提醒并给出反馈。
final class DailyPicksReminderUITests: XCTestCase {

    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    func testToggleDailyPicksReminder() {
        let app = XCUIApplication()
        // 用替身替换系统通知，避免通知权限弹窗打断用例。
        app.launchArguments = ["-uitest-stub-notifications"]
        app.launch()

        app.tabBars.buttons.element(boundBy: 4).tap()

        let reminderSwitch = app.switches["dailyPicksReminderSwitch"]
        XCTAssertTrue(scrollToElement(reminderSwitch, in: app), "关于页应提供每日精选提醒开关")

        // 上一条用例可能留下开启状态，先关掉，保证从关闭态开始。
        if (reminderSwitch.value as? String) == "1" {
            reminderSwitch.tap()
            XCTAssertTrue(
                app.staticTexts["reminderFeedback"].waitForExistence(timeout: 10),
                "关闭提醒后应给出反馈"
            )
        }

        reminderSwitch.tap()
        XCTAssertTrue(
            app.staticTexts["已开启每日精选提醒"].waitForExistence(timeout: 10),
            "开启提醒后应给出反馈"
        )
        XCTAssertEqual(reminderSwitch.value as? String, "1", "开启后开关应保持打开")

        reminderSwitch.tap()
        XCTAssertTrue(
            app.staticTexts["已关闭每日精选提醒"].waitForExistence(timeout: 10),
            "关闭提醒后应给出反馈"
        )
        XCTAssertEqual(reminderSwitch.value as? String, "0", "关闭后开关应保持关闭")
    }

    /// 关于页内容较长，向下滚动直到找到目标控件。
    private func scrollToElement(_ element: XCUIElement, in app: XCUIApplication) -> Bool {
        guard element.waitForExistence(timeout: 10) else {
            for _ in 0..<8 where !element.exists {
                app.swipeUp()
            }
            return element.exists
        }

        for _ in 0..<8 where !element.isHittable {
            app.swipeUp()
        }
        return element.exists
    }
}
