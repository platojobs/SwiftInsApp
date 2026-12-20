import XCTest

/// 收藏夹合并：把来源收藏夹并入目标后删除来源，并支持从提示条撤销。
final class CollectionsMergeUITests: XCTestCase {

    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    func testMergeCollectionsMovesPhotosAndUndoRestores() {
        let app = XCUIApplication()
        app.launchArguments = ["-uitest-stub-service"]
        app.launch()

        let favoritesTab = app.tabBars.buttons.element(boundBy: 2)
        XCTAssertTrue(favoritesTab.waitForExistence(timeout: 15), "应存在收藏标签页")
        favoritesTab.tap()
        clearFavoritesIfNeeded(in: app)

        let openCollections = app.buttons["openCollections"]
        XCTAssertTrue(openCollections.waitForExistence(timeout: 10), "收藏页应提供收藏夹入口")
        openCollections.tap()
        clearCollectionsIfNeeded(in: app)

        createCollection(named: "Inbox", in: app)
        createCollection(named: "Archive", in: app)

        // 收藏一张图片并加入 Archive，作为合并的内容。
        app.navigationBars.buttons.element(boundBy: 0).tap()
        app.tabBars.buttons.element(boundBy: 0).tap()

        let heart = app.collectionViews.buttons["收藏"].firstMatch
        XCTAssertTrue(heart.waitForExistence(timeout: 30), "图库应加载出可收藏的图片")
        heart.tap()

        favoritesTab.tap()
        let favoriteCell = app.collectionViews.cells.element(boundBy: 0)
        XCTAssertTrue(favoriteCell.waitForExistence(timeout: 10), "收藏页应展示已收藏的图片")
        favoriteCell.press(forDuration: 1.2)

        let addAction = app.buttons["添加到收藏夹"].firstMatch
        XCTAssertTrue(addAction.waitForExistence(timeout: 10), "长按应提供添加到收藏夹")
        addAction.tap()

        let archiveAction = app.buttons["Archive"].firstMatch
        XCTAssertTrue(archiveAction.waitForExistence(timeout: 10), "应可选择来源收藏夹")
        archiveAction.tap()
        _ = app.staticTexts["favorites.feedback"].waitForExistence(timeout: 10)

        openCollections.tap()
        let archiveCell = app.tables.cells["Archive"]
        XCTAssertTrue(archiveCell.waitForExistence(timeout: 10), "应展示来源收藏夹")
        XCTAssertEqual(archiveCell.value as? String, "1 张图片")
        archiveCell.press(forDuration: 1.2)

        let mergeAction = app.buttons["合并到…"].firstMatch
        XCTAssertTrue(mergeAction.waitForExistence(timeout: 10), "长按收藏夹应提供合并入口")
        mergeAction.tap()

        let targetAction = app.buttons["Inbox"].firstMatch
        XCTAssertTrue(targetAction.waitForExistence(timeout: 10), "合并面板应列出其他收藏夹")
        targetAction.tap()

        let toast = app.staticTexts["toast"]
        XCTAssertTrue(toast.waitForExistence(timeout: 10), "合并后应展示结果提示")
        XCTAssertEqual(toast.label, "已将「Archive」合并到「Inbox」")

        XCTAssertTrue(
            app.tables.cells["Archive"].waitForNonExistence(timeout: 5),
            "合并后来源收藏夹应从列表消失"
        )
        let inboxCell = app.tables.cells["Inbox"]
        XCTAssertTrue(inboxCell.waitForExistence(timeout: 10), "目标收藏夹应保留")
        XCTAssertEqual(inboxCell.value as? String, "1 张图片", "目标收藏夹应包含合并进来的图片")

        // 撤销后应恢复到合并前：两个收藏夹都在，来源仍带 1 张图片。
        let undo = app.buttons["撤销"]
        XCTAssertTrue(undo.waitForExistence(timeout: 10), "合并提示应提供撤销")
        undo.tap()

        XCTAssertTrue(
            app.tables.cells["Archive"].waitForExistence(timeout: 10),
            "撤销后应恢复来源收藏夹"
        )
        XCTAssertEqual(app.tables.cells["Archive"].value as? String, "1 张图片")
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
