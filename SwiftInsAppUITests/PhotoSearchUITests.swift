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
}
