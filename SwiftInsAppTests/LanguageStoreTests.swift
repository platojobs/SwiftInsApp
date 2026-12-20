import XCTest
@testable import SwiftInsApp

/// 应用内语言切换：偏好读写、系统语言解析与按语言取文案。
final class LanguageStoreTests: XCTestCase {

    private var suiteName = ""
    private var defaults: UserDefaults!

    override func setUp() {
        super.setUp()
        suiteName = "LanguageStoreTests-\(UUID().uuidString)"
        defaults = UserDefaults(suiteName: suiteName)
    }

    override func tearDown() {
        defaults.removePersistentDomain(forName: suiteName)
        defaults = nil
        super.tearDown()
    }

    func testDefaultsToSystemWhenNothingStored() {
        XCTAssertEqual(LanguageStore(defaults: defaults).selection, .system)
    }

    func testSelectionPersistsAcrossLaunches() {
        let store = LanguageStore(defaults: defaults)

        store.select(.english)
        XCTAssertEqual(store.selection, .english)

        let relaunched = LanguageStore(defaults: defaults)
        XCTAssertEqual(relaunched.selection, .english, "语言选择应写入本机")
    }

    func testUnknownStoredValueFallsBackToSystem() {
        defaults.set("fr", forKey: LanguageStore.storageKey)

        XCTAssertEqual(LanguageStore(defaults: defaults).selection, .system)
    }

    func testResolveSystemPreferredLanguage() {
        XCTAssertEqual(AppLanguage.resolved(from: ["zh-Hans-CN", "en-US"]), .chineseSimplified)
        XCTAssertEqual(AppLanguage.resolved(from: ["en-US"]), .english)
        XCTAssertEqual(
            AppLanguage.resolved(from: ["ja-JP"]),
            .chineseSimplified,
            "未支持的系统语言回退到开发语言"
        )
        XCTAssertEqual(AppLanguage.resolved(from: []), .chineseSimplified)
    }

    func testStringsFollowSelection() {
        let store = LanguageStore(defaults: defaults)

        store.select(.english)
        XCTAssertEqual(store.string(forKey: "tab.gallery"), "Gallery")

        store.select(.chineseSimplified)
        XCTAssertEqual(store.string(forKey: "tab.gallery"), "图库")
    }

    func testSelectingSameLanguageKeepsSelection() {
        let store = LanguageStore(defaults: defaults)
        store.select(.chineseSimplified)

        store.select(.chineseSimplified)

        XCTAssertEqual(store.selection, .chineseSimplified)
        XCTAssertEqual(store.string(forKey: "tab.search"), "搜索")
    }

    func testDisplayNamesUseTheirOwnLanguage() {
        XCTAssertEqual(AppLanguage.english.displayName, "English")
        XCTAssertEqual(AppLanguage.chineseSimplified.displayName, "简体中文")
    }

    func testLocalizedUsesSharedSelection() {
        let store = LanguageStore.shared
        let previous = store.selection
        defer { store.select(previous) }

        store.select(.english)
        XCTAssertEqual(localized("tab.favorites"), "Favorites")
    }
}
