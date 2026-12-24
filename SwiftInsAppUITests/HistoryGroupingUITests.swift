import XCTest

/// 浏览历史「按作者分组」：开启后分区标题换成作者与图片数，关闭后恢复按日期分组。
final class HistoryGroupingUITests: XCTestCase {

    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    func testGroupHistoryByAuthorAndRestoreDayGrouping() {
        let app = XCUIApplication()
        app.launchArguments = ["-uitest-stub-service"]
        app.launch()

        app.tabBars.buttons["图库"].tap()
        let firstPhoto = app.collectionViews.cells.element(boundBy: 0)
        XCTAssertTrue(firstPhoto.waitForExistence(timeout: 30), "图库应加载出图片")

        // 依次浏览两张图片，产生两条今天的记录。
        for index in 0..<2 {
            let cell = app.collectionViews.cells.element(boundBy: index)
            XCTAssertTrue(cell.waitForExistence(timeout: 10), "图库应展示第 \(index + 1) 张图片")
            cell.tap()
            XCTAssertTrue(
                app.buttons["全屏查看"].waitForExistence(timeout: 15),
                "浏览第 \(index + 1) 张图片时应进入详情"
            )
            app.navigationBars.buttons.element(boundBy: 0).tap()
        }

        app.tabBars.buttons["历史"].tap()
        XCTAssertTrue(app.staticTexts["今天"].waitForExistence(timeout: 10), "历史默认按日期分组")

        let filterButton = app.buttons["filterHistory"]
        XCTAssertTrue(filterButton.waitForExistence(timeout: 10), "历史页应提供筛选入口")
        filterButton.tap()

        let groupingOption = app.buttons["按作者分组"].firstMatch
        XCTAssertTrue(groupingOption.waitForExistence(timeout: 10), "筛选菜单应提供按作者分组")
        groupingOption.tap()

        let authorHeader = app.staticTexts["Alejandro Escamilla · 2 张"]
        XCTAssertTrue(authorHeader.waitForExistence(timeout: 10), "分组后应显示作者与图片数")
        XCTAssertFalse(app.staticTexts["今天"].exists, "按作者分组后不再按日期分区")
        XCTAssertEqual(app.collectionViews.cells.count, 2, "两条记录都应保留")

        // 再次切换关闭分组，恢复日期分区。
        filterButton.tap()
        XCTAssertTrue(groupingOption.waitForExistence(timeout: 10), "筛选菜单应保留分组开关")
        groupingOption.tap()

        XCTAssertTrue(app.staticTexts["今天"].waitForExistence(timeout: 10), "关闭分组后应恢复日期分区")
        let headerGone = XCTNSPredicateExpectation(
            predicate: NSPredicate(format: "exists == false"),
            object: authorHeader
        )
        XCTAssertEqual(
            XCTWaiter.wait(for: [headerGone], timeout: 10),
            .completed,
            "关闭分组后不应再显示作者分区标题"
        )
    }
}
