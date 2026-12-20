import XCTest

/// 拼贴：图库选择模式选中两张后合成拼贴，进入预览页并可保存或分享。
final class CollageUITests: XCTestCase {

    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    func testMakeCollageFromSelection() {
        let app = XCUIApplication()
        app.launchArguments = ["-uitest-stub-service"]
        app.launch()

        app.tabBars.buttons.element(boundBy: 0).tap()

        let firstPhoto = app.collectionViews.cells.element(boundBy: 0)
        XCTAssertTrue(firstPhoto.waitForExistence(timeout: 30), "图库应加载出图片")

        let selectButton = app.buttons["selectGallery"]
        XCTAssertTrue(selectButton.waitForExistence(timeout: 10), "图库应提供选择模式入口")
        selectButton.tap()

        firstPhoto.tap()
        let secondPhoto = app.collectionViews.cells.element(boundBy: 1)
        XCTAssertTrue(secondPhoto.waitForExistence(timeout: 10), "应能选中第二张图片")
        secondPhoto.tap()

        let collageButton = app.buttons["makeCollage"]
        XCTAssertTrue(collageButton.waitForExistence(timeout: 10), "选择模式应提供拼贴入口")
        XCTAssertTrue(collageButton.isEnabled, "选中两张后应可合成拼贴")
        collageButton.tap()

        // 需要先下载两张原图，网络较慢时给足时间。
        XCTAssertTrue(
            app.staticTexts["collageHint"].waitForExistence(timeout: 90),
            "下载完成后应进入拼贴预览页"
        )
        XCTAssertTrue(app.images["collagePreviewImage"].exists, "预览页应展示合成后的拼贴")
        XCTAssertTrue(app.buttons["collageSave"].exists, "预览页应可保存到相册")
        XCTAssertTrue(app.buttons["collageShare"].exists, "预览页应可分享拼贴")

        app.navigationBars.buttons.element(boundBy: 0).tap()
        // 返回后图库仍停留在选择模式，右上角是「取消」。
        XCTAssertTrue(
            app.buttons["cancelGallerySelection"].waitForExistence(timeout: 10),
            "返回后应回到图库"
        )
    }
}
