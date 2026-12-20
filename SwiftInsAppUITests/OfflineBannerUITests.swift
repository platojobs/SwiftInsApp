import XCTest

/// 离线提示：断网启动时在标签栏上方展示提示，联网时不展示。
final class OfflineBannerUITests: XCTestCase {

    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    func testBannerShowsWhileOffline() {
        let app = XCUIApplication()
        app.launchArguments = ["-uitest-stub-service", "-uitest-offline"]
        app.launch()

        let banner = app.descendants(matching: .any)["offlineBanner"]
        XCTAssertTrue(banner.waitForExistence(timeout: 15), "离线时应在界面上展示网络提示")
        XCTAssertEqual(banner.label, "当前无网络，已缓存的内容仍可查看")

        app.tabBars.buttons.element(boundBy: 2).tap()
        XCTAssertTrue(banner.exists, "切换标签后提示应继续可见")
    }

    func testBannerHiddenWhileOnline() {
        let app = XCUIApplication()
        app.launchArguments = ["-uitest-stub-service"]
        app.launch()

        XCTAssertTrue(
            app.collectionViews.cells.element(boundBy: 0).waitForExistence(timeout: 60),
            "图库应加载出图片"
        )
        XCTAssertFalse(
            app.descendants(matching: .any)["offlineBanner"].exists,
            "联网时不应展示离线提示"
        )
    }
}
