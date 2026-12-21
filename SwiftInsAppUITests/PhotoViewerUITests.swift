import XCTest

/// 全屏查看器的真实链路验证：从图库进入详情，打开全屏大图，再通过关闭按钮 / 下滑返回。
final class PhotoViewerUITests: XCTestCase {

    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    func testOpenAndCloseFullScreenViewer() {
        let app = launchToDetail()

        app.buttons["全屏查看"].tap()
        let closeButton = app.buttons["关闭"]
        XCTAssertTrue(closeButton.waitForExistence(timeout: 15), "应打开全屏查看页")

        closeButton.tap()
        XCTAssertTrue(app.buttons["保存到相册"].waitForExistence(timeout: 10), "关闭后应回到详情页")
    }

    func testTapTogglesViewerChrome() {
        let app = launchToDetail()

        app.buttons["全屏查看"].tap()
        let closeButton = app.buttons["关闭"]
        XCTAssertTrue(closeButton.waitForExistence(timeout: 15), "应打开全屏查看页")

        app.tap()
        waitForDisappearance(of: closeButton, message: "单击后应隐藏控件")

        app.tap()
        XCTAssertTrue(closeButton.waitForExistence(timeout: 10), "再次单击应重新显示控件")
    }

    func testSwipeDownDismissesViewer() {
        let app = launchToDetail()

        app.buttons["全屏查看"].tap()
        XCTAssertTrue(app.buttons["关闭"].waitForExistence(timeout: 15), "应打开全屏查看页")

        app.swipeDown()
        XCTAssertTrue(app.buttons["保存到相册"].waitForExistence(timeout: 10), "下滑后应回到详情页")
    }

    /// 系统辅助功能大字号下，图库、详情与查看器的关键控件仍应可见可点。
    func testCoreFlowAtAccessibilityTextSize() {
        let app = XCUIApplication()
        app.launchArguments = ["-uitest-clean-data"]
        app.launchArguments += [
            "-UIPreferredContentSizeCategoryName",
            "UICTContentSizeCategoryAccessibilityXL"
        ]
        app.launch()

        let firstPhoto = app.collectionViews.cells.element(boundBy: 0)
        XCTAssertTrue(firstPhoto.waitForExistence(timeout: 60), "大字号下图库应正常加载")
        firstPhoto.tap()

        let fullScreenButton = app.buttons["全屏查看"]
        XCTAssertTrue(fullScreenButton.waitForExistence(timeout: 15), "大字号下详情页应可进入全屏查看")
        XCTAssertTrue(fullScreenButton.isHittable, "大字号下全屏按钮应可点击")

        fullScreenButton.tap()
        let closeButton = app.buttons["关闭"]
        XCTAssertTrue(closeButton.waitForExistence(timeout: 15), "大字号下查看器应正常打开")
        closeButton.tap()

        XCTAssertTrue(app.buttons["保存到相册"].waitForExistence(timeout: 10), "大字号下应能返回详情页")
    }

    private func waitForDisappearance(of element: XCUIElement, message: String) {
        let predicate = NSPredicate(format: "exists == false")
        let expectation = XCTNSPredicateExpectation(predicate: predicate, object: element)
        XCTAssertEqual(XCTWaiter.wait(for: [expectation], timeout: 10), .completed, message)
    }

    private func launchToDetail() -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = ["-uitest-clean-data"]
        app.launch()

        let firstPhoto = app.collectionViews.cells.element(boundBy: 0)
        XCTAssertTrue(firstPhoto.waitForExistence(timeout: 60), "图库应加载出图片")
        firstPhoto.tap()

        XCTAssertTrue(app.buttons["全屏查看"].waitForExistence(timeout: 15), "详情页应可进入全屏查看")
        return app
    }
}
