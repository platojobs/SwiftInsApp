import XCTest

/// 浏览历史时间范围筛选：刷新记录后按今天 / 近 7 天 / 近 30 天筛选，结果与菜单选中项保持一致。
final class BrowsingHistoryFilterUITests: XCTestCase {

    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    func testFilterByDateRangeKeepsTodayEntry() {
        let app = XCUIApplication()
        app.launchArguments = ["-uitest-stub-service"]
        app.launch()

        let historyTab = app.tabBars.buttons["历史"]
        XCTAssertTrue(historyTab.waitForExistence(timeout: 15), "应存在历史标签页")
        historyTab.tap()
        clearHistoryIfNeeded(in: app)

        // 浏览一张图片，产生一条「今天」的记录。
        app.tabBars.buttons["图库"].tap()
        let firstPhoto = app.collectionViews.cells.element(boundBy: 0)
        XCTAssertTrue(firstPhoto.waitForExistence(timeout: 30), "图库应加载出图片")
        firstPhoto.tap()
        XCTAssertTrue(
            app.buttons["全屏查看"].waitForExistence(timeout: 15),
            "详情页应可进入全屏查看"
        )
        app.navigationBars.buttons.element(boundBy: 0).tap()

        historyTab.tap()
        XCTAssertTrue(
            app.collectionViews.cells.element(boundBy: 0).waitForExistence(timeout: 10),
            "浏览过的图片应出现在历史中"
        )

        let filterButton = app.buttons["filterHistory"]
        XCTAssertTrue(filterButton.waitForExistence(timeout: 10), "历史页应提供时间范围筛选")
        XCTAssertEqual(filterButton.value as? String, "全部记录", "默认查看全部记录")

        selectFilter("今天", in: app)
        XCTAssertEqual(filterButton.value as? String, "今天", "筛选按钮应反映当前范围")
        XCTAssertTrue(
            app.collectionViews.cells.element(boundBy: 0).waitForExistence(timeout: 10),
            "今天的记录应保留在筛选结果中"
        )

        selectFilter("近 7 天", in: app)
        XCTAssertEqual(filterButton.value as? String, "近 7 天")
        XCTAssertTrue(
            app.collectionViews.cells.element(boundBy: 0).waitForExistence(timeout: 10),
            "近 7 天应包含今天的记录"
        )

        selectFilter("近 30 天", in: app)
        XCTAssertEqual(filterButton.value as? String, "近 30 天")
        XCTAssertTrue(
            app.collectionViews.cells.element(boundBy: 0).waitForExistence(timeout: 10),
            "近 30 天应包含今天的记录"
        )

        selectFilter("全部记录", in: app)
        XCTAssertEqual(filterButton.value as? String, "全部记录", "可切回全部记录")
        XCTAssertTrue(app.staticTexts["今天"].waitForExistence(timeout: 10), "全部记录仍按日期分组")
    }

    private func selectFilter(_ title: String, in app: XCUIApplication) {
        let filterButton = app.buttons["filterHistory"]
        XCTAssertTrue(filterButton.waitForExistence(timeout: 10), "历史页应提供时间范围筛选")
        filterButton.tap()

        let option = app.buttons[title].firstMatch
        XCTAssertTrue(option.waitForExistence(timeout: 10), "筛选菜单应包含「\(title)」")
        option.tap()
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
