import XCTest

/// 数据概览：关于页入口、空收藏时的数字与提示，以及收藏一张后数字与作者数量同步更新。
final class LibraryStatsUITests: XCTestCase {

    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    func testStatsReflectFavorites() {
        let app = XCUIApplication()
        app.launchArguments = ["-uitest-stub-service"]
        app.launch()

        let favoritesTab = app.tabBars.buttons.element(boundBy: 2)
        XCTAssertTrue(favoritesTab.waitForExistence(timeout: 15), "应存在收藏标签页")

        // 先清空历史收藏，保证数字从 0 开始。
        favoritesTab.tap()
        clearFavoritesIfNeeded(in: app)

        app.tabBars.buttons.element(boundBy: 4).tap()
        openStats(in: app)

        XCTAssertEqual(app.staticTexts["statsFavoritesValue"].label, "0", "清空收藏后收藏数应为 0")
        XCTAssertTrue(
            app.staticTexts["statsAuthorsEmpty"].waitForExistence(timeout: 5),
            "没有收藏时应提示作者为空"
        )

        // 回到关于页再切到图库，收藏第一张图片。
        app.navigationBars.buttons.element(boundBy: 0).tap()
        app.tabBars.buttons.element(boundBy: 0).tap()

        let firstPhoto = app.collectionViews.cells.element(boundBy: 0)
        XCTAssertTrue(firstPhoto.waitForExistence(timeout: 30), "图库应加载出图片")

        let favoriteButton = app.collectionViews.buttons["收藏"].firstMatch
        XCTAssertTrue(favoriteButton.waitForExistence(timeout: 10), "图片应有收藏按钮")
        favoriteButton.tap()

        app.tabBars.buttons.element(boundBy: 4).tap()
        openStats(in: app)

        XCTAssertEqual(app.staticTexts["statsFavoritesValue"].label, "1", "收藏一张后收藏数应为 1")
        XCTAssertEqual(app.staticTexts["statsAuthorCount"].label, "共 1 位作者", "一位作者只应计入一次")

        let ratioTotal = ratioIdentifiers
            .compactMap { identifier in
                guard let text = app.staticTexts[identifier].label.split(separator: " ").first else {
                    return nil
                }
                return Int(text)
            }
            .reduce(0, +)
        XCTAssertEqual(ratioTotal, 1, "三类比例相加应等于收藏数")
    }

    private var ratioIdentifiers: [String] {
        ["statsRatioLandscapeValue", "statsRatioPortraitValue", "statsRatioSquareValue"]
    }

    /// 从关于页进入数据概览，并确认已切换到概览页。
    private func openStats(in app: XCUIApplication) {
        let entry = app.buttons["openLibraryStats"]
        XCTAssertTrue(scrollToElement(entry, in: app), "关于页应提供数据概览入口")
        entry.tap()

        XCTAssertTrue(
            app.staticTexts["statsFavoritesValue"].waitForExistence(timeout: 10),
            "应进入数据概览页"
        )
    }

    /// 关于页内容较长，向下滚动直到找到目标控件。
    private func scrollToElement(_ element: XCUIElement, in app: XCUIApplication) -> Bool {
        guard element.waitForExistence(timeout: 10) else {
            for _ in 0..<8 where !element.exists {
                app.swipeUp()
            }
            return element.exists
        }

        for _ in 0..<8 where !element.isHittable {
            app.swipeUp()
        }
        return element.exists
    }

    /// 逐张全选删除，避免上一条用例留下的收藏影响断言。
    private func clearFavoritesIfNeeded(in app: XCUIApplication) {
        let favoriteCell = app.collectionViews.cells.element(boundBy: 0)
        guard favoriteCell.waitForExistence(timeout: 5) else { return }

        let selectButton = app.buttons["selectFavorites"]
        guard selectButton.waitForExistence(timeout: 5) else { return }
        selectButton.tap()

        let selectAllButton = app.buttons["selectAllFavorites"]
        guard selectAllButton.waitForExistence(timeout: 5) else { return }
        selectAllButton.tap()

        let deleteButton = app.buttons["deleteSelected"]
        guard deleteButton.waitForExistence(timeout: 5) else { return }
        deleteButton.tap()

        _ = app.staticTexts["还没有收藏"].waitForExistence(timeout: 10)
    }
}
