import XCTest

/// 关注作者：在作者作品页关注后，作者目录里的「关注」入口能看到该作者，并可长按取消关注。
final class FollowedAuthorsUITests: XCTestCase {

    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    func testFollowAuthorThenUnfollowFromFollowingList() throws {
        let app = XCUIApplication()
        app.launchArguments = ["-uitest-stub-service"]
        app.launch()

        // 从搜索页进入作者目录，选第一位作者。
        app.tabBars.buttons.element(boundBy: 1).tap()

        let allAuthors = app.buttons["search.authors.all"]
        XCTAssertTrue(allAuthors.waitForExistence(timeout: 30), "搜索页应提供作者目录入口")
        allAuthors.tap()

        let authorRow = app.tables["authors.list"].cells.element(boundBy: 0)
        XCTAssertTrue(authorRow.waitForExistence(timeout: 60), "作者目录应加载出作者")
        let authorName = authorRow.label
        XCTAssertFalse(authorName.isEmpty, "作者行应展示作者名")
        authorRow.tap()

        let follow = app.buttons["author.follow"]
        XCTAssertTrue(follow.waitForExistence(timeout: 15), "作者作品页应提供关注入口")
        // 上一次运行可能已关注过该作者，只在未关注时点按。
        if follow.value as? String != "已关注" {
            follow.tap()
        }
        XCTAssertEqual(follow.value as? String, "已关注", "关注后按钮应显示已关注")

        // 回到作者目录，从「关注」入口进入关注的作者列表。
        app.navigationBars.buttons.element(boundBy: 0).tap()

        let followingEntry = app.buttons["authors.followed"]
        XCTAssertTrue(followingEntry.waitForExistence(timeout: 15), "作者目录应提供关注的作者入口")
        followingEntry.tap()

        let list = app.tables["followedAuthors.list"]
        XCTAssertTrue(list.waitForExistence(timeout: 30), "关注的作者页应展示列表")

        let followedCell = list.cells.matching(
            NSPredicate(format: "label == %@", authorName)
        ).firstMatch
        XCTAssertTrue(
            followedCell.waitForExistence(timeout: 30),
            "关注的作者列表应出现 \(authorName)"
        )

        // 长按取消关注后，该作者应离开列表。
        followedCell.press(forDuration: 1.2)
        let unfollow = app.buttons["取消关注"].firstMatch
        XCTAssertTrue(unfollow.waitForExistence(timeout: 10), "长按应提供取消关注")
        unfollow.tap()

        XCTAssertTrue(
            waitUntilDisappears(followedCell, timeout: 10),
            "取消关注后 \(authorName) 应离开关注的作者列表"
        )
    }

    private func waitUntilDisappears(_ element: XCUIElement, timeout: TimeInterval) -> Bool {
        let expectation = XCTNSPredicateExpectation(
            predicate: NSPredicate(format: "exists == false"),
            object: element
        )
        return XCTWaiter.wait(for: [expectation], timeout: timeout) == .completed
    }
}
