import XCTest

/// 详情页「复制图片信息」：点按后给出复制成功的提示。
final class PhotoInfoCopyUITests: XCTestCase {

    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    func testCopyPhotoInfoShowsFeedback() {
        let app = XCUIApplication()
        app.launchArguments = ["-uitest-stub-service"]
        app.launch()

        let firstPhoto = app.collectionViews.cells.element(boundBy: 0)
        XCTAssertTrue(firstPhoto.waitForExistence(timeout: 60), "图库应加载出图片")
        firstPhoto.tap()

        let copyInfoButton = app.buttons["detail.copyInfo"]
        XCTAssertTrue(copyInfoButton.waitForExistence(timeout: 15), "详情页应提供复制图片信息")
        copyInfoButton.tap()

        let feedback = app.staticTexts["detail.feedback"]
        let predicate = NSPredicate(format: "label == %@", "图片信息已复制")
        let expectation = XCTNSPredicateExpectation(predicate: predicate, object: feedback)
        XCTAssertEqual(
            XCTWaiter.wait(for: [expectation], timeout: 10),
            .completed,
            "复制图片信息后应给出提示"
        )

        // 复制链接仍然可用，两个入口互不影响。
        let copyLinkButton = app.buttons["detail.copyLink"]
        XCTAssertTrue(copyLinkButton.waitForExistence(timeout: 10), "详情页应保留复制链接入口")
        copyLinkButton.tap()

        let linkExpectation = XCTNSPredicateExpectation(
            predicate: NSPredicate(format: "label == %@", "链接已复制"),
            object: feedback
        )
        XCTAssertEqual(
            XCTWaiter.wait(for: [linkExpectation], timeout: 10),
            .completed,
            "复制链接后应给出提示"
        )
    }
}
