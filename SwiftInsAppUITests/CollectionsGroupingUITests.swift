import XCTest

/// 收藏夹详情按作者分组：开启后出现作者分区标题，关闭后恢复普通网格，且分组时不再提供拖动排序。
final class CollectionsGroupingUITests: XCTestCase {

    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    func testGroupCollectionPhotosByAuthorAndUngroup() {
        let app = XCUIApplication()
        app.launchArguments = ["-uitest-stub-service"]
        app.launch()

        let favoritesTab = app.tabBars.buttons.element(boundBy: 2)
        XCTAssertTrue(favoritesTab.waitForExistence(timeout: 15), "应存在收藏标签页")
        favoritesTab.tap()
        clearFavoritesIfNeeded(in: app)
        clearCollectionsIfNeeded(in: app)

        // 收藏一张图，作为收藏夹内唯一一张图片，分组结果只有一位作者。
        app.tabBars.buttons.element(boundBy: 0).tap()
        let heart = app.collectionViews.buttons["收藏"].firstMatch
        XCTAssertTrue(heart.waitForExistence(timeout: 30), "图库应加载出可收藏的图片")
        heart.tap()

        favoritesTab.tap()
        let favoriteCell = app.collectionViews.cells.element(boundBy: 0)
        XCTAssertTrue(favoriteCell.waitForExistence(timeout: 10), "收藏页应展示已收藏的图片")

        // 长按收藏，就地新建收藏夹并把它放进去。
        favoriteCell.press(forDuration: 1.2)
        let addAction = app.buttons["添加到收藏夹"].firstMatch
        XCTAssertTrue(addAction.waitForExistence(timeout: 10), "长按应提供添加到收藏夹")
        addAction.tap()

        let createAction = app.buttons["新建收藏夹"].firstMatch
        XCTAssertTrue(createAction.waitForExistence(timeout: 10), "选择器应支持就地新建收藏夹")
        createAction.tap()

        let nameField = app.alerts.textFields.firstMatch
        XCTAssertTrue(nameField.waitForExistence(timeout: 10), "新建收藏夹应可输入名称")
        nameField.typeText("GroupTest")
        app.alerts.buttons["创建"].tap()

        XCTAssertTrue(
            app.staticTexts["favorites.feedback"].waitForExistence(timeout: 10),
            "加入收藏夹后应展示成功反馈"
        )

        // 进入收藏夹详情。
        let openCollections = app.buttons["openCollections"]
        XCTAssertTrue(openCollections.waitForExistence(timeout: 10), "收藏页应提供收藏夹入口")
        openCollections.tap()

        let collectionCell = app.tables.cells.element(boundBy: 0)
        XCTAssertTrue(collectionCell.waitForExistence(timeout: 10), "应展示新建的收藏夹")
        collectionCell.tap()

        let photos = app.collectionViews["collection.photos"]
        XCTAssertTrue(
            photos.cells.element(boundBy: 0).waitForExistence(timeout: 20),
            "收藏夹详情应展示已加入的图片"
        )

        // 打开排序菜单里的「按作者分组」。
        let sortButton = app.buttons["sortCollection"]
        XCTAssertTrue(sortButton.waitForExistence(timeout: 10), "收藏夹详情应提供排序入口")
        sortButton.tap()

        let groupAction = app.buttons["按作者分组"].firstMatch
        XCTAssertTrue(groupAction.waitForExistence(timeout: 10), "排序菜单应提供按作者分组")
        groupAction.tap()

        let header = app.staticTexts["collection.sectionHeader"]
        XCTAssertTrue(header.waitForExistence(timeout: 10), "分组后应展示作者分区标题")
        XCTAssertEqual(header.label, "Alejandro Escamilla · 1 张")
        XCTAssertTrue(
            photos.cells.element(boundBy: 0).waitForExistence(timeout: 10),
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
            photos.cells.element(boundBy: 0).waitForExistence(timeout: 10),
            "关闭分组后网格应继续展示"
        )
    }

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

    /// 清空历史运行留下的收藏夹，保证从确定状态开始。
    private func clearCollectionsIfNeeded(in app: XCUIApplication) {
        let openCollections = app.buttons["openCollections"]
        guard openCollections.waitForExistence(timeout: 5) else { return }
        openCollections.tap()

        for _ in 0..<5 {
            let cell = app.tables.cells.element(boundBy: 0)
            guard cell.waitForExistence(timeout: 3) else { break }
            cell.swipeLeft()

            let delete = app.buttons["删除"].firstMatch
            guard delete.waitForExistence(timeout: 3) else { break }
            delete.tap()

            if app.staticTexts["还没有收藏夹"].waitForExistence(timeout: 3) {
                break
            }
        }

        app.navigationBars.buttons.element(boundBy: 0).tap()
    }
}
