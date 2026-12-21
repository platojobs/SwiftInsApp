import XCTest

/// 壁纸生成：从详情页进入，预览按所选比例裁切后的图片并确认入口可用。
final class WallpaperUITests: XCTestCase {

    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    func testComposeWallpaperFromDetail() throws {
        let app = XCUIApplication()
        app.launchArguments = ["-uitest-clean-data"]
        app.launch()

        let firstPhoto = app.collectionViews.cells.element(boundBy: 0)
        XCTAssertTrue(firstPhoto.waitForExistence(timeout: 60), "图库应加载出图片")
        firstPhoto.tap()

        let entry = app.buttons["detail.wallpaper"]
        XCTAssertTrue(entry.waitForExistence(timeout: 15), "详情页应提供设为壁纸入口")
        entry.tap()

        let preview = app.images["wallpaper.preview"]
        XCTAssertTrue(preview.waitForExistence(timeout: 60), "壁纸页应展示裁切后的预览图")
        XCTAssertEqual(preview.value as? String, "屏幕", "默认按屏幕比例裁切")

        let aspectControl = app.segmentedControls["wallpaper.aspect"]
        XCTAssertTrue(aspectControl.waitForExistence(timeout: 10), "壁纸页应提供比例选择")
        aspectControl.buttons["方形"].tap()

        let squareValue = NSPredicate(format: "value == %@", "方形")
        let expectation = XCTNSPredicateExpectation(predicate: squareValue, object: preview)
        XCTAssertEqual(
            XCTWaiter.wait(for: [expectation], timeout: 10),
            .completed,
            "切换比例后预览应更新，当前为 \(preview.value ?? "无")"
        )

        XCTAssertTrue(app.buttons["wallpaper.save"].isEnabled, "预览就绪后应可保存")
        XCTAssertTrue(app.buttons["wallpaper.share"].isEnabled, "预览就绪后应可分享")
    }
}
