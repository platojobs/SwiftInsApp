import XCTest

/// 导出功能的真实链路验证：打开详情页，下载原图并写入系统相册。
final class PhotoExportUITests: XCTestCase {

    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    func testSavingPhotoToLibraryShowsConfirmation() throws {
        let app = XCUIApplication()
        app.launchArguments = ["-uitest-clean-data"]
        app.launch()

        let firstPhoto = app.collectionViews.cells.element(boundBy: 0)
        XCTAssertTrue(firstPhoto.waitForExistence(timeout: 60), "图库应加载出图片")
        firstPhoto.tap()

        let saveButton = app.buttons["保存到相册"]
        XCTAssertTrue(saveButton.waitForExistence(timeout: 10), "详情页应展示保存按钮")
        saveButton.tap()

        let confirmation = app.staticTexts["已保存到相册"]
        XCTAssertTrue(
            waitForConfirmation(confirmation, app: app, timeout: 120),
            "保存成功后应出现确认提示"
        )
    }

    /// 保存过程需要下载原图，期间同时处理首次保存可能出现的系统「仅添加照片」授权弹窗。
    private func waitForConfirmation(
        _ element: XCUIElement,
        app: XCUIApplication,
        timeout: TimeInterval
    ) -> Bool {
        let springboard = XCUIApplication(bundleIdentifier: "com.apple.springboard")
        let deadline = Date().addingTimeInterval(timeout)
        var handledPermissionAlert = false

        while Date() < deadline {
            if element.exists { return true }

            if !handledPermissionAlert {
                for label in ["允许", "Allow", "好"] {
                    // 系统弹窗可能同时存在多个同名按钮，取第一个避免匹配歧义。
                    let button = springboard.buttons[label].firstMatch
                    if button.exists {
                        button.tap()
                        handledPermissionAlert = true
                        break
                    }
                }
            }

            Thread.sleep(forTimeInterval: 0.5)
        }

        return element.exists
    }
}
