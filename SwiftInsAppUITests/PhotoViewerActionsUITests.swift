import XCTest

/// 全屏查看器操作：收藏状态可在查看器内切换，保存与分享入口可达。
final class PhotoViewerActionsUITests: XCTestCase {

    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    func testFavoriteAndExportActionsInViewer() {
        let app = XCUIApplication()
        app.launch()

        let firstPhoto = app.collectionViews.cells.element(boundBy: 0)
        XCTAssertTrue(firstPhoto.waitForExistence(timeout: 60), "图库应加载出图片")
        firstPhoto.tap()

        let fullScreenButton = app.buttons["全屏查看"]
        XCTAssertTrue(fullScreenButton.waitForExistence(timeout: 15), "详情页应可进入全屏查看")
        fullScreenButton.tap()

        let favoriteButton = app.buttons["viewer.favorite"]
        XCTAssertTrue(favoriteButton.waitForExistence(timeout: 15), "查看器应提供收藏按钮")
        XCTAssertTrue(app.buttons["viewer.save"].exists, "查看器应提供保存按钮")
        XCTAssertTrue(app.buttons["viewer.share"].exists, "查看器应提供分享按钮")

        // 上一次运行可能留下收藏状态，先恢复为未收藏，保证断言确定。
        if favoriteButton.label == "取消收藏" {
            favoriteButton.tap()
            waitForLabel(favoriteButton, equals: "收藏")
        }

        favoriteButton.tap()
        waitForLabel(favoriteButton, equals: "取消收藏")

        favoriteButton.tap()
        waitForLabel(favoriteButton, equals: "收藏")
    }

    private func waitForLabel(_ element: XCUIElement, equals label: String) {
        let predicate = NSPredicate(format: "label == %@", label)
        let expectation = XCTNSPredicateExpectation(predicate: predicate, object: element)
        XCTAssertEqual(
            XCTWaiter.wait(for: [expectation], timeout: 10),
            .completed,
            "按钮状态应为「\(label)」，当前为「\(element.label)」"
        )
    }
}
