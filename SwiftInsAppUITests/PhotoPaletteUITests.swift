import XCTest

/// 详情页主色板：图片加载后展示色块，点按色块复制色值并给出提示。
final class PhotoPaletteUITests: XCTestCase {

    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    func testDetailShowsPaletteAndCopiesHex() {
        let app = XCUIApplication()
        app.launchArguments = ["-uitest-stub-service"]
        app.launch()

        app.tabBars.buttons.element(boundBy: 0).tap()

        let firstPhoto = app.collectionViews.cells.element(boundBy: 0)
        XCTAssertTrue(firstPhoto.waitForExistence(timeout: 30), "图库应加载出图片")
        firstPhoto.tap()

        XCTAssertTrue(
            app.buttons["全屏查看"].waitForExistence(timeout: 15),
            "应进入图片详情页"
        )

        // 预览图下载完成后才会提取主色。
        let firstSwatch = app.descendants(matching: .any)
            .matching(identifier: "paletteColor0")
            .firstMatch
        XCTAssertTrue(
            firstSwatch.waitForExistence(timeout: 60),
            "详情页应展示主色板"
        )

        let hex = firstSwatch.label
        XCTAssertTrue(hex.hasPrefix("#"), "色块应暴露十六进制色值")
        XCTAssertEqual(hex.count, 7, "色值应为 #RRGGBB")

        firstSwatch.tap()
        let feedback = app.staticTexts["detail.feedback"]
        XCTAssertTrue(feedback.waitForExistence(timeout: 5), "复制后应给出提示")
        XCTAssertEqual(feedback.label, "已复制 \(hex)", "提示应包含复制到的色值")
    }
}
