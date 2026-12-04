import XCTest

/// 全屏查看器翻页：从图库进入详情并打开全屏后，左右滑动应切换图片并更新页码。
final class PhotoViewerPagingUITests: XCTestCase {

    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    func testSwipeBetweenPhotosUpdatesPageIndicator() {
        let app = XCUIApplication()
        app.launch()

        let firstPhoto = app.collectionViews.cells.element(boundBy: 0)
        XCTAssertTrue(firstPhoto.waitForExistence(timeout: 60), "图库应加载出图片")
        firstPhoto.tap()

        let fullScreenButton = app.buttons["全屏查看"]
        XCTAssertTrue(fullScreenButton.waitForExistence(timeout: 15), "详情页应可进入全屏查看")
        fullScreenButton.tap()

        let pageLabel = app.staticTexts["viewer.page"]
        XCTAssertTrue(pageLabel.waitForExistence(timeout: 15), "全屏查看器应展示页码")
        XCTAssertTrue(pageLabel.label.hasPrefix("1 / "), "应从第一张开始，当前为 \(pageLabel.label)")

        app.swipeLeft()
        waitForLabel(pageLabel, prefix: "2 /", message: "左滑后应展示第二张图片")

        app.swipeRight()
        waitForLabel(pageLabel, prefix: "1 /", message: "右滑后应回到第一张图片")
    }

    private func waitForLabel(_ element: XCUIElement, prefix: String, message: String) {
        let predicate = NSPredicate(format: "label BEGINSWITH %@", prefix)
        let expectation = XCTNSPredicateExpectation(predicate: predicate, object: element)
        XCTAssertEqual(
            XCTWaiter.wait(for: [expectation], timeout: 15),
            .completed,
            "\(message)，当前为 \(element.label)"
        )
    }
}
