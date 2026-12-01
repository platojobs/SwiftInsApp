import XCTest

/// 作者入口：详情页点按作者后，应以该作者为关键字进入搜索并展示其全部作品。
final class PhotoAuthorUITests: XCTestCase {

    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    func testTappingAuthorShowsAuthorPhotos() throws {
        let app = XCUIApplication()
        app.launch()

        let firstPhoto = app.collectionViews.cells.element(boundBy: 0)
        XCTAssertTrue(firstPhoto.waitForExistence(timeout: 60), "图库应加载出图片")
        firstPhoto.tap()

        let authorButton = app.buttons["authorLink"]
        XCTAssertTrue(authorButton.waitForExistence(timeout: 10), "详情页作者应可点按")
        let authorName = authorButton.label
        XCTAssertFalse(authorName.isEmpty, "作者按钮应展示作者名")

        authorButton.tap()

        let searchField = app.searchFields.firstMatch
        XCTAssertTrue(searchField.waitForExistence(timeout: 10), "作者页应展示搜索框")
        XCTAssertEqual(searchField.value as? String, authorName, "搜索框应带入作者名")

        XCTAssertTrue(
            app.collectionViews.cells.element(boundBy: 0).waitForExistence(timeout: 60),
            "应展示该作者的图片"
        )
    }
}
