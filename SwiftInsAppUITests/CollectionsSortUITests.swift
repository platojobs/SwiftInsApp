import XCTest

/// 收藏夹列表排序：默认按创建时间，可切换为按名称，并记住选择。
final class CollectionsSortUITests: XCTestCase {

    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    func testSortCollectionsByNameAndRememberChoice() throws {
        let app = XCUIApplication()
        app.launchArguments = ["-uitest-stub-service"]
        app.launch()

        let favoritesTab = app.tabBars.buttons.element(boundBy: 2)
        XCTAssertTrue(favoritesTab.waitForExistence(timeout: 15), "应存在收藏标签页")
        favoritesTab.tap()

        let openCollections = app.buttons["openCollections"]
        XCTAssertTrue(openCollections.waitForExistence(timeout: 10), "收藏页应提供收藏夹入口")
        openCollections.tap()
        clearCollectionsIfNeeded(in: app)

        createCollection(named: "Beta", in: app)
        createCollection(named: "Alpha", in: app)
        createCollection(named: "Apple", in: app)

        // 无论历史运行留下什么排序，先切回「最近创建」，保证起点确定。
        selectSort("最近创建", in: app)
        XCTAssertEqual(
            collectionNames(in: app),
            ["Apple", "Alpha", "Beta"],
            "最近创建的收藏夹应排在最前"
        )

        let sortButton = app.buttons["sortCollections"]
        XCTAssertTrue(sortButton.waitForExistence(timeout: 10), "收藏夹页应提供排序入口")
        sortButton.tap()

        let photosSort = app.buttons["图片数量"]
        XCTAssertTrue(photosSort.waitForExistence(timeout: 10), "排序菜单应包含按图片数量")

        let nameSort = app.buttons["按名称"]
        XCTAssertTrue(nameSort.waitForExistence(timeout: 10), "排序菜单应包含按名称")
        nameSort.tap()

        XCTAssertEqual(
            collectionNames(in: app),
            ["Alpha", "Apple", "Beta"],
            "按名称排序应忽略大小写升序排列"
        )

        // 返回收藏页再进入，确认排序选择被记住。
        app.navigationBars.buttons.element(boundBy: 0).tap()
        XCTAssertTrue(openCollections.waitForExistence(timeout: 10), "应返回收藏页")
        openCollections.tap()
        XCTAssertTrue(
            app.tables.cells["Alpha"].waitForExistence(timeout: 10),
            "应展示收藏夹列表"
        )
        XCTAssertEqual(
            collectionNames(in: app),
            ["Alpha", "Apple", "Beta"],
            "重新进入后应保持按名称排序"
        )

        // 收尾恢复默认排序，避免影响其他用例。
        selectSort("最近创建", in: app)
        XCTAssertEqual(collectionNames(in: app), ["Apple", "Alpha", "Beta"])
    }

    private func selectSort(_ title: String, in app: XCUIApplication) {
        let sortButton = app.buttons["sortCollections"]
        XCTAssertTrue(sortButton.waitForExistence(timeout: 10), "应提供排序入口")
        sortButton.tap()

        let action = app.buttons[title]
        XCTAssertTrue(action.waitForExistence(timeout: 10), "排序菜单应包含「\(title)」")
        action.tap()
    }

    private func createCollection(named name: String, in app: XCUIApplication) {
        let createButton = app.buttons["createCollection"]
        XCTAssertTrue(createButton.waitForExistence(timeout: 10), "收藏夹页应提供新建入口")
        createButton.tap()

        let nameField = app.alerts.textFields.firstMatch
        XCTAssertTrue(nameField.waitForExistence(timeout: 10), "新建收藏夹应可输入名称")
        nameField.typeText(name)
        app.alerts.buttons["创建"].tap()

        XCTAssertTrue(
            app.tables.cells[name].waitForExistence(timeout: 10),
            "应创建收藏夹「\(name)」"
        )
    }

    private func collectionNames(in app: XCUIApplication) -> [String] {
        let table = app.tables.firstMatch
        guard table.waitForExistence(timeout: 10) else { return [] }

        return (0..<table.cells.count).map { index in
            table.cells.element(boundBy: index).label
        }
    }

    /// 清空历史运行留下的收藏夹，保证从确定状态开始。
    private func clearCollectionsIfNeeded(in app: XCUIApplication) {
        for _ in 0..<6 {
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
    }
}
