import XCTest

/// 「选择同作者」：从图库与收藏页的长按菜单进入选择模式，只选中同一作者的图片。
final class SameAuthorSelectionUITests: XCTestCase {

    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    func testSelectSameAuthorFromGalleryLongPress() {
        let app = XCUIApplication()
        app.launchArguments = ["-uitest-stub-service"]
        app.launch()

        let galleryTab = app.tabBars.buttons["图库"]
        XCTAssertTrue(galleryTab.waitForExistence(timeout: 15), "应存在图库标签页")
        galleryTab.tap()

        let firstCell = app.collectionViews.cells.element(boundBy: 0)
        XCTAssertTrue(firstCell.waitForExistence(timeout: 30), "图库应加载出图片")
        firstCell.press(forDuration: 1.2)

        let action = app.buttons["选择同作者"].firstMatch
        XCTAssertTrue(action.waitForExistence(timeout: 10), "长按菜单应提供选择同作者")
        action.tap()

        let selectAllButton = app.buttons["selectAllGallery"]
        XCTAssertTrue(selectAllButton.waitForExistence(timeout: 10), "应进入选择模式")
        XCTAssertEqual(selectAllButton.label, "取消全选", "图库里的同作者图片应被全部选中")

        app.buttons["cancelGallerySelection"].tap()
        XCTAssertTrue(
            app.buttons["selectGallery"].waitForExistence(timeout: 10),
            "取消选择后应回到普通浏览状态"
        )
    }

    func testSelectSameAuthorFromFavoritesLongPress() {
        let app = XCUIApplication()
        app.launchArguments = ["-uitest-stub-service"]
        app.launch()

        let favoritesTab = app.tabBars.buttons.element(boundBy: 2)
        XCTAssertTrue(favoritesTab.waitForExistence(timeout: 15), "应存在收藏标签页")
        favoritesTab.tap()
        clearFavoritesIfNeeded(in: app)

        // 只收藏一张图，选中同作者后应恰好选中这一张。
        app.tabBars.buttons["图库"].tap()
        let heart = app.collectionViews.buttons["收藏"].firstMatch
        XCTAssertTrue(heart.waitForExistence(timeout: 30), "图库应加载出可收藏的图片")
        heart.tap()

        favoritesTab.tap()
        let favoriteCell = app.collectionViews.cells.element(boundBy: 0)
        XCTAssertTrue(favoriteCell.waitForExistence(timeout: 10), "收藏页应展示已收藏的图片")
        favoriteCell.press(forDuration: 1.2)

        let action = app.buttons["选择同作者"].firstMatch
        XCTAssertTrue(action.waitForExistence(timeout: 10), "长按菜单应提供选择同作者")
        action.tap()

        let deleteButton = app.buttons["deleteSelected"]
        XCTAssertTrue(deleteButton.waitForExistence(timeout: 10), "应进入选择模式")
        XCTAssertEqual(deleteButton.label, "删除(1)", "只选中同作者的那一张收藏")

        app.buttons["cancelSelection"].tap()
        XCTAssertTrue(
            app.buttons["selectFavorites"].waitForExistence(timeout: 10),
            "取消选择后应回到普通浏览状态"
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
}
