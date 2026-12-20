import XCTest
@testable import SwiftInsApp

/// 收藏页按作者分组：分区排序、组内顺序、空作者归并与空列表。
final class FavoritesGroupingTests: XCTestCase {

    func testEmptyPhotosProduceNoSections() {
        XCTAssertTrue(FavoritesGrouping.sections(for: [], unknownAuthor: "未知作者").isEmpty)
    }

    func testGroupsByAuthorSortingSectionsAndKeepingPhotoOrder() {
        let photos = [
            Self.makePhoto(id: "1", author: "beta"),
            Self.makePhoto(id: "2", author: "Alpha"),
            Self.makePhoto(id: "3", author: "beta"),
            Self.makePhoto(id: "4", author: "alpha")
        ]

        let sections = FavoritesGrouping.sections(for: photos, unknownAuthor: "未知作者")

        XCTAssertEqual(sections.map(\.author), ["Alpha", "alpha", "beta"], "分区应按作者名升序")
        XCTAssertEqual(sections.map { $0.photos.map(\.id) }, [["2"], ["4"], ["1", "3"]], "组内应保持传入顺序")
    }

    func testBlankAuthorsAreMergedIntoUnknownSectionAndTrimmed() {
        let photos = [
            Self.makePhoto(id: "1", author: "  "),
            Self.makePhoto(id: "2", author: " Alejandro "),
            Self.makePhoto(id: "3", author: "")
        ]

        let sections = FavoritesGrouping.sections(for: photos, unknownAuthor: "未知作者")

        XCTAssertEqual(sections.count, 2)
        XCTAssertEqual(Set(sections.map(\.author)), ["Alejandro", "未知作者"])
        let unknown = sections.first { $0.author == "未知作者" }
        XCTAssertEqual(unknown?.photos.map(\.id), ["1", "3"], "空作者应归入同一个未知作者分区")
    }

    private static func makePhoto(id: String, author: String) -> Photo {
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
