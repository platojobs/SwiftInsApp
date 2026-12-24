import XCTest

/// 搜索页「匹配作者」快捷入口：输入作者名后出现作者胶囊，点按直接进入该作者作品页。
final class SearchAuthorSuggestionUITests: XCTestCase {

    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    func testAuthorSuggestionOpensAuthorPhotos() {
        let app = XCUIApplication()
        app.launchArguments = ["-uitest-stub-service"]
        app.launch()

        app.tabBars.buttons["搜索"].tap()
        let searchField = app.searchFields.firstMatch
        XCTAssertTrue(searchField.waitForExistence(timeout: 10), "搜索页应展示输入框")
        searchField.tap()
        searchField.typeText("Alejandro")

        let suggestion = app.buttons["Alejandro Escamilla"].firstMatch
        XCTAssertTrue(suggestion.waitForExistence(timeout: 20), "输入作者名后应出现匹配作者入口")

        suggestion.tap()
        XCTAssertTrue(
            app.navigationBars["Alejandro Escamilla"].waitForExistence(timeout: 15),
            "点按匹配作者应进入该作者作品页"
        )
        XCTAssertTrue(
            app.collectionViews.cells.element(boundBy: 0).waitForExistence(timeout: 20),
            "作者作品页应展示作品"
        )

        app.navigationBars.buttons.element(boundBy: 0).tap()

        // 关键词变得没有匹配作者时，快捷入口应收起。
        let suggestionBack = app.buttons["Alejandro Escamilla"].firstMatch
        XCTAssertTrue(suggestionBack.waitForExistence(timeout: 15), "返回后仍应保留匹配作者入口")

        let field = app.searchFields.firstMatch
        field.tap()
        field.typeText("zzz")

        let suggestionGone = XCTNSPredicateExpectation(
            predicate: NSPredicate(format: "exists == false"),
            object: suggestionBack
        )
        XCTAssertEqual(
            XCTWaiter.wait(for: [suggestionGone], timeout: 15),
            .completed,
            "没有匹配作者时应收起快捷入口"
        )
    }
}
