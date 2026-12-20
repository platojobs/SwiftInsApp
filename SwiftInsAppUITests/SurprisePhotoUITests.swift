import XCTest

/// 图库「随机一张」：点按直接进入详情，连续两次不会打开同一张。
final class SurprisePhotoUITests: XCTestCase {

    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    func testSurpriseOpensDetailWithoutRepeating() {
        let app = XCUIApplication()
        app.launchArguments = ["-uitest-stub-service"]
        app.launch()

        XCTAssertTrue(
            app.collectionViews.cells.element(boundBy: 0).waitForExistence(timeout: 60),
            "图库应加载出图片"
        )

        let surprise = app.buttons["surprisePhoto"]
        XCTAssertTrue(surprise.waitForExistence(timeout: 10), "图库应提供随机入口")
        surprise.tap()

        let meta = app.staticTexts["detail.meta"]
        XCTAssertTrue(meta.waitForExistence(timeout: 15), "随机后应进入图片详情")
        let firstMeta = meta.label

        app.navigationBars.buttons.element(boundBy: 0).tap()
        XCTAssertTrue(surprise.waitForExistence(timeout: 10), "应返回图库")

        surprise.tap()
        XCTAssertTrue(meta.waitForExistence(timeout: 15), "再次随机也应进入图片详情")
        XCTAssertNotEqual(meta.label, firstMeta, "连续两次随机不应打开同一张图片")
    }

    func testSurpriseEntryIsDisabledWhileSelecting() {
        let app = XCUIApplication()
        app.launchArguments = ["-uitest-stub-service"]
        app.launch()

        XCTAssertTrue(
            app.collectionViews.cells.element(boundBy: 0).waitForExistence(timeout: 60),
            "图库应加载出图片"
        )

        let selectButton = app.buttons["selectGallery"]
        XCTAssertTrue(selectButton.waitForExistence(timeout: 10), "图库应提供选择入口")
        selectButton.tap()

        let surprise = app.buttons["surprisePhoto"]
        XCTAssertTrue(surprise.waitForExistence(timeout: 10), "选择模式下随机入口仍应存在")
        XCTAssertFalse(surprise.isEnabled, "选择模式下随机入口应不可点按")
    }
}
