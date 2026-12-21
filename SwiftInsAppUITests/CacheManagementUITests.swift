import XCTest

/// 关于页缓存管理：展示缓存占用，确认后清理缓存并给出反馈。
final class CacheManagementUITests: XCTestCase {

    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    func testClearCacheFromAbout() throws {
        let app = XCUIApplication()
        app.launchArguments = ["-uitest-clean-data"]
        app.launch()

        let aboutTab = app.tabBars.buttons.element(boundBy: 4)
        XCTAssertTrue(aboutTab.waitForExistence(timeout: 15), "应存在关于标签页")
        aboutTab.tap()

        let sizeLabel = app.staticTexts["cacheSizeLabel"]
        XCTAssertTrue(sizeLabel.waitForExistence(timeout: 10), "关于页应展示缓存占用")

        let clearButton = app.buttons["clearCache"]
        XCTAssertTrue(clearButton.waitForExistence(timeout: 10), "关于页应提供清理缓存入口")
        clearButton.tap()

        let confirmButton = app.alerts.buttons["清理"]
        XCTAssertTrue(confirmButton.waitForExistence(timeout: 10), "清理缓存前应弹出确认")
        confirmButton.tap()

        XCTAssertTrue(
            app.staticTexts["已清理缓存"].waitForExistence(timeout: 15),
            "清理完成后应展示反馈"
        )
    }
}
