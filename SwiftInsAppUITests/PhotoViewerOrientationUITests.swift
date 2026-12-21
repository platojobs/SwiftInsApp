import XCTest

/// 全屏查看器横屏：查看器中可旋转到横屏浏览，转回竖屏后布局与操作仍正常。
final class PhotoViewerOrientationUITests: XCTestCase {

    override func setUpWithError() throws {
        continueAfterFailure = false
        XCUIDevice.shared.orientation = .portrait
    }

    override func tearDownWithError() throws {
        XCUIDevice.shared.orientation = .portrait
    }

    func testViewerRotatesBetweenLandscapeAndPortrait() throws {
        let app = XCUIApplication()
        app.launchArguments = ["-uitest-clean-data"]
        app.launch()

        let firstPhoto = app.collectionViews.cells.element(boundBy: 0)
        XCTAssertTrue(firstPhoto.waitForExistence(timeout: 60), "图库应加载出图片")
        firstPhoto.tap()

        let fullScreenButton = app.buttons["全屏查看"]
        XCTAssertTrue(fullScreenButton.waitForExistence(timeout: 15), "详情页应可进入全屏查看")
        fullScreenButton.tap()

        let pageLabel = app.staticTexts["viewer.page"]
        XCTAssertTrue(pageLabel.waitForExistence(timeout: 15), "全屏查看器应展示页码")

        XCUIDevice.shared.orientation = .landscapeLeft
        XCTAssertTrue(
            waitForWindow(app, isLandscape: true, timeout: 15),
            "查看器内应能旋转到横屏"
        )
        XCTAssertTrue(pageLabel.exists, "横屏后页码应仍然可见")

        XCUIDevice.shared.orientation = .portrait
        XCTAssertTrue(
            waitForWindow(app, isLandscape: false, timeout: 15),
            "转回竖屏后应恢复竖屏布局"
        )

        let closeButton = app.buttons["关闭"].firstMatch
        XCTAssertTrue(closeButton.waitForExistence(timeout: 10), "查看器应提供关闭按钮")
        closeButton.tap()
        XCTAssertTrue(
            fullScreenButton.waitForExistence(timeout: 10),
            "关闭查看器后应回到竖屏的详情页"
        )
    }

    /// 轮询窗口尺寸判断界面是否已经完成旋转。
    private func waitForWindow(
        _ app: XCUIApplication,
        isLandscape: Bool,
        timeout: TimeInterval
    ) -> Bool {
        let deadline = Date().addingTimeInterval(timeout)
        while Date() < deadline {
            let frame = app.windows.firstMatch.frame
            if isLandscape ? frame.width > frame.height : frame.width < frame.height {
                return true
            }
            Thread.sleep(forTimeInterval: 0.3)
        }
        return false
    }
}
