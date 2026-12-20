import XCTest

/// 详情页作者快捷菜单：复制作者名、关注 / 取消关注作者、查看全部作品。
final class PhotoDetailAuthorActionsUITests: XCTestCase {

    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    func testAuthorMenuCopiesNameTogglesFollowAndOpensWorks() {
        let app = XCUIApplication()
        app.launchArguments = ["-uitest-stub-service"]
        app.launch()

        let firstPhoto = app.collectionViews.cells.element(boundBy: 0)
        XCTAssertTrue(firstPhoto.waitForExistence(timeout: 60), "图库应加载出图片")
        firstPhoto.tap()

        let authorLink = app.buttons["authorLink"]
        XCTAssertTrue(authorLink.waitForExistence(timeout: 15), "详情页应展示作者入口")
        let author = authorLink.label
        XCTAssertFalse(author.isEmpty, "作者入口应展示作者名")

        let feedback = app.staticTexts["detail.feedback"]

        // 复制作者名
        openAuthorMenu(on: authorLink, in: app)
        let copy = app.buttons["复制作者名"]
        XCTAssertTrue(copy.waitForExistence(timeout: 10), "作者菜单应包含复制作者名")
        copy.tap()
        XCTAssertTrue(waitForLabel(of: feedback, equals: "已复制作者名「\(author)」"), "复制后应给出提示")

        // 关注作者
        openAuthorMenu(on: authorLink, in: app)
        let follow = app.buttons["关注作者"]
        XCTAssertTrue(follow.waitForExistence(timeout: 10), "未关注时菜单应提供关注作者")
        follow.tap()
        XCTAssertTrue(waitForLabel(of: feedback, equals: "已关注 \(author)"), "关注后应给出提示")

        // 已关注后菜单应变为取消关注，点按后恢复未关注状态。
        openAuthorMenu(on: authorLink, in: app)
        let unfollow = app.buttons["取消关注"]
        XCTAssertTrue(unfollow.waitForExistence(timeout: 10), "已关注后菜单应变为取消关注")
        unfollow.tap()
        XCTAssertTrue(waitForLabel(of: feedback, equals: "已取消关注 \(author)"), "取消关注后应给出提示")

        // 查看全部作品：带入作者名并展示该作者的图片。
        openAuthorMenu(on: authorLink, in: app)
        let works = app.buttons["查看全部作品"]
        XCTAssertTrue(works.waitForExistence(timeout: 10), "作者菜单应包含查看全部作品")
        works.tap()

        let searchField = app.searchFields.firstMatch
        XCTAssertTrue(searchField.waitForExistence(timeout: 10), "作者作品页应展示搜索框")
        XCTAssertEqual(searchField.value as? String, author, "作者作品页应带入作者名")
        XCTAssertTrue(
            app.collectionViews.cells.element(boundBy: 0).waitForExistence(timeout: 60),
            "应展示该作者的图片"
        )
    }

    private func openAuthorMenu(on authorLink: XCUIElement, in app: XCUIApplication) {
        XCTAssertTrue(authorLink.waitForExistence(timeout: 10), "作者入口应存在")
        authorLink.press(forDuration: 1.2)
    }

    private func waitForLabel(of element: XCUIElement, equals expected: String) -> Bool {
        let predicate = NSPredicate(format: "label == %@", expected)
        let expectation = XCTNSPredicateExpectation(predicate: predicate, object: element)
        return XCTWaiter.wait(for: [expectation], timeout: 10) == .completed
    }
}
