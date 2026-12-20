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

    func testLongPressFavoritesFromViewer() {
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

        // 上一次运行可能留下收藏状态，先恢复为未收藏，保证断言确定。
        if favoriteButton.label == "取消收藏" {
            favoriteButton.tap()
            waitForLabel(favoriteButton, equals: "收藏")
        }

        let feedback = app.staticTexts["viewer.feedback"]
        let center = app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.45))

        // 长按画面即可收藏，不必移到底部按钮；反馈只停留 2.5 秒，先验反馈再看按钮状态。
        center.press(forDuration: 1.0)
        waitForFeedback("已收藏", in: feedback)
        waitForLabel(favoriteButton, equals: "取消收藏")

        // 再长按一次取消收藏。
        center.press(forDuration: 1.0)
        waitForFeedback("已取消收藏", in: feedback)
        waitForLabel(favoriteButton, equals: "收藏")
    }

    /// 长按反馈会自动消失，用带短超时的轮询断言，避免快照过期后取不到元素。
    private func waitForFeedback(_ text: String, in element: XCUIElement, timeout: TimeInterval = 4) {
        let deadline = Date().addingTimeInterval(timeout)
        while Date() < deadline {
            if element.exists, element.label == text { return }
            Thread.sleep(forTimeInterval: 0.2)
        }

        let current = element.exists ? element.label : "无"
        XCTFail("查看器应展示「\(text)」反馈，当前为「\(current)」")
    }

    func testAddToCollectionFromViewer() {
        let app = XCUIApplication()
        app.launchArguments = ["-uitest-stub-service"]
        app.launch()

        // 清空历史运行留下的收藏夹，保证从确定状态开始。
        app.tabBars.buttons.element(boundBy: 2).tap()
        clearCollectionsIfNeeded(in: app)

        app.tabBars.buttons.element(boundBy: 0).tap()
        let firstPhoto = app.collectionViews.cells.element(boundBy: 0)
        XCTAssertTrue(firstPhoto.waitForExistence(timeout: 30), "图库应加载出图片")
        firstPhoto.tap()

        let fullScreenButton = app.buttons["全屏查看"]
        XCTAssertTrue(fullScreenButton.waitForExistence(timeout: 15), "详情页应可进入全屏查看")
        fullScreenButton.tap()

        let collectionButton = app.buttons["viewer.collection"]
        XCTAssertTrue(collectionButton.waitForExistence(timeout: 15), "查看器应提供收藏夹入口")
        collectionButton.tap()

        let createAction = app.buttons["新建收藏夹"].firstMatch
        XCTAssertTrue(createAction.waitForExistence(timeout: 10), "应可就地新建收藏夹")
        createAction.tap()

        let nameField = app.alerts.textFields.firstMatch
        XCTAssertTrue(nameField.waitForExistence(timeout: 10), "新建收藏夹应可输入名称")
        nameField.typeText("Viewer")
        app.alerts.buttons["创建"].tap()

        let feedback = app.staticTexts["viewer.feedback"]
        XCTAssertTrue(feedback.waitForExistence(timeout: 10), "加入收藏夹后应在查看器内展示反馈")
        XCTAssertEqual(feedback.label, "已添加到「Viewer」")
    }

    /// 逐个左滑删除已有收藏夹，避免上一次测试的残留影响断言。
    private func clearCollectionsIfNeeded(in app: XCUIApplication) {
        let openCollections = app.buttons["openCollections"]
        guard openCollections.waitForExistence(timeout: 5) else { return }
        openCollections.tap()

        for _ in 0..<5 {
            let cell = app.tables.cells.element(boundBy: 0)
            guard cell.waitForExistence(timeout: 3) else { break }
            cell.swipeLeft()

            let delete = app.buttons["删除"].firstMatch
            guard delete.waitForExistence(timeout: 3) else { break }
            delete.tap()

            if app.staticTexts["还没有收藏夹"].waitForExistence(timeout: 3) { break }
        }

        app.navigationBars.buttons.element(boundBy: 0).tap()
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
