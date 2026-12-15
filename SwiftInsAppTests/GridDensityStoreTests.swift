import XCTest
@testable import SwiftInsApp

/// 网格密度偏好：默认两列、选择后持久化、变更可被订阅。
@MainActor
final class GridDensityStoreTests: XCTestCase {

    private let suiteName = "com.platojobs.SwiftInsApp.gridDensityTests"

    override func tearDown() {
        UserDefaults(suiteName: suiteName)?.removePersistentDomain(forName: suiteName)
        super.tearDown()
    }

    func testDefaultsToTwoColumns() {
        let defaults = makeDefaults()
        let store = GridDensityStore(defaults: defaults)

        XCTAssertEqual(store.density, .two)
        XCTAssertEqual(store.density.columns, 2)
    }

    func testSelectionPersistsAcrossRelaunch() {
        let defaults = makeDefaults()
        GridDensityStore(defaults: defaults).set(.three)

        let reloaded = GridDensityStore(defaults: defaults)
        XCTAssertEqual(reloaded.density, .three, "重新创建后应读取上次选择")
        XCTAssertEqual(reloaded.density.columns, 3)
    }

    func testPublishesChangesOnlyWhenValueDiffers() {
        let defaults = makeDefaults()
        let store = GridDensityStore(defaults: defaults)
        var received: [PhotoGridDensity] = []
        let cancellable = store.densityPublisher.sink { received.append($0) }

        store.set(.three)
        store.set(.three)

        XCTAssertEqual(received, [.two, .three], "相同密度不应重复发布")
        cancellable.cancel()
    }

    private func makeDefaults() -> UserDefaults {
        let defaults = UserDefaults(suiteName: suiteName)!
        defaults.removePersistentDomain(forName: suiteName)
        return defaults
    }
}
