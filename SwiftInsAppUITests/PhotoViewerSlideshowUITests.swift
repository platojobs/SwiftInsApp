import XCTest

/// 全屏查看器幻灯片：播放后自动翻页，暂停后页码不再前进。
final class PhotoViewerSlideshowUITests: XCTestCase {

    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    func testSlideshowAdvancesAndStopsWhenPaused() throws {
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

        let playbackButton = app.buttons["viewer.playback"]
        XCTAssertTrue(playbackButton.waitForExistence(timeout: 10), "查看器应提供幻灯片播放入口")
        XCTAssertEqual(playbackButton.label, "播放幻灯片", "初始应为播放状态")

        let firstPage = pageLabel.label
        playbackButton.tap()
        waitForLabel(playbackButton, equals: "暂停幻灯片", message: "点按后应进入播放状态")

        waitForLabelChange(pageLabel, from: firstPage, message: "播放后应自动翻到下一张")

        playbackButton.tap()
        waitForLabel(playbackButton, equals: "播放幻灯片", message: "再次点按应暂停播放")

        let pausedPage = pageLabel.label
        Thread.sleep(forTimeInterval: 5)
        XCTAssertEqual(pageLabel.label, pausedPage, "暂停后页码不应继续前进")
    }

    func testSlideshowIntervalCanBeChangedAndPersists() throws {
        let app = XCUIApplication()
        app.launchArguments = ["-uitest-stub-service"]
        app.launch()

        let firstPhoto = app.collectionViews.cells.element(boundBy: 0)
        XCTAssertTrue(firstPhoto.waitForExistence(timeout: 30), "图库应加载出图片")
        firstPhoto.tap()

        let fullScreenButton = app.buttons["全屏查看"]
        XCTAssertTrue(fullScreenButton.waitForExistence(timeout: 15), "详情页应可进入全屏查看")
        fullScreenButton.tap()

        let intervalButton = app.buttons["viewer.interval"]
        XCTAssertTrue(intervalButton.waitForExistence(timeout: 15), "查看器应提供幻灯片间隔入口")

        intervalButton.tap()
        let fiveSeconds = app.buttons["5 秒"].firstMatch
        XCTAssertTrue(fiveSeconds.waitForExistence(timeout: 10), "间隔菜单应提供 5 秒")
        fiveSeconds.tap()
        waitForValue(intervalButton, equals: "5 秒")

        // 关闭后重新打开，间隔选择应被记住。
        app.buttons["关闭"].firstMatch.tap()
        XCTAssertTrue(fullScreenButton.waitForExistence(timeout: 10), "关闭查看器应回到详情页")
        fullScreenButton.tap()
        XCTAssertTrue(intervalButton.waitForExistence(timeout: 15), "查看器应提供幻灯片间隔入口")
        waitForValue(intervalButton, equals: "5 秒")

        // 还原为 3 秒，避免影响其他用例。
        intervalButton.tap()
        let threeSeconds = app.buttons["3 秒"].firstMatch
        XCTAssertTrue(threeSeconds.waitForExistence(timeout: 10), "间隔菜单应提供 3 秒")
        threeSeconds.tap()
        waitForValue(intervalButton, equals: "3 秒")
    }

    private func waitForValue(_ element: XCUIElement, equals value: String) {
        let predicate = NSPredicate(format: "value == %@", value)
        let expectation = XCTNSPredicateExpectation(predicate: predicate, object: element)
        XCTAssertEqual(
            XCTWaiter.wait(for: [expectation], timeout: 10),
            .completed,
            "间隔应为「\(value)」，当前为「\(element.value as? String ?? "")」"
        )
    }

    private func waitForLabel(_ element: XCUIElement, equals label: String, message: String) {
        let predicate = NSPredicate(format: "label == %@", label)
        let expectation = XCTNSPredicateExpectation(predicate: predicate, object: element)
        XCTAssertEqual(
            XCTWaiter.wait(for: [expectation], timeout: 10),
            .completed,
            "\(message)，当前为「\(element.label)」"
        )
    }

    private func waitForLabelChange(_ element: XCUIElement, from label: String, message: String) {
        let predicate = NSPredicate(format: "label != %@", label)
        let expectation = XCTNSPredicateExpectation(predicate: predicate, object: element)
        XCTAssertEqual(
            XCTWaiter.wait(for: [expectation], timeout: 15),
            .completed,
            "\(message)，当前为「\(element.label)」"
        )
    }
}
