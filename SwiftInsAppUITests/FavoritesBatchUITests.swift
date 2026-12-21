import XCTest

/// 收藏批量管理：收藏两张图片后进入选择模式，全选并批量删除，收藏页应回到空状态。
final class FavoritesBatchUITests: XCTestCase {

    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    func testSelectAllAndBatchDeleteFavorites() throws {
        let app = XCUIApplication()
        app.launchArguments = ["-uitest-clean-data"]
        app.launch()

        let favoritesTab = app.tabBars.buttons.element(boundBy: 2)
        XCTAssertTrue(favoritesTab.waitForExistence(timeout: 15), "应存在收藏标签页")

        // 先通过批量删除清空历史收藏，保证测试从确定的状态开始。
        favoritesTab.tap()
        clearFavoritesIfNeeded(in: app)

        let galleryTab = app.tabBars.buttons.element(boundBy: 0)
        galleryTab.tap()

        let firstPhoto = app.collectionViews.cells.element(boundBy: 0)
        XCTAssertTrue(firstPhoto.waitForExistence(timeout: 60), "图库应加载出图片")

        let firstHeart = app.collectionViews.buttons["收藏"].firstMatch
        XCTAssertTrue(firstHeart.waitForExistence(timeout: 10), "图片应有收藏按钮")
        firstHeart.tap()

        let secondHeart = app.collectionViews.buttons["收藏"].firstMatch
        XCTAssertTrue(secondHeart.waitForExistence(timeout: 10), "应能收藏第二张图片")
        secondHeart.tap()

        favoritesTab.tap()

        let favoriteCell = app.collectionViews.cells.element(boundBy: 0)
        XCTAssertTrue(favoriteCell.waitForExistence(timeout: 10), "收藏页应展示已收藏的图片")

        let selectButton = app.buttons["selectFavorites"]
        XCTAssertTrue(selectButton.waitForExistence(timeout: 10), "收藏页应提供批量选择入口")
        selectButton.tap()

        let selectAllButton = app.buttons["selectAllFavorites"]
        XCTAssertTrue(selectAllButton.waitForExistence(timeout: 10), "选择模式应提供全选")
        selectAllButton.tap()

        let deleteButton = app.buttons["deleteSelected"]
        XCTAssertTrue(deleteButton.waitForExistence(timeout: 10), "选择模式应提供删除")
        XCTAssertTrue(deleteButton.isEnabled, "全选后删除按钮应可用")
        deleteButton.tap()

        XCTAssertTrue(
            app.staticTexts["还没有收藏"].waitForExistence(timeout: 10),
            "批量删除后收藏页应回到空状态"
        )

        // 删除后提供撤销，点按后收藏应恢复。
        let undoButton = app.buttons["toast.action"]
        XCTAssertTrue(undoButton.waitForExistence(timeout: 5), "批量删除后应提供撤销入口")
        undoButton.tap()

        XCTAssertTrue(favoriteCell.waitForExistence(timeout: 10), "撤销后收藏应恢复")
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
}
