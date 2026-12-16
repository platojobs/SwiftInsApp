import XCTest

/// 收藏夹详情批量管理：全选后批量移出收藏夹，空态与数量同步更新。
final class CollectionBatchUITests: XCTestCase {

    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    func testBatchRemovePhotosFromCollection() throws {
        let app = XCUIApplication()
        app.launchArguments = ["-uitest-stub-service"]
        app.launch()

        // 清空历史运行留下的收藏夹，保证从确定状态开始。
        app.tabBars.buttons.element(boundBy: 2).tap()
        clearCollectionsIfNeeded(in: app)

        // 通过详情页把前两张图片加入同一个收藏夹。
        app.tabBars.buttons.element(boundBy: 0).tap()
        addPhotoToCollection(app, photoIndex: 0, collectionName: "Batch", createsCollection: true)
        addPhotoToCollection(app, photoIndex: 1, collectionName: "Batch", createsCollection: false)

        // 进入收藏夹，确认两张图片都在。
        app.tabBars.buttons.element(boundBy: 2).tap()
        let openCollections = app.buttons["openCollections"]
        XCTAssertTrue(openCollections.waitForExistence(timeout: 10), "收藏页应提供收藏夹入口")
        openCollections.tap()

        let collectionCell = app.tables.cells.element(boundBy: 0)
        XCTAssertTrue(collectionCell.waitForExistence(timeout: 10), "应展示新建的收藏夹")
        XCTAssertEqual(collectionCell.value as? String, "2 张图片", "两张图片都应加入收藏夹")
        collectionCell.tap()

        let photos = app.collectionViews["collection.photos"]
        XCTAssertTrue(photos.waitForExistence(timeout: 10), "收藏夹详情应展示图片网格")
        XCTAssertTrue(photos.cells.element(boundBy: 1).waitForExistence(timeout: 20), "应展示两张图片")

        // 全选后批量移出收藏夹。
        let selectButton = app.buttons["selectCollectionPhotos"]
        XCTAssertTrue(selectButton.waitForExistence(timeout: 10), "收藏夹详情应提供选择入口")
        selectButton.tap()

        let selectAllButton = app.buttons["selectAllCollection"]
        XCTAssertTrue(selectAllButton.waitForExistence(timeout: 10), "选择模式应提供全选")
        selectAllButton.tap()

        let removeButton = app.buttons["removeSelectedCollection"]
        XCTAssertTrue(removeButton.waitForExistence(timeout: 10), "选择模式应提供批量移除")
        XCTAssertEqual(removeButton.label, "移除(2)", "全选后应展示待移除数量")
        removeButton.tap()

        let feedback = app.staticTexts["toast"]
        XCTAssertTrue(feedback.waitForExistence(timeout: 10), "批量移除后应展示结果反馈")
        XCTAssertEqual(feedback.label, "已从收藏夹移除 2 张")
        XCTAssertTrue(
            app.staticTexts["收藏夹为空"].waitForExistence(timeout: 10),
            "移出全部图片后应展示空态"
        )

        // 撤销后图片应回到收藏夹。
        let undoButton = app.buttons["toast.action"]
        XCTAssertTrue(undoButton.waitForExistence(timeout: 5), "批量移除后应提供撤销入口")
        undoButton.tap()
        XCTAssertTrue(photos.cells.element(boundBy: 1).waitForExistence(timeout: 10), "撤销后图片应恢复")

        // 再次全选移除，确认列表数量同步为 0。
        selectButton.tap()
        XCTAssertTrue(selectAllButton.waitForExistence(timeout: 10), "选择模式应提供全选")
        selectAllButton.tap()
        XCTAssertTrue(removeButton.waitForExistence(timeout: 10), "选择模式应提供批量移除")
        removeButton.tap()
        XCTAssertTrue(
            app.staticTexts["收藏夹为空"].waitForExistence(timeout: 10),
            "再次移出后应回到空态"
        )

        app.navigationBars.buttons.element(boundBy: 0).tap()
        XCTAssertTrue(collectionCell.waitForExistence(timeout: 10), "应返回收藏夹列表")
        XCTAssertEqual(collectionCell.value as? String, "0 张图片", "收藏夹数量应同步")
    }

    /// 打开指定序号的图片详情，通过右上角入口加入收藏夹（可顺带新建）。
    private func addPhotoToCollection(
        _ app: XCUIApplication,
        photoIndex: Int,
        collectionName: String,
        createsCollection: Bool
    ) {
        let photo = app.collectionViews.cells.element(boundBy: photoIndex)
        XCTAssertTrue(photo.waitForExistence(timeout: 30), "图库应加载出图片")
        photo.tap()

        let addButton = app.buttons["addToCollection"]
        XCTAssertTrue(addButton.waitForExistence(timeout: 10), "详情页应提供添加到收藏夹入口")
        addButton.tap()

        if createsCollection {
            let createAction = app.buttons["新建收藏夹"].firstMatch
            XCTAssertTrue(createAction.waitForExistence(timeout: 10), "应可就地新建收藏夹")
            createAction.tap()

            let nameField = app.alerts.textFields.firstMatch
            XCTAssertTrue(nameField.waitForExistence(timeout: 10), "新建收藏夹应可输入名称")
            nameField.typeText(collectionName)
            app.alerts.buttons["创建"].tap()
        } else {
            let collectionAction = app.buttons[collectionName].firstMatch
            XCTAssertTrue(collectionAction.waitForExistence(timeout: 10), "应可选择已有收藏夹")
            collectionAction.tap()
        }

        let feedback = app.staticTexts["detail.feedback"]
        XCTAssertTrue(feedback.waitForExistence(timeout: 10), "加入收藏夹后应展示成功反馈")

        app.navigationBars.buttons.element(boundBy: 0).tap()
    }

    /// 逐个左滑删除已有收藏夹，避免上一次测试的残留影响断言。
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
