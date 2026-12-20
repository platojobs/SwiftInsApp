import XCTest

/// 收藏夹完整链路：新建收藏夹、把收藏加入收藏夹、在收藏夹中查看与移除。
final class CollectionsUITests: XCTestCase {

    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    func testCreateCollectionAndAddFavorite() throws {
        let app = XCUIApplication()
        app.launchArguments = ["-uitest-stub-service"]
        app.launch()

        let favoritesTab = app.tabBars.buttons.element(boundBy: 2)
        XCTAssertTrue(favoritesTab.waitForExistence(timeout: 15), "应存在收藏标签页")
        favoritesTab.tap()
        clearFavoritesIfNeeded(in: app)
        clearCollectionsIfNeeded(in: app)

        // 先收藏一张图片，作为加入收藏夹的素材。
        app.tabBars.buttons.element(boundBy: 0).tap()
        let firstHeart = app.collectionViews.buttons["收藏"].firstMatch
        XCTAssertTrue(firstHeart.waitForExistence(timeout: 30), "图库应加载出可收藏的图片")
        firstHeart.tap()

        favoritesTab.tap()
        let favoriteCell = app.collectionViews.cells.element(boundBy: 0)
        XCTAssertTrue(favoriteCell.waitForExistence(timeout: 10), "收藏页应展示已收藏的图片")

        // 新建收藏夹。
        let openCollections = app.buttons["openCollections"]
        XCTAssertTrue(openCollections.waitForExistence(timeout: 10), "收藏页应提供收藏夹入口")
        openCollections.tap()

        let createButton = app.buttons["createCollection"]
        XCTAssertTrue(createButton.waitForExistence(timeout: 10), "收藏夹页应提供新建入口")
        createButton.tap()

        let nameField = app.alerts.textFields.firstMatch
        XCTAssertTrue(nameField.waitForExistence(timeout: 10), "新建收藏夹应可输入名称")
        nameField.typeText("Travel")
        app.alerts.buttons["创建"].tap()

        let collectionCell = app.tables.cells.element(boundBy: 0)
        XCTAssertTrue(collectionCell.waitForExistence(timeout: 10), "新建后应展示收藏夹")
        XCTAssertEqual(collectionCell.label, "Travel")
        XCTAssertEqual(collectionCell.value as? String, "0 张图片")

        // 返回收藏页，把图片加入收藏夹。
        app.navigationBars.buttons.element(boundBy: 0).tap()
        XCTAssertTrue(favoriteCell.waitForExistence(timeout: 10), "应返回收藏页")
        favoriteCell.press(forDuration: 1.2)

        let addAction = app.buttons["添加到收藏夹"].firstMatch
        XCTAssertTrue(addAction.waitForExistence(timeout: 10), "长按应提供添加到收藏夹")
        addAction.tap()

        let collectionAction = app.buttons["Travel"].firstMatch
        XCTAssertTrue(collectionAction.waitForExistence(timeout: 10), "应可选择目标收藏夹")
        collectionAction.tap()

        let feedback = app.staticTexts["favorites.feedback"]
        XCTAssertTrue(
            feedback.waitForExistence(timeout: 10),
            "加入收藏夹后应展示成功反馈"
        )

        // 再次进入收藏夹，确认数量与内容。
        openCollections.tap()
        XCTAssertTrue(collectionCell.waitForExistence(timeout: 10), "应展示已创建的收藏夹")
        XCTAssertEqual(collectionCell.value as? String, "1 张图片", "收藏夹数量应更新")

        collectionCell.tap()
        let photos = app.collectionViews["collection.photos"]
        XCTAssertTrue(photos.waitForExistence(timeout: 10), "收藏夹详情应展示图片网格")
        XCTAssertTrue(
            photos.cells.element(boundBy: 0).waitForExistence(timeout: 20),
            "收藏夹内应展示已加入的图片"
        )
        XCTAssertEqual(app.navigationBars.firstMatch.identifier, "Travel")

        // 返回列表，长按收藏夹给它换一张封面。
        app.navigationBars.buttons.element(boundBy: 0).tap()
        XCTAssertTrue(collectionCell.waitForExistence(timeout: 10), "应返回收藏夹列表")
        collectionCell.press(forDuration: 1.2)

        let coverAction = app.buttons["封面"].firstMatch
        XCTAssertTrue(coverAction.waitForExistence(timeout: 10), "长按收藏夹应提供设置封面")
        coverAction.tap()

        let autoCover = app.buttons["coverAuto"]
        XCTAssertTrue(autoCover.waitForExistence(timeout: 10), "封面面板应提供自动封面选项")
        XCTAssertEqual(autoCover.value as? String, "已选中", "未设置过封面时应选中自动封面")

        let coverPhotos = app.collectionViews["cover.photos"]
        XCTAssertTrue(coverPhotos.waitForExistence(timeout: 10), "封面面板应展示收藏夹里的图片")
        coverPhotos.cells.element(boundBy: 0).tap()

        let coverToast = app.staticTexts["toast"]
        XCTAssertTrue(coverToast.waitForExistence(timeout: 10), "设置封面后应展示成功反馈")
        XCTAssertEqual(coverToast.label, "已更新「Travel」的封面")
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
