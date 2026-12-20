import XCTest
@testable import SwiftInsApp

/// 详情页「复制图片信息」的文本：三行分别是作者、尺寸与编号、来源链接。
final class PhotoInfoTextTests: XCTestCase {

    func testInfoTextHasAuthorMetaAndSourceLinkLines() {
        let photo = makePhoto(id: "42", author: "Alejandro Escamilla", width: 600, height: 600)

        let lines = PhotoInfoText.make(for: photo).components(separatedBy: "\n")

        XCTAssertEqual(lines.count, 3, "图片信息应分为三行")
        XCTAssertEqual(lines[0], "Alejandro Escamilla", "第一行是作者名")
        XCTAssertTrue(lines[1].contains("600 × 600"), "第二行应包含原始尺寸")
        XCTAssertTrue(lines[1].contains("Picsum ID 42"), "第二行应包含 Picsum ID")
        XCTAssertEqual(lines[2], photo.url.absoluteString, "第三行是来源链接")
    }

    func testInfoTextKeepsNonSquareSize() {
        let photo = makePhoto(id: "7", author: "Sam Farrington", width: 1200, height: 800)

        let lines = PhotoInfoText.make(for: photo).components(separatedBy: "\n")

        XCTAssertEqual(lines[0], "Sam Farrington")
        XCTAssertTrue(lines[1].contains("1200 × 800"), "非方图也应展示真实宽高")
    }

    private func makePhoto(id: String, author: String, width: Int, height: Int) -> Photo {
        let url = URL(string: "https://picsum.photos/id/\(id)/\(width)/\(height)")!
        return Photo(
            id: id,
            author: author,
            width: width,
            height: height,
            url: url,
            downloadUrl: url
        )
    }
}
