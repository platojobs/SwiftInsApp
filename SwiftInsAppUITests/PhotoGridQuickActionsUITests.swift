import XCTest

/// 图库长按快捷操作：把图片直接加入收藏夹，并在收藏夹列表中确认数量。
final class PhotoGridQuickActionsUITests: XCTestCase {

    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    func testLongPressAddsPhotoToCollectionFromGallery() throws {
        let app = XCUIApplication()
        app.launchArguments = ["-uitest-stub-service"]
        app.launch()

        // 清空历史运行留下的收藏夹，保证从确定状态开始。
        app.tabBars.buttons.element(boundBy: 2).tap()
        clearCollectionsIfNeeded(in: app)

        app.tabBars.buttons.element(boundBy: 0).tap()
        let firstPhoto = app.collectionViews.cells.element(boundBy: 0)
        XCTAssertTrue(firstPhoto.waitForExistence(timeout: 30), "图库应加载出图片")
        firstPhoto.press(forDuration: 1.2)

        let addAction = app.buttons["添加到收藏夹"].firstMatch
        XCTAssertTrue(addAction.waitForExistence(timeout: 10), "长按应提供添加到收藏夹")
        addAction.tap()

        let createAction = app.buttons["新建收藏夹"].firstMatch
        XCTAssertTrue(createAction.waitForExistence(timeout: 10), "应可就地新建收藏夹")
        createAction.tap()

        let nameField = app.alerts.textFields.firstMatch
        XCTAssertTrue(nameField.waitForExistence(timeout: 10), "新建收藏夹应可输入名称")
        nameField.typeText("Grid")
        app.alerts.buttons["创建"].tap()

        let toast = app.staticTexts["toast"]
        XCTAssertTrue(toast.waitForExistence(timeout: 10), "加入收藏夹后应展示提示")
        XCTAssertEqual(toast.label, "已添加到「Grid」")

        app.tabBars.buttons.element(boundBy: 2).tap()
        let openCollections = app.buttons["openCollections"]
        XCTAssertTrue(openCollections.waitForExistence(timeout: 10), "收藏页应提供收藏夹入口")
        openCollections.tap()

        let collectionCell = app.tables.cells.element(boundBy: 0)
        XCTAssertTrue(collectionCell.waitForExistence(timeout: 10), "应展示新建的收藏夹")
        XCTAssertEqual(collectionCell.label, "Grid")
        XCTAssertEqual(collectionCell.value as? String, "1 张图片", "长按加入的图片应计入收藏夹")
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

            if app.staticTexts["还没有收藏夹"].waitForExistence(timeout: 3) { break }
        }

        app.navigationBars.buttons.element(boundBy: 0).tap()
    }
}
