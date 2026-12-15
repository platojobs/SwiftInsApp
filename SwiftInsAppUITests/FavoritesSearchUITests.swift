import XCTest

/// 收藏页搜索与排序：关键字过滤收藏，切换排序后网格继续展示。
final class FavoritesSearchUITests: XCTestCase {

    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    func testSearchFiltersFavoritesAndSortMenuApplies() throws {
        let app = XCUIApplication()
        // 使用本地固定目录，保证收藏作者名与搜索结果稳定可复现。
        app.launchArguments = ["-uitest-stub-service"]
        app.launch()

        let favoritesTab = app.tabBars.buttons.element(boundBy: 2)
        XCTAssertTrue(favoritesTab.waitForExistence(timeout: 15), "应存在收藏标签页")
        favoritesTab.tap()

        ensureFavoriteExists(in: app, favoritesTab: favoritesTab)

        let sortButton = app.buttons["sortFavorites"]
        XCTAssertTrue(sortButton.waitForExistence(timeout: 10), "收藏页应提供排序入口")
        sortButton.tap()

        let authorSort = app.buttons["按作者名"]
        XCTAssertTrue(authorSort.waitForExistence(timeout: 10), "排序菜单应包含按作者名")
        authorSort.tap()

        XCTAssertTrue(
            app.collectionViews.cells.element(boundBy: 0).waitForExistence(timeout: 10),
            "切换排序后收藏网格应继续展示"
        )

        let searchField = app.searchFields.firstMatch
        XCTAssertTrue(searchField.waitForExistence(timeout: 10), "收藏页应展示搜索框")
        searchField.tap()
        searchField.typeText("zzz")

        XCTAssertTrue(
            app.staticTexts["没有匹配的收藏"].waitForExistence(timeout: 10),
            "搜索无结果时应展示空状态"
        )

        searchField.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: 3))
        searchField.typeText("Alejandro")

        XCTAssertTrue(
            app.collectionViews.cells.element(boundBy: 0).waitForExistence(timeout: 10),
            "按作者名搜索应保留匹配的收藏"
        )
    }

    private func ensureFavoriteExists(in app: XCUIApplication, favoritesTab: XCUIElement) {
        if app.collectionViews.cells.element(boundBy: 0).waitForExistence(timeout: 5) {
            return
        }

        let galleryTab = app.tabBars.buttons.element(boundBy: 0)
        galleryTab.tap()

        let firstPhoto = app.collectionViews.cells.element(boundBy: 0)
        XCTAssertTrue(firstPhoto.waitForExistence(timeout: 60), "图库应加载出图片")

        let heart = app.collectionViews.buttons["收藏"].firstMatch
        XCTAssertTrue(heart.waitForExistence(timeout: 10), "图片应有收藏按钮")
        heart.tap()

        favoritesTab.tap()
        XCTAssertTrue(
            app.collectionViews.cells.element(boundBy: 0).waitForExistence(timeout: 10),
            "收藏页应展示已收藏的图片"
        )
    }
}
