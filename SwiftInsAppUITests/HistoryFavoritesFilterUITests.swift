import XCTest

/// 浏览历史「只看已收藏」：没有收藏时给出引导，收藏过的记录在筛选后仍然保留。
final class HistoryFavoritesFilterUITests: XCTestCase {

    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    func testFavoritesOnlyFilterAndRestore() {
        let app = XCUIApplication()
        app.launchArguments = ["-uitest-stub-service"]
        app.launch()

        let historyTab = app.tabBars.buttons["历史"]
        XCTAssertTrue(historyTab.waitForExistence(timeout: 15), "应存在历史标签页")
        historyTab.tap()
        clearHistoryIfNeeded(in: app)
        clearFavoritesIfNeeded(in: app)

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

        // 还没收藏任何浏览记录时，开启筛选应得到空态与回到全部记录的入口。
        selectFavoritesOnly(in: app)
        XCTAssertTrue(
            app.staticTexts["没有已收藏的浏览记录"].waitForExistence(timeout: 10),
            "没有收藏时应给出空态提示"
        )
        let clearFiltersButton = app.buttons["查看全部记录"]
        XCTAssertTrue(clearFiltersButton.waitForExistence(timeout: 10), "空态应提供查看全部记录的入口")
        clearFiltersButton.tap()
        XCTAssertTrue(
            app.collectionViews.cells.element(boundBy: 0).waitForExistence(timeout: 10),
            "回到全部记录后应重新看到浏览记录"
        )
        XCTAssertTrue(app.staticTexts["今天"].waitForExistence(timeout: 10), "全部记录仍按日期分组")

        // 收藏这条历史记录后再开启筛选，记录应保留且只剩这一条。
        let heart = app.collectionViews.buttons["收藏"].firstMatch
        XCTAssertTrue(heart.waitForExistence(timeout: 10), "历史网格应可收藏图片")
        heart.tap()

        selectFavoritesOnly(in: app)
        XCTAssertTrue(
            app.collectionViews.cells.element(boundBy: 0).waitForExistence(timeout: 10),
            "已收藏的记录应保留在筛选结果中"
        )
        let singleCell = XCTNSPredicateExpectation(
            predicate: NSPredicate(format: "count == 1"),
            object: app.collectionViews.cells
        )
        XCTAssertEqual(
            XCTWaiter.wait(for: [singleCell], timeout: 10),
            .completed,
            "只剩已收藏的那条记录"
        )
        XCTAssertFalse(
            app.staticTexts["没有已收藏的浏览记录"].exists,
            "有已收藏记录时不应再展示空态"
        )

        // 再次切换关闭筛选，恢复全部记录。
        selectFavoritesOnly(in: app)
        XCTAssertTrue(
            app.collectionViews.cells.element(boundBy: 0).waitForExistence(timeout: 10),
            "关闭筛选后应继续展示浏览记录"
        )
    }

    private func selectFavoritesOnly(in app: XCUIApplication) {
        let filterButton = app.buttons["filterHistory"]
        XCTAssertTrue(filterButton.waitForExistence(timeout: 10), "历史页应提供筛选入口")
        filterButton.tap()

        let option = app.buttons["只看已收藏"].firstMatch
        XCTAssertTrue(option.waitForExistence(timeout: 10), "筛选菜单应提供「只看已收藏」")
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

    /// 清空历史运行留下的收藏，保证「只看已收藏」结果里只有本用例收藏的那张。
    private func clearFavoritesIfNeeded(in app: XCUIApplication) {
        app.tabBars.buttons.element(boundBy: 2).tap()

        let favoriteCell = app.collectionViews.cells.element(boundBy: 0)
        guard favoriteCell.waitForExistence(timeout: 5) else { return }

        let selectButton = app.buttons["selectFavorites"]
        guard selectButton.waitForExistence(timeout: 5) else { return }
        selectButton.tap()

        let selectAllButton = app.buttons["selectAllFavorites"]
        guard selectAllButton.waitForExistence(timeout: 5) else { return }
        selectAllButton.tap()

        let deleteButton = app.buttons["deleteSelected"]
        guard deleteButton.waitForExistence(timeout: 5) else { return }
        deleteButton.tap()

        _ = app.staticTexts["还没有收藏"].waitForExistence(timeout: 10)
    }
}
