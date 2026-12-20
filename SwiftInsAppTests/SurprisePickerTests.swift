import XCTest
@testable import SwiftInsApp

/// 「随机一张」取图规则：空池返回 nil、单张仍可取、连续两次不重复。
final class SurprisePickerTests: XCTestCase {

    func testEmptyPoolReturnsNil() {
        var generator = SeededGenerator(seed: 1)
        XCTAssertNil(
            SurprisePicker.pick(from: [], excluding: nil, using: &generator)
        )
    }

    func testSinglePhotoIsReturnedEvenWhenExcluded() {
        let photos = [Self.makePhoto(id: "1")]
        var generator = SeededGenerator(seed: 7)

        let picked = SurprisePicker.pick(from: photos, excluding: "1", using: &generator)
        XCTAssertEqual(picked?.id, "1", "只有一张时仍应返回它")
    }

    func testNeverPicksTheExcludedPhoto() {
        let photos = ["1", "2", "3"].map { Self.makePhoto(id: $0) }
        var generator = SeededGenerator(seed: 42)

        for _ in 0..<50 {
            let picked = SurprisePicker.pick(from: photos, excluding: "2", using: &generator)
            XCTAssertNotNil(picked)
            XCTAssertNotEqual(picked?.id, "2", "连续两次不应挑到同一张")
        }
    }

    func testPicksOnlyFromPoolAndCoversWholePoolWithFixedSeed() {
        let photos = ["1", "2", "3", "4"].map { Self.makePhoto(id: $0) }
        var generator = SeededGenerator(seed: 2024)
        var pickedIDs: Set<String> = []

        for _ in 0..<200 {
            guard let picked = SurprisePicker.pick(from: photos, excluding: nil, using: &generator) else {
                return XCTFail("候选池非空时应总能挑到一张")
            }
            XCTAssertTrue(photos.map(\.id).contains(picked.id), "只能从候选池里挑")
            pickedIDs.insert(picked.id)
        }

        XCTAssertEqual(pickedIDs.count, photos.count, "多次随机应覆盖整个候选池")
    }

    private static func makePhoto(id: String) -> Photo {
        let url = URL(string: "https://picsum.photos/id/\(id)/600/600")!
        return Photo(
            id: id,
            author: "Author \(id)",
            width: 600,
            height: 600,
            url: url,
            downloadUrl: url
        )
    }
}

/// 固定种子的随机数生成器，保证单元测试结果可复现。
private struct SeededGenerator: RandomNumberGenerator {

    private var state: UInt64

    init(seed: UInt64) {
        state = seed
    }

    mutating func next() -> UInt64 {
        state &+= 0x9E37_79B9_7F4A_7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
        z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
        return z ^ (z >> 31)
    }
}
