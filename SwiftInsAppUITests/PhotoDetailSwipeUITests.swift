import XCTest

/// 详情页左右滑动：在同一来源列表中切换到下一张 / 上一张图片。
final class PhotoDetailSwipeUITests: XCTestCase {

    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    func testSwipeBetweenPhotosInDetail() {
        let app = XCUIApplication()
        app.launchArguments = ["-uitest-clean-data"]
        app.launch()

        let firstPhoto = app.collectionViews.cells.element(boundBy: 0)
        XCTAssertTrue(firstPhoto.waitForExistence(timeout: 60), "图库应加载出图片")
        firstPhoto.tap()

        let meta = app.staticTexts["detail.meta"]
        XCTAssertTrue(meta.waitForExistence(timeout: 15), "详情页应展示图片元信息")
        let original = meta.label

        swipe(in: app, fromX: 0.75, toX: 0.25)
        waitForMeta(meta, notEqualTo: original, message: "左滑后应切换到下一张图片")

        swipe(in: app, fromX: 0.25, toX: 0.75)
        waitForMeta(meta, equalTo: original, message: "右滑后应回到上一张图片")
    }

    /// 使用屏幕中部的手势，避免右滑从屏幕左缘触发系统返回。
    private func swipe(in app: XCUIApplication, fromX: CGFloat, toX: CGFloat) {
        let start = app.coordinate(withNormalizedOffset: CGVector(dx: fromX, dy: 0.55))
        let end = app.coordinate(withNormalizedOffset: CGVector(dx: toX, dy: 0.55))
        start.press(forDuration: 0.05, thenDragTo: end)
    }

    private func waitForMeta(_ element: XCUIElement, equalTo label: String, message: String) {
        let predicate = NSPredicate(format: "label == %@", label)
        assertMeta(element, predicate: predicate, message: message)
    }

    private func waitForMeta(_ element: XCUIElement, notEqualTo label: String, message: String) {
        let predicate = NSPredicate(format: "label != %@", label)
        assertMeta(element, predicate: predicate, message: message)
    }

    private func assertMeta(_ element: XCUIElement, predicate: NSPredicate, message: String) {
        let expectation = XCTNSPredicateExpectation(predicate: predicate, object: element)
        XCTAssertEqual(
            XCTWaiter.wait(for: [expectation], timeout: 15),
            .completed,
            "\(message)，当前为「\(element.label)」"
        )
    }
}
