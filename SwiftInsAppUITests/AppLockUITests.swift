import XCTest

/// 隐私锁入口：关于页提供隐私锁开关（真实设备 / 模拟器上开关状态取决于系统是否设置了解锁方式）。
final class AppLockUITests: XCTestCase {

    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    func testAboutPageOffersPrivacyLockSwitch() throws {
        let app = XCUIApplication()
        app.launchArguments = ["-uitest-clean-data"]
        app.launch()

        app.tabBars.buttons.element(boundBy: 4).tap()

        let lockSwitch = app.switches["appLockSwitch"]
        XCTAssertTrue(scrollToElement(lockSwitch, in: app), "关于页应提供隐私锁开关")
        XCTAssertTrue(lockSwitch.isHittable, "隐私锁开关应可操作")
    }

    /// 关于页内容较长，向下滚动直到找到目标控件。
    private func scrollToElement(_ element: XCUIElement, in app: XCUIApplication) -> Bool {
        guard element.waitForExistence(timeout: 10) else {
            // 元素可能还在屏幕外，先滚动几次再判断。
            for _ in 0..<6 where !element.exists {
                app.swipeUp()
            }
            return element.exists
        }

        for _ in 0..<6 where !element.isHittable {
            app.swipeUp()
        }
        return element.exists
    }
}
