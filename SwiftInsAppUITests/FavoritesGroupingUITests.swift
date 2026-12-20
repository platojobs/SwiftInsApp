import XCTest

/// 收藏页按作者分组：开启后出现作者分区标题，关闭后恢复普通网格。
final class FavoritesGroupingUITests: XCTestCase {

    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    func testGroupFavoritesByAuthorAndUngroup() {
        let app = XCUIApplication()
        app.launchArguments = ["-uitest-stub-service"]
        app.launch()

        let favoritesTab = app.tabBars.buttons.element(boundBy: 2)
        XCTAssertTrue(favoritesTab.waitForExistence(timeout: 15), "应存在收藏标签页")
        favoritesTab.tap()
        clearFavoritesIfNeeded(in: app)

        // 收藏一张图，保证分组结果只有一位作者、数量确定。
        app.tabBars.buttons.element(boundBy: 0).tap()
        let heart = app.collectionViews.buttons["收藏"].firstMatch
        XCTAssertTrue(heart.waitForExistence(timeout: 30), "图库应加载出可收藏的图片")
        heart.tap()

        favoritesTab.tap()
        XCTAssertTrue(
            app.collectionViews.cells.element(boundBy: 0).waitForExistence(timeout: 10),
            "收藏页应展示已收藏的图片"
        )

        let sortButton = app.buttons["sortFavorites"]
        XCTAssertTrue(sortButton.waitForExistence(timeout: 10), "收藏页应提供排序入口")
        sortButton.tap()

        let groupAction = app.buttons["按作者分组"]
        XCTAssertTrue(groupAction.waitForExistence(timeout: 10), "排序菜单应提供按作者分组")
        groupAction.tap()

        let header = app.staticTexts["favorites.sectionHeader"]
        XCTAssertTrue(header.waitForExistence(timeout: 10), "分组后应展示作者分区标题")
        XCTAssertEqual(header.label, "Alejandro Escamilla · 1 张")
        XCTAssertTrue(
            app.collectionViews.cells.element(boundBy: 0).waitForExistence(timeout: 10),
            "分组后网格仍应展示图片"
        )

        // 再次切换关闭分组，分区标题应消失。
        sortButton.tap()
        XCTAssertTrue(groupAction.waitForExistence(timeout: 10), "排序菜单应保留分组开关")
        groupAction.tap()

        let headerGone = XCTNSPredicateExpectation(
            predicate: NSPredicate(format: "exists == false"),
            object: header
        )
        XCTAssertEqual(
            XCTWaiter.wait(for: [headerGone], timeout: 10),
            .completed,
            "关闭分组后不应再展示作者分区标题"
        )
        XCTAssertTrue(
            app.collectionViews.cells.element(boundBy: 0).waitForExistence(timeout: 10),
            "关闭分组后网格应继续展示"
        )
    }

    /// 清空历史运行留下的收藏，保证分组标题里的数量是 1。
    private func clearFavoritesIfNeeded(in app: XCUIApplication) {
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
