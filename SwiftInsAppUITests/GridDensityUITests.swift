import XCTest

/// 网格密度：图库可切换两列 / 三列，选择在重启后保持。
final class GridDensityUITests: XCTestCase {

    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    func testSwitchingGridDensityChangesCellWidthAndPersists() throws {
        let app = XCUIApplication()
        app.launchArguments = ["-uitest-clean-data"]
        app.launch()

        let firstPhoto = app.collectionViews.cells.element(boundBy: 0)
        XCTAssertTrue(firstPhoto.waitForExistence(timeout: 60), "图库应加载出图片")

        setDensity("两列", in: app)
        XCTAssertTrue(waitForCellWidth(in: app, above: 0, timeout: 15), "应能读取两列布局的卡片宽度")
        let twoColumnWidth = firstPhoto.frame.width

        setDensity("三列", in: app)
        XCTAssertTrue(
            waitForCellWidth(in: app, below: twoColumnWidth - 20, timeout: 15),
            "切换为三列后卡片应变窄，当前宽度 \(firstPhoto.frame.width)"
        )

        // 重启 App 后应保持三列，验证偏好已持久化。
        app.terminate()
        app.launchArguments.append("-uitest-keep-data")
        app.launch()

        let relaunchedPhoto = app.collectionViews.cells.element(boundBy: 0)
        XCTAssertTrue(relaunchedPhoto.waitForExistence(timeout: 60), "重启后图库应加载出图片")
        XCTAssertTrue(
            waitForCellWidth(in: app, below: twoColumnWidth - 20, timeout: 20),
            "重启后应保持三列，当前宽度 \(relaunchedPhoto.frame.width)"
        )

        // 复原为两列，避免影响其他用例。
        setDensity("两列", in: app)
        XCTAssertTrue(
            waitForCellWidth(in: app, above: twoColumnWidth - 20, timeout: 15),
            "切回两列后卡片应恢复宽度"
        )
    }

    private func setDensity(_ title: String, in app: XCUIApplication) {
        let densityButton = app.buttons["gridDensity"]
        XCTAssertTrue(densityButton.waitForExistence(timeout: 15), "图库应提供网格显示入口")
        densityButton.tap()

        let option = app.buttons[title]
        XCTAssertTrue(option.waitForExistence(timeout: 10), "菜单应包含「\(title)」")
        option.tap()
    }

    private func waitForCellWidth(
        in app: XCUIApplication,
        below maximum: CGFloat = .greatestFiniteMagnitude,
        above minimum: CGFloat = 0,
        timeout: TimeInterval
    ) -> Bool {
        let cell = app.collectionViews.cells.element(boundBy: 0)
        let deadline = Date().addingTimeInterval(timeout)

        while Date() < deadline {
            let width = cell.frame.width
            if width > minimum && width < maximum {
                return true
            }
            Thread.sleep(forTimeInterval: 0.2)
        }

        let width = cell.frame.width
        return width > minimum && width < maximum
    }
}
