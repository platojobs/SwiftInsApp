import XCTest

/// 浏览历史批量管理：全选后批量保存到相册，随后批量删除回到空状态。
final class HistoryBatchUITests: XCTestCase {

    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    func testSelectAllBatchSaveAndDeleteHistory() throws {
        let app = XCUIApplication()
        app.launchArguments = ["-uitest-clean-data"]
        app.launch()

        let historyTab = app.tabBars.buttons["历史"]
        XCTAssertTrue(historyTab.waitForExistence(timeout: 15), "应存在历史标签页")
        historyTab.tap()
        clearHistoryIfNeeded(in: app)

        // 打开一张图片并在查看器中翻页，产生浏览记录。
        app.tabBars.buttons["图库"].tap()
        let firstPhoto = app.collectionViews.cells.element(boundBy: 0)
        XCTAssertTrue(firstPhoto.waitForExistence(timeout: 60), "图库应加载出图片")
        firstPhoto.tap()

        let fullScreenButton = app.buttons["全屏查看"]
        XCTAssertTrue(fullScreenButton.waitForExistence(timeout: 15), "详情页应可进入全屏查看")
        fullScreenButton.tap()

        let pageLabel = app.staticTexts["viewer.page"]
        XCTAssertTrue(pageLabel.waitForExistence(timeout: 15), "查看器应展示页码")
        app.swipeLeft()

        let closeButton = app.buttons["关闭"]
        XCTAssertTrue(closeButton.waitForExistence(timeout: 10), "查看器应提供关闭按钮")
        closeButton.tap()

        let backButton = app.navigationBars.buttons.element(boundBy: 0)
        XCTAssertTrue(backButton.waitForExistence(timeout: 10), "详情页应有返回按钮")
        backButton.tap()

        historyTab.tap()
        XCTAssertTrue(
            app.collectionViews.cells.element(boundBy: 0).waitForExistence(timeout: 10),
            "历史应至少有一条记录"
        )

        let selectButton = app.buttons["selectHistory"]
        XCTAssertTrue(selectButton.waitForExistence(timeout: 10), "历史页应提供批量选择入口")
        selectButton.tap()

        let selectAllButton = app.buttons["selectAllHistory"]
        XCTAssertTrue(selectAllButton.waitForExistence(timeout: 10), "选择模式应提供全选")
        selectAllButton.tap()

        let saveButton = app.buttons["saveSelectedHistory"]
        XCTAssertTrue(saveButton.waitForExistence(timeout: 10), "选择模式应提供保存按钮")
        XCTAssertTrue(saveButton.isEnabled, "全选后保存按钮应可用")
        saveButton.tap()

        XCTAssertTrue(
            waitForSavedFeedback(in: app, timeout: 180),
            "批量保存完成后应展示保存结果"
        )

        // 保存成功后勾选会被清空，重新全选后批量删除。
        XCTAssertTrue(
            app.buttons["selectAllHistory"].waitForExistence(timeout: 10),
            "保存完成后仍应停留在选择模式"
        )
        app.buttons["selectAllHistory"].tap()

        let deleteButton = app.buttons["deleteSelectedHistory"]
        XCTAssertTrue(deleteButton.waitForExistence(timeout: 10), "选择模式应提供删除按钮")
        XCTAssertTrue(deleteButton.isEnabled, "全选后删除按钮应可用")
        deleteButton.tap()

        XCTAssertTrue(
            app.staticTexts["还没有浏览记录"].waitForExistence(timeout: 10),
            "批量删除后历史页应回到空状态"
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

    /// 批量保存需要下载原图，期间同时处理首次保存可能出现的系统「仅添加照片」授权弹窗。
    /// 保存结果展示在批量保存条上（成功提示 3 秒后自动收起），因此轮询条上的文案而不是列表反馈。
    private func waitForSavedFeedback(in app: XCUIApplication, timeout: TimeInterval) -> Bool {
        let bannerText = app.staticTexts["batchSave.text"]
        let springboard = XCUIApplication(bundleIdentifier: "com.apple.springboard")
        let deadline = Date().addingTimeInterval(timeout)
        var lastText = ""

        while Date() < deadline {
            if bannerText.exists {
                lastText = bannerText.label
                if lastText.hasPrefix("已保存") {
                    return true
                }
            } else if lastText.hasPrefix("已保存") {
                // 成功结果已展示过又自动收起，用上一次捕获到的文案兜底。
                return true
            }

            handlePermissionAlert(in: springboard)
            Thread.sleep(forTimeInterval: 0.2)
        }

        return lastText.hasPrefix("已保存")
    }

    /// 首次保存到相册时系统会弹出权限面板，点按允许后保存流程才能继续。
    private func handlePermissionAlert(in springboard: XCUIApplication) {
        guard springboard.alerts.firstMatch.exists else { return }
        for label in ["允许", "Allow", "好"] {
            let button = springboard.alerts.buttons[label].firstMatch
            guard button.exists else { continue }
            button.tap()
            return
        }
    }
}
