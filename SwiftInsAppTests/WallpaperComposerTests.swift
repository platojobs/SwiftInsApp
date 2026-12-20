import XCTest
@testable import SwiftInsApp

/// 壁纸生成：按比例居中裁切、长边收敛，且不拉伸画面。
final class WallpaperComposerTests: XCTestCase {

    func testSquareAspectCropsLandscapeToSquare() {
        let target = WallpaperComposer.targetSize(
            for: CGSize(width: 1200, height: 800),
            aspect: .square
        )
        XCTAssertEqual(target, CGSize(width: 800, height: 800), "方形壁纸以短边为准裁切")
    }

    func testScreenAspectProducesTallWallpaper() {
        let target = WallpaperComposer.targetSize(
            for: CGSize(width: 1200, height: 800),
            aspect: .screen
        )
        XCTAssertEqual(target.height, 800, "屏幕比例下高度保持不变")
        XCTAssertEqual(
            Double(target.height / target.width),
            19.5 / 9,
            accuracy: 0.01,
            "裁切后应接近竖屏比例"
        )
    }

    func testClassicAspectCropsPortraitPhoto() {
        let target = WallpaperComposer.targetSize(
            for: CGSize(width: 800, height: 1200),
            aspect: .classic
        )
        XCTAssertEqual(target, CGSize(width: 800, height: 600), "竖图裁成 4:3 时保留宽度")
    }

    func testOriginalAspectKeepsSourceSize() {
        let target = WallpaperComposer.targetSize(
            for: CGSize(width: 1200, height: 800),
            aspect: .original
        )
        XCTAssertEqual(target, CGSize(width: 1200, height: 800))
    }

    func testLongestSideIsCapped() {
        let target = WallpaperComposer.targetSize(
            for: CGSize(width: 4000, height: 3000),
            aspect: .original
        )
        XCTAssertEqual(target, CGSize(width: 2400, height: 1800), "超长边应收敛到上限")
    }

    func testComposeProducesExpectedPixelSize() {
        let source = Self.makeImage(size: CGSize(width: 1200, height: 800))
        let composed = WallpaperComposer.compose(source, aspect: .square)

        XCTAssertEqual(composed.size, CGSize(width: 800, height: 800))
        XCTAssertEqual(composed.scale, 1, "输出按像素计算，方便直接保存")
        XCTAssertNotNil(composed.cgImage)
    }

    private static func makeImage(size: CGSize) -> UIImage {
        let format = UIGraphicsImageRendererFormat.default()
        format.scale = 1
        format.opaque = true
        return UIGraphicsImageRenderer(size: size, format: format).image { context in
            UIColor.systemTeal.setFill()
            context.fill(CGRect(origin: .zero, size: size))
        }
    }
}
