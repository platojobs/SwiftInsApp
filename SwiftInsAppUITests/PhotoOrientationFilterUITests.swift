import XCTest

/// 图库比例筛选：菜单可切换全部 / 横图 / 竖图 / 方图，筛选后要么展示图片，要么给出清除筛选的空态。
final class PhotoOrientationFilterUITests: XCTestCase {

    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    func testFilterGalleryByOrientation() throws {
        let app = XCUIApplication()
        app.launchArguments = ["-uitest-clean-data"]
        app.launch()

        let firstCell = app.collectionViews.cells.element(boundBy: 0)
        XCTAssertTrue(firstCell.waitForExistence(timeout: 30), "图库应加载出图片")

        let filterItem = app.buttons["photoFilter"]
        XCTAssertTrue(filterItem.waitForExistence(timeout: 10), "图库应提供比例筛选入口")
        XCTAssertEqual(filterItem.value as? String, "全部比例", "默认不筛选")

        filterItem.tap()
        let portrait = app.buttons["竖图"].firstMatch
        XCTAssertTrue(portrait.waitForExistence(timeout: 10), "筛选菜单应提供竖图")
        portrait.tap()

        XCTAssertEqual(filterItem.value as? String, "竖图", "选择后筛选状态应更新")

        // 图库来自真实接口，可能筛出图片也可能没有，两种结果都要有明确呈现。
        let emptyTitle = app.staticTexts["没有符合条件的图片"]
        let hasPhotos = app.collectionViews.cells.element(boundBy: 0).waitForExistence(timeout: 20)
        XCTAssertTrue(hasPhotos || emptyTitle.exists, "筛选后应展示图片或空态提示")

        guard emptyTitle.exists else { return }

        let clear = app.buttons["清除筛选"]
        XCTAssertTrue(clear.waitForExistence(timeout: 10), "空态应提供清除筛选")
        clear.tap()
        XCTAssertEqual(filterItem.value as? String, "全部比例", "清除筛选后回到全部")
        XCTAssertTrue(firstCell.waitForExistence(timeout: 20), "清除筛选后应重新展示图片")
    }
}
