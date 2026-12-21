import XCTest

/// 收藏批量保存：进入选择模式全选后保存到相册，完成后展示保存结果。
final class FavoritesBatchSaveUITests: XCTestCase {

    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    func testSavingSelectedFavoritesShowsResult() throws {
        let app = XCUIApplication()
        app.launchArguments = ["-uitest-clean-data"]
        app.launch()

        let favoritesTab = app.tabBars.buttons.element(boundBy: 2)
        XCTAssertTrue(favoritesTab.waitForExistence(timeout: 15), "应存在收藏标签页")
        favoritesTab.tap()

        ensureFavoriteExists(in: app, favoritesTab: favoritesTab)

        let selectButton = app.buttons["selectFavorites"]
        XCTAssertTrue(selectButton.waitForExistence(timeout: 10), "收藏页应提供批量选择入口")
        selectButton.tap()

        let selectAllButton = app.buttons["selectAllFavorites"]
        XCTAssertTrue(selectAllButton.waitForExistence(timeout: 10), "选择模式应提供全选")
        selectAllButton.tap()

        let saveButton = app.buttons["saveSelected"]
        XCTAssertTrue(saveButton.waitForExistence(timeout: 10), "选择模式应提供保存按钮")
        XCTAssertTrue(saveButton.isEnabled, "全选后保存按钮应可用")
        saveButton.tap()

        XCTAssertTrue(
            waitForSavedFeedback(in: app, timeout: 180),
            "批量保存完成后应展示保存结果"
        )
    }

    private func ensureFavoriteExists(in app: XCUIApplication, favoritesTab: XCUIElement) {
        if app.collectionViews.cells.element(boundBy: 0).waitForExistence(timeout: 5) {
            return
        }

        let galleryTab = app.tabBars.buttons.element(boundBy: 0)
        galleryTab.tap()

        let firstPhoto = app.collectionViews.cells.element(boundBy: 0)
        XCTAssertTrue(firstPhoto.waitForExistence(timeout: 60), "图库应加载出图片")

        let heart = app.collectionViews.buttons["收藏"].firstMatch
        XCTAssertTrue(heart.waitForExistence(timeout: 10), "图片应有收藏按钮")
        heart.tap()

        favoritesTab.tap()
        XCTAssertTrue(
            app.collectionViews.cells.element(boundBy: 0).waitForExistence(timeout: 10),
            "收藏页应展示已收藏的图片"
        )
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
