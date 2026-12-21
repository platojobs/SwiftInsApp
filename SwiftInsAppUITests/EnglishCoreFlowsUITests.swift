import XCTest

/// 英文界面核心链路：图库到详情与全屏查看、搜索与收藏、浏览历史筛选都应以英文呈现。
final class EnglishCoreFlowsUITests: XCTestCase {

    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    func testEnglishGalleryDetailAndViewer() {
        let app = launchAppInEnglish()

        app.tabBars.buttons["Gallery"].tap()
        let firstPhoto = app.collectionViews.cells.element(boundBy: 0)
        XCTAssertTrue(firstPhoto.waitForExistence(timeout: 30), "Gallery should load photos")
        firstPhoto.tap()

        let fullScreenButton = app.buttons["Full Screen"]
        XCTAssertTrue(fullScreenButton.waitForExistence(timeout: 15), "Detail should offer Full Screen")
        XCTAssertTrue(
            app.buttons["Save to Library"].waitForExistence(timeout: 10),
            "Detail should offer Save to Library"
        )

        fullScreenButton.tap()
        let pageLabel = app.staticTexts["viewer.page"]
        XCTAssertTrue(pageLabel.waitForExistence(timeout: 15), "Viewer should show the page indicator")
        XCTAssertTrue(pageLabel.label.hasPrefix("1 / "), "Viewer should start on the first photo")

        let closeButton = app.buttons["Close"]
        XCTAssertTrue(closeButton.waitForExistence(timeout: 10), "Viewer should offer Close")
        closeButton.tap()
        XCTAssertTrue(
            app.buttons["Save to Library"].waitForExistence(timeout: 10),
            "Closing the viewer should return to the detail screen"
        )
    }

    func testEnglishSearchAndFavorites() {
        let app = launchAppInEnglish()

        app.tabBars.buttons["Search"].tap()
        let searchField = app.searchFields.firstMatch
        XCTAssertTrue(searchField.waitForExistence(timeout: 10), "Search should show an input field")
        XCTAssertEqual(
            searchField.placeholderValue,
            "Search by author or Picsum ID",
            "Search placeholder should be English"
        )

        searchField.tap()
        searchField.typeText("Alejandro\n")
        XCTAssertTrue(
            app.collectionViews.cells.element(boundBy: 0).waitForExistence(timeout: 30),
            "Search should show results"
        )

        let heart = app.collectionViews.buttons["Favorite"].firstMatch
        XCTAssertTrue(heart.waitForExistence(timeout: 10), "Result cards should offer Favorite")
        heart.tap()

        app.tabBars.buttons["Favorites"].tap()
        XCTAssertTrue(
            app.collectionViews.cells.element(boundBy: 0).waitForExistence(timeout: 10),
            "Favorites should show the saved photo"
        )
        let sortButton = app.buttons["sortFavorites"]
        XCTAssertTrue(sortButton.waitForExistence(timeout: 10), "Favorites should offer sorting")
        XCTAssertEqual(sortButton.label, "Sort", "Favorites sort entry should be English")
    }

    func testEnglishHistoryFavoritesOnlyFilter() {
        let app = launchAppInEnglish()

        app.tabBars.buttons["Gallery"].tap()
        let firstPhoto = app.collectionViews.cells.element(boundBy: 0)
        XCTAssertTrue(firstPhoto.waitForExistence(timeout: 30), "Gallery should load photos")
        firstPhoto.tap()
        XCTAssertTrue(
            app.buttons["Full Screen"].waitForExistence(timeout: 15),
            "Detail should open before returning to History"
        )
        app.navigationBars.buttons.element(boundBy: 0).tap()

        app.tabBars.buttons["History"].tap()
        XCTAssertTrue(app.staticTexts["Today"].waitForExistence(timeout: 10), "History should group by day")

        let filterButton = app.buttons["filterHistory"]
        XCTAssertTrue(filterButton.waitForExistence(timeout: 10), "History should offer filtering")
        XCTAssertEqual(filterButton.value as? String, "All History", "Default range should be All History")

        filterButton.tap()
        let favoritesOnly = app.buttons["Favorites Only"].firstMatch
        XCTAssertTrue(favoritesOnly.waitForExistence(timeout: 10), "Filter menu should offer Favorites Only")
        favoritesOnly.tap()

        XCTAssertTrue(
            app.staticTexts["No Favorited History"].waitForExistence(timeout: 10),
            "Empty state should be English"
        )

        let viewAllButton = app.buttons["View All History"]
        XCTAssertTrue(viewAllButton.waitForExistence(timeout: 10), "Empty state should offer a way back")
        viewAllButton.tap()
        XCTAssertTrue(
            app.collectionViews.cells.element(boundBy: 0).waitForExistence(timeout: 10),
            "All history should be visible again"
        )
    }

    /// 启动 App 并在关于页把语言切换为英文，返回已切好语言的 `app`。
    private func launchAppInEnglish() -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = ["-uitest-stub-service"]
        app.launch()

        let aboutTab = app.tabBars.buttons.element(boundBy: 4)
        XCTAssertTrue(aboutTab.waitForExistence(timeout: 15), "About tab should exist")
        aboutTab.tap()

        let languageButton = app.buttons["languageButton"]
        XCTAssertTrue(languageButton.waitForExistence(timeout: 10), "About should offer the language entry")
        languageButton.tap()

        let englishOption = app.buttons["English"]
        XCTAssertTrue(englishOption.waitForExistence(timeout: 10), "Language menu should list English")
        englishOption.tap()

        XCTAssertTrue(
            app.tabBars.buttons["Gallery"].waitForExistence(timeout: 10),
            "Interface should rebuild in English"
        )
        return app
    }
}
