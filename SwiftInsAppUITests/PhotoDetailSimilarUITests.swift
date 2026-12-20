import XCTest

/// 详情页相似图片：按目录挑出相近作品，点按即可在当前详情页切换。
final class PhotoDetailSimilarUITests: XCTestCase {

    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    func testSimilarPhotosSwitchDetailInPlace() {
        let app = XCUIApplication()
        // 使用本地固定目录，相似推荐结果不依赖真实网络。
        app.launchArguments = ["-uitest-stub-service"]
        app.launch()

        let firstPhoto = app.collectionViews.cells.element(boundBy: 0)
        XCTAssertTrue(firstPhoto.waitForExistence(timeout: 60), "图库应加载出图片")
        firstPhoto.tap()

        let meta = app.staticTexts["detail.meta"]
        XCTAssertTrue(meta.waitForExistence(timeout: 15), "详情页应展示图片元信息")
        let original = meta.label

        let similar = app.collectionViews["detail.similarPhotos"]
        let firstSimilar = similar.cells.element(boundBy: 0)
        scrollToElement(firstSimilar, in: app)
        XCTAssertTrue(firstSimilar.exists, "详情页应展示相似图片")

        firstSimilar.tap()

        XCTAssertTrue(meta.waitForExistence(timeout: 10), "切换后详情页应继续展示图片信息")
        let predicate = NSPredicate(format: "label != %@", original)
        let expectation = XCTNSPredicateExpectation(predicate: predicate, object: meta)
        XCTAssertEqual(
            XCTWaiter.wait(for: [expectation], timeout: 15),
            .completed,
            "点按相似图片后应切换到那张图片，当前为「\(meta.label)」"
        )
    }

    /// 详情页较长，向上滑动直到相似图片区的第一张可点按。
    private func scrollToElement(_ element: XCUIElement, in app: XCUIApplication) {
        for _ in 0..<8 where !element.isHittable {
            app.swipeUp()
        }
    }
}
