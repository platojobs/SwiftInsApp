import XCTest

/// 搜索历史：提交关键字后重启 App，历史应以胶囊形式展示，点按即可重新搜索，清空后消失。
final class PhotoSearchHistoryUITests: XCTestCase {

    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    func testSearchHistoryPersistsReusableAndClearable() throws {
        let app = XCUIApplication()
        // 使用本地固定目录，避免依赖真实网络全量索引造成偶发超时。
        app.launchArguments = ["-uitest-stub-service"]
        app.launch()

        let searchTab = app.tabBars.buttons["搜索"]
        XCTAssertTrue(searchTab.waitForExistence(timeout: 15), "应存在搜索标签页")
        searchTab.tap()

        let searchField = app.searchFields.firstMatch
        XCTAssertTrue(searchField.waitForExistence(timeout: 10), "搜索页应展示搜索输入框")
        searchField.tap()
        searchField.typeText("Alejandro\n")

        XCTAssertTrue(
            app.collectionViews.cells.element(boundBy: 0).waitForExistence(timeout: 60),
            "提交关键字后应展示搜索结果"
        )

        app.terminate()
        // 第二次启动保留数据，验证搜索历史确实写入了本机。
        app.launchArguments.append("-uitest-keep-data")
        app.launch()

        let relaunchedSearchTab = app.tabBars.buttons["搜索"]
        XCTAssertTrue(relaunchedSearchTab.waitForExistence(timeout: 15), "重启后应存在搜索标签页")
        relaunchedSearchTab.tap()

        let chip = app.buttons["Alejandro"]
        XCTAssertTrue(chip.waitForExistence(timeout: 10), "重启后应展示最近搜索历史")

        chip.tap()
        XCTAssertTrue(
            app.collectionViews.cells.element(boundBy: 0).waitForExistence(timeout: 60),
            "点按历史记录应重新搜索并展示结果"
        )

        let reusedSearchField = app.searchFields.firstMatch
        reusedSearchField.tap()
        reusedSearchField.typeText(
            String(repeating: XCUIKeyboardKey.delete.rawValue, count: "Alejandro".count)
        )

        let clearButton = app.buttons["searchHistoryClear"]
        XCTAssertTrue(clearButton.waitForExistence(timeout: 10), "清空搜索框后应重新展示历史")
        clearButton.tap()

        let clearedChip = app.buttons["Alejandro"]
        XCTAssertFalse(clearedChip.waitForExistence(timeout: 3), "清空后历史记录应消失")
    }
}
