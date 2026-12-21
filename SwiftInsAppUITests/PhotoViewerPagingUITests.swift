import XCTest

/// 全屏查看器翻页：从图库进入详情并打开全屏后，左右滑动应切换图片并更新页码。
final class PhotoViewerPagingUITests: XCTestCase {

    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    func testSwipeBetweenPhotosUpdatesPageIndicator() {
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
        XCTAssertTrue(pageLabel.label.hasPrefix("1 / "), "应从第一张开始，当前为 \(pageLabel.label)")

        app.swipeLeft()
        waitForLabel(pageLabel, prefix: "2 /", message: "左滑后应展示第二张图片")

        app.swipeRight()
        waitForLabel(pageLabel, prefix: "1 /", message: "右滑后应回到第一张图片")
    }

    func testPagingRecordsBrowsingHistory() {
        let app = XCUIApplication()
        app.launchArguments = ["-uitest-clean-data"]
        app.launch()

        let historyTab = app.tabBars.buttons["历史"]
        XCTAssertTrue(historyTab.waitForExistence(timeout: 15), "应存在历史标签页")
        historyTab.tap()
        clearHistoryIfNeeded(in: app)

        app.tabBars.buttons["图库"].tap()
        let firstPhoto = app.collectionViews.cells.element(boundBy: 0)
        XCTAssertTrue(firstPhoto.waitForExistence(timeout: 60), "图库应加载出图片")
        firstPhoto.tap()

        let fullScreenButton = app.buttons["全屏查看"]
        XCTAssertTrue(fullScreenButton.waitForExistence(timeout: 15), "详情页应可进入全屏查看")
        fullScreenButton.tap()

        let pageLabel = app.staticTexts["viewer.page"]
        XCTAssertTrue(pageLabel.waitForExistence(timeout: 15), "全屏查看器应展示页码")

        app.swipeLeft()
        waitForLabel(pageLabel, prefix: "2 /", message: "左滑后应展示第二张图片")

        let closeButton = app.buttons["关闭"]
        XCTAssertTrue(closeButton.waitForExistence(timeout: 10), "查看器应提供关闭按钮")
        closeButton.tap()

        let backButton = app.navigationBars.buttons.element(boundBy: 0)
        XCTAssertTrue(backButton.waitForExistence(timeout: 10), "详情页应有返回按钮")
        backButton.tap()

        historyTab.tap()
        XCTAssertTrue(
            app.collectionViews.cells.element(boundBy: 1).waitForExistence(timeout: 10),
            "查看器翻页后历史应至少记录两张图片"
        )
    }

    func testClosingViewerSyncsLastPagedPhotoToDetail() {
        let app = XCUIApplication()
        app.launchArguments = ["-uitest-clean-data"]
        app.launch()

        let firstPhoto = app.collectionViews.cells.element(boundBy: 0)
        XCTAssertTrue(firstPhoto.waitForExistence(timeout: 60), "图库应加载出图片")
        firstPhoto.tap()

        let metaLabel = app.staticTexts["detail.meta"]
        XCTAssertTrue(metaLabel.waitForExistence(timeout: 15), "详情页应展示图片信息")
        let originalMeta = metaLabel.label

        let fullScreenButton = app.buttons["全屏查看"]
        XCTAssertTrue(fullScreenButton.waitForExistence(timeout: 15), "详情页应可进入全屏查看")
        fullScreenButton.tap()

        let pageLabel = app.staticTexts["viewer.page"]
        XCTAssertTrue(pageLabel.waitForExistence(timeout: 15), "全屏查看器应展示页码")
        app.swipeLeft()
        waitForLabel(pageLabel, prefix: "2 /", message: "左滑后应展示第二张图片")

        let closeButton = app.buttons["关闭"]
        XCTAssertTrue(closeButton.waitForExistence(timeout: 10), "查看器应提供关闭按钮")
        closeButton.tap()

        let expectation = XCTNSPredicateExpectation(
            predicate: NSPredicate(format: "label != %@", originalMeta),
            object: metaLabel
        )
        XCTAssertEqual(
            XCTWaiter.wait(for: [expectation], timeout: 15),
            .completed,
            "关闭查看器后详情页应同步展示最后浏览的图片"
        )
    }

    private func clearHistoryIfNeeded(in app: XCUIApplication) {
        let clearButton = app.buttons["clearHistory"]
        guard clearButton.waitForExistence(timeout: 5) else { return }
        clearButton.tap()

        let confirmButton = app.alerts.buttons["清空"]
        guard confirmButton.waitForExistence(timeout: 5) else { return }
        confirmButton.tap()

        _ = app.staticTexts["还没有浏览记录"].waitForExistence(timeout: 10)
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
