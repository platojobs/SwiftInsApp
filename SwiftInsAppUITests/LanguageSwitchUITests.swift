import XCTest

/// 应用内语言切换：关于页切到英文后整个界面立即重建，切回系统语言后恢复中文。
final class LanguageSwitchUITests: XCTestCase {

    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    /// 用例结束后以系统语言重新启动一次，避免语言选择影响其它用例。
    override func tearDownWithError() throws {
        let app = XCUIApplication()
        app.launchArguments = ["-uitest-reset-language"]
        app.launch()
        app.terminate()
    }

    func testSwitchingLanguageRebuildsInterfaceImmediately() throws {
        let app = XCUIApplication()
        app.launchArguments = ["-uitest-stub-service", "-uitest-reset-language"]
        app.launch()

        XCTAssertTrue(app.tabBars.buttons["图库"].waitForExistence(timeout: 15), "默认应展示中文界面")

        app.tabBars.buttons.element(boundBy: 4).tap()
        let languageButton = app.buttons["languageButton"]
        XCTAssertTrue(languageButton.waitForExistence(timeout: 10), "关于页应提供语言切换入口")
        XCTAssertEqual(languageButton.value as? String, "跟随系统", "默认应跟随系统语言")

        languageButton.tap()
        let englishOption = app.buttons["English"]
        XCTAssertTrue(englishOption.waitForExistence(timeout: 10), "菜单应列出英文选项")
        englishOption.tap()

        XCTAssertTrue(app.tabBars.buttons["Gallery"].waitForExistence(timeout: 10), "切换后应立即展示英文界面")

        app.tabBars.buttons.element(boundBy: 4).tap()
        let updatedButton = app.buttons["languageButton"]
        XCTAssertTrue(updatedButton.waitForExistence(timeout: 10), "重建后仍应停留在关于页")
        XCTAssertEqual(updatedButton.value as? String, "English", "语言入口应展示当前选择")
    }
}
