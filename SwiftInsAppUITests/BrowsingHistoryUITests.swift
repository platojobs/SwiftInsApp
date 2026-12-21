import XCTest

/// 浏览历史：打开过的图片应出现在历史页，清空后回到空状态。
final class BrowsingHistoryUITests: XCTestCase {

    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    func testViewedPhotoAppearsInHistoryAndCanBeCleared() {
        let app = XCUIApplication()
        app.launchArguments = ["-uitest-clean-data"]
        app.launch()

        let historyTab = app.tabBars.buttons["历史"]
        XCTAssertTrue(historyTab.waitForExistence(timeout: 15), "应存在历史标签页")
        historyTab.tap()
        clearHistoryIfNeeded(in: app)
        XCTAssertTrue(
            app.staticTexts["还没有浏览记录"].waitForExistence(timeout: 10),
            "历史清空后应展示空状态"
        )

        app.tabBars.buttons["图库"].tap()
        let firstPhoto = app.collectionViews.cells.element(boundBy: 0)
        XCTAssertTrue(firstPhoto.waitForExistence(timeout: 60), "图库应加载出图片")
        firstPhoto.tap()
        XCTAssertTrue(
            app.buttons["全屏查看"].waitForExistence(timeout: 15),
            "详情页应可进入全屏查看"
        )

        let backButton = app.navigationBars.buttons.element(boundBy: 0)
        XCTAssertTrue(backButton.waitForExistence(timeout: 10), "详情页应有返回按钮")
        backButton.tap()

        historyTab.tap()
        XCTAssertTrue(
            app.collectionViews.cells.element(boundBy: 0).waitForExistence(timeout: 10),
            "浏览过的图片应出现在历史中"
        )
        XCTAssertTrue(
            app.staticTexts["今天"].waitForExistence(timeout: 10),
            "历史应按日期分组，展示「今天」分区标题"
        )

        let clearButton = app.buttons["clearHistory"]
        XCTAssertTrue(clearButton.waitForExistence(timeout: 10), "历史页应提供清空入口")
        clearButton.tap()

        let confirmButton = app.alerts.buttons["清空"]
        XCTAssertTrue(confirmButton.waitForExistence(timeout: 10), "清空前应弹出确认")
        confirmButton.tap()

        XCTAssertTrue(
            app.staticTexts["还没有浏览记录"].waitForExistence(timeout: 10),
            "清空后历史页应回到空状态"
        )
    }

    private func clearHistoryIfNeeded(in app: XCUIApplication) {
        let clearButton = app.buttons["clearHistory"]
        guard clearButton.waitForExistence(timeout: 5) else { return }
        clearButton.tap()

        let confirmButton = app.alerts.buttons["清空"]
        guard confirmButton.waitForExistence(timeout: 5) else { return }
        confirmButton.tap()

        _ = app.staticTexts["还没有浏览记录"].waitForExistence(timeout: 10)
    }
}
