import UIKit
import XCTest
@testable import SwiftInsApp

/// 主色提取：纯色、双色、背景过滤、相近色合并与数量上限。
final class ColorPaletteTests: XCTestCase {

    func testSolidImageReturnsThatColor() {
        let palette = ColorPaletteExtractor.palette(from: makeSolidImage(color: .red))

        XCTAssertEqual(palette.map(\.hex), ["#FF0000"])
    }

    func testTwoColorImageReturnsBothColors() {
        let image = makeImage(size: CGSize(width: 400, height: 400)) { size in
            UIColor.red.setFill()
            UIRectFill(CGRect(x: 0, y: 0, width: size.width / 2, height: size.height))
            UIColor.blue.setFill()
            UIRectFill(CGRect(x: size.width / 2, y: 0, width: size.width / 2, height: size.height))
        }

        let palette = ColorPaletteExtractor.palette(from: image)

        XCTAssertEqual(Set(palette.map(\.hex)), ["#FF0000", "#0000FF"])
    }

    func testSkipsNearWhiteBackground() {
        let image = makeImage(size: CGSize(width: 400, height: 400)) { size in
            UIColor.white.setFill()
            UIRectFill(CGRect(origin: .zero, size: size))
            UIColor.red.setFill()
            UIRectFill(CGRect(x: 0, y: 0, width: size.width * 0.1, height: size.height * 0.1))
        }

        let palette = ColorPaletteExtractor.palette(from: image)

        XCTAssertEqual(palette.first?.hex, "#FF0000", "接近纯白的背景不应出现在主色板里")
        XCTAssertFalse(palette.contains(where: { $0.hex == "#FFFFFF" }))
    }

    func testFallsBackToWhiteWhenOnlyBackground() {
        let palette = ColorPaletteExtractor.palette(from: makeSolidImage(color: .white))

        XCTAssertEqual(palette.map(\.hex), ["#FFFFFF"], "整张都是背景色时仍给出一种颜色")
    }

    func testMergesSimilarColors() {
        let image = makeImage(size: CGSize(width: 400, height: 400)) { size in
            UIColor(red: 1, green: 0, blue: 0, alpha: 1).setFill()
            UIRectFill(CGRect(x: 0, y: 0, width: size.width / 2, height: size.height))
            UIColor(red: 1, green: 30 / 255, blue: 0, alpha: 1).setFill()
            UIRectFill(CGRect(x: size.width / 2, y: 0, width: size.width / 2, height: size.height))
        }

        let palette = ColorPaletteExtractor.palette(from: image)

        XCTAssertEqual(palette.count, 1, "肉眼几乎一样的颜色只保留一种")
    }

    func testLimitsColorCount() {
        let image = makeImage(size: CGSize(width: 400, height: 400)) { size in
            let half = size.width / 2
            UIColor.red.setFill()
            UIRectFill(CGRect(x: 0, y: 0, width: half, height: half))
            UIColor.green.setFill()
            UIRectFill(CGRect(x: half, y: 0, width: half, height: half))
            UIColor.blue.setFill()
            UIRectFill(CGRect(x: 0, y: half, width: half, height: half))
            UIColor.yellow.setFill()
            UIRectFill(CGRect(x: half, y: half, width: half, height: half))
        }

        let palette = ColorPaletteExtractor.palette(from: image, maxColors: 3)

        XCTAssertEqual(palette.count, 3, "默认最多三种颜色")
    }

    func testHexFormatting() {
        let color = PaletteColor(red: 0, green: 171, blue: 255)

        XCTAssertEqual(color.hex, "#00ABFF")
    }

    func testImageWithoutCGImageReturnsEmpty() {
        XCTAssertTrue(ColorPaletteExtractor.palette(from: UIImage()).isEmpty)
    }

    // MARK: - Helpers

    private func makeSolidImage(color: UIColor, size: CGSize = CGSize(width: 400, height: 400)) -> UIImage {
        makeImage(size: size) { size in
            color.setFill()
            UIRectFill(CGRect(origin: .zero, size: size))
        }
    }

    private func makeImage(size: CGSize, draw: (CGSize) -> Void) -> UIImage {
        let format = UIGraphicsImageRendererFormat.default()
        format.scale = 1
        let renderer = UIGraphicsImageRenderer(size: size, format: format)
        return renderer.image { _ in
            draw(size)
        }
    }
}
