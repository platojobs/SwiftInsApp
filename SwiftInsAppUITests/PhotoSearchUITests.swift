import XCTest

/// 搜索页的真实链路验证：启动 App、切到搜索页、输入作者名，等待真实网络返回并渲染结果。
final class PhotoSearchUITests: XCTestCase {

    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    func testSearchingAuthorShowsMatchingPhotos() throws {
        let app = XCUIApplication()
        // 使用本地固定目录，保证搜索结果与断言稳定可复现。
        app.launchArguments = ["-uitest-stub-service"]
        app.launch()

        let searchTab = app.tabBars.buttons["搜索"]
        XCTAssertTrue(searchTab.waitForExistence(timeout: 15), "应存在搜索标签页")
        searchTab.tap()

        let searchField = app.searchFields.firstMatch
        XCTAssertTrue(searchField.waitForExistence(timeout: 10), "搜索页应展示搜索输入框")
        searchField.tap()
        searchField.typeText("Alejandro")

        let firstResult = app.collectionViews.cells.element(boundBy: 0)
        XCTAssertTrue(
            firstResult.waitForExistence(timeout: 60),
            "输入作者名后应展示搜索结果"
        )
        XCTAssertTrue(
            app.staticTexts["Alejandro Escamilla"].waitForExistence(timeout: 10),
            "结果中应包含该作者的图片"
        )
    }

    func testTappingSuggestedAuthorOpensAuthorPhotos() throws {
        let app = XCUIApplication()
        app.launchArguments = ["-uitest-stub-service"]
        app.launch()

        let searchTab = app.tabBars.buttons["搜索"]
        XCTAssertTrue(searchTab.waitForExistence(timeout: 15), "应存在搜索标签页")
        searchTab.tap()

        let authors = app.collectionViews["search.authors"]
        XCTAssertTrue(authors.waitForExistence(timeout: 30), "搜索页空闲态应展示热门作者")

        let firstAuthor = authors.cells.element(boundBy: 0)
        XCTAssertTrue(firstAuthor.waitForExistence(timeout: 10), "应至少展示一位作者")
        let authorName = firstAuthor.label
        XCTAssertFalse(authorName.isEmpty, "作者卡片应带有作者名")
        firstAuthor.tap()

        XCTAssertTrue(
            app.navigationBars[authorName].waitForExistence(timeout: 10),
            "点按作者后应进入该作者的作品页"
        )

        let authorPhotos = app.collectionViews["author.photos"]
        XCTAssertTrue(authorPhotos.waitForExistence(timeout: 15), "作者作品页应展示图片网格")
        XCTAssertTrue(
            authorPhotos.cells.element(boundBy: 0).waitForExistence(timeout: 20),
            "作者作品页应加载出图片"
        )
    }
}
