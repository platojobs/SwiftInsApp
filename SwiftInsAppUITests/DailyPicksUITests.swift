import XCTest

/// 今日精选：从图库入口进入当天推荐，可换一批，也可点开详情。
final class DailyPicksUITests: XCTestCase {

    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    func testOpenDailyPicksShuffleAndOpenDetail() throws {
        let app = XCUIApplication()
        app.launchArguments = ["-uitest-clean-data"]
        app.launch()

        XCTAssertTrue(
            app.collectionViews.cells.element(boundBy: 0).waitForExistence(timeout: 60),
            "图库应加载出图片"
        )

        let entry = app.buttons["dailyPicks"]
        XCTAssertTrue(entry.waitForExistence(timeout: 15), "图库应提供今日精选入口")
        entry.tap()

        let dateLabel = app.staticTexts["dailyPicks.date"]
        XCTAssertTrue(dateLabel.waitForExistence(timeout: 15), "今日精选应展示当天日期")
        XCTAssertTrue(dateLabel.label.contains("今日精选"), "日期标题应标明今日精选，当前为 \(dateLabel.label)")

        let grid = app.collectionViews["dailyPicks.grid"]
        XCTAssertTrue(grid.waitForExistence(timeout: 15), "今日精选应展示推荐网格")
        let firstCell = grid.cells.element(boundBy: 0)
        XCTAssertTrue(firstCell.waitForExistence(timeout: 60), "今日精选应加载出推荐图片")

        let shuffle = app.buttons["dailyPicks.shuffle"]
        XCTAssertTrue(shuffle.waitForExistence(timeout: 15), "今日精选应提供换一批")
        shuffle.tap()
        XCTAssertTrue(
            grid.cells.element(boundBy: 0).waitForExistence(timeout: 60),
            "换一批后应继续展示推荐图片"
        )

        // 加载中的蒙层会挡住点按，等新一批图片就绪后再进入详情。
        XCTAssertTrue(waitUntilHittable(firstCell, timeout: 60), "换一批后应可点开推荐图片")
        firstCell.tap()
        XCTAssertTrue(
            app.navigationBars["图片详情"].waitForExistence(timeout: 30),
            "点按推荐图片应进入详情"
        )
    }

    private func waitUntilHittable(_ element: XCUIElement, timeout: TimeInterval) -> Bool {
        let expectation = XCTNSPredicateExpectation(
            predicate: NSPredicate(format: "isHittable == true"),
            object: element
        )
        return XCTWaiter.wait(for: [expectation], timeout: timeout) == .completed
    }
}
