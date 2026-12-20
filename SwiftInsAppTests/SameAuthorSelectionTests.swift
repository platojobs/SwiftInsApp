import XCTest
@testable import SwiftInsApp

/// 「选择同作者」：按作者名忽略大小写与首尾空白匹配，空作者归为同一组。
final class SameAuthorSelectionTests: XCTestCase {

    func testMatchesSameAuthorIgnoringCaseAndWhitespace() {
        let photos = [
            makePhoto(id: "1", author: "  Alejandro Escamilla "),
            makePhoto(id: "2", author: "alejandro escamilla"),
            makePhoto(id: "3", author: "Sam Farrington")
        ]

        let ids = SameAuthorSelection.ids(sharingAuthorOf: photos[2], in: photos)

        XCTAssertEqual(ids, ["3"], "只选中作者名相同的图片")
    }

    func testNormalizedAuthorMatchesAllVariants() {
        let photos = [
            makePhoto(id: "1", author: "Alejandro Escamilla"),
            makePhoto(id: "2", author: " alejandro escamilla"),
            makePhoto(id: "3", author: "Sam Farrington")
        ]

        let ids = SameAuthorSelection.ids(sharingAuthorOf: photos[1], in: photos)

        XCTAssertEqual(ids, ["1", "2"], "忽略大小写与首尾空白后应视为同一位作者")
    }

    func testBlankAuthorsShareOneGroup() {
        let photos = [
            makePhoto(id: "1", author: ""),
            makePhoto(id: "2", author: "   "),
            makePhoto(id: "3", author: "Sam Farrington")
        ]

        let ids = SameAuthorSelection.ids(sharingAuthorOf: photos[0], in: photos)

        XCTAssertEqual(ids, ["1", "2"], "空作者应归入同一组")
    }

    func testPhotoOutsideListYieldsNoMatch() {
        let photos = [makePhoto(id: "1", author: "Alejandro Escamilla")]
        let outsider = makePhoto(id: "9", author: "Sam Farrington")

        XCTAssertTrue(
            SameAuthorSelection.ids(sharingAuthorOf: outsider, in: photos).isEmpty,
            "列表里没有同作者图片时结果为空"
        )
    }

    private func makePhoto(id: String, author: String) -> Photo {
        let url = URL(string: "https://picsum.photos/id/\(id)/600/600")!
        return Photo(
            id: id,
            author: author,
            width: 600,
            height: 600,
            url: url,
            downloadUrl: url
        )
    }
}
