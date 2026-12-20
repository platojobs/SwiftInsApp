import UIKit
import XCTest
@testable import SwiftInsApp

/// 拼贴合成：列数规则、每张图的位置、等比裁切与最终画布。
final class PhotoCollageComposerTests: XCTestCase {

    func testColumnsFollowPhotoCount() {
        XCTAssertEqual(PhotoCollageComposer.columns(for: 1), 1, "单张铺满画布")
        XCTAssertEqual(PhotoCollageComposer.columns(for: 2), 2)
        XCTAssertEqual(PhotoCollageComposer.columns(for: 4), 2)
        XCTAssertEqual(PhotoCollageComposer.columns(for: 5), 3)
        XCTAssertEqual(PhotoCollageComposer.columns(for: 9), 3)
    }

    func testRowsFollowPhotoCount() {
        XCTAssertEqual(PhotoCollageComposer.rows(for: 0), 0)
        XCTAssertEqual(PhotoCollageComposer.rows(for: 1), 1)
        XCTAssertEqual(PhotoCollageComposer.rows(for: 3), 2)
        XCTAssertEqual(PhotoCollageComposer.rows(for: 9), 3)
    }

    func testSinglePhotoFillsCanvasWithPadding() {
        let frames = PhotoCollageComposer.frames(for: 1, canvasSize: 1200, spacing: 12)

        XCTAssertEqual(frames.count, 1)
        XCTAssertEqual(frames[0].minX, 12, accuracy: 0.01)
        XCTAssertEqual(frames[0].minY, 12, accuracy: 0.01)
        XCTAssertEqual(frames[0].width, 1176, accuracy: 0.01)
        XCTAssertEqual(frames[0].height, 1176, accuracy: 0.01)
    }

    func testFramesStayInsideCanvasWithoutOverlap() {
        for count in 1...9 {
            let frames = PhotoCollageComposer.frames(for: count, canvasSize: 1200, spacing: 12)
            XCTAssertEqual(frames.count, count)

            let canvas = CGRect(x: 0, y: 0, width: 1200, height: 1200)
            for frame in frames {
                XCTAssertTrue(canvas.contains(frame.insetBy(dx: 0.01, dy: 0.01)), "第 \(count) 张时应落在画布内")
            }

            for (index, frame) in frames.enumerated() {
                for other in frames[(index + 1)...] {
                    XCTAssertFalse(frame.intersects(other), "格子之间不应重叠")
                }
            }
        }
    }

    func testTwoPhotosSitSideBySide() {
        let frames = PhotoCollageComposer.frames(for: 2, canvasSize: 1200, spacing: 12)

        XCTAssertEqual(frames[0].minY, frames[1].minY, accuracy: 0.01, "两列应在同一行")
        XCTAssertEqual(frames[0].maxX + 12, frames[1].minX, accuracy: 0.01, "中间只留一个间距")
        XCTAssertEqual(frames[1].maxX + 12, 1200, accuracy: 0.01, "右侧留出同样的间距")
    }

    func testAspectFillRectCoversCellAndCropsWidePhoto() {
        let cell = CGRect(x: 12, y: 12, width: 582, height: 582)
        let filled = PhotoCollageComposer.aspectFillRect(
            for: CGSize(width: 600, height: 300),
            in: cell
        )

        XCTAssertEqual(filled.height, 582, accuracy: 0.01, "短边先填满格子高度")
        XCTAssertEqual(filled.width, 1164, accuracy: 0.01, "宽图左右会被裁掉")
        XCTAssertEqual(filled.midX, cell.midX, accuracy: 0.01, "横向居中")
        XCTAssertEqual(filled.midY, cell.midY, accuracy: 0.01, "纵向居中")
    }

    func testAspectFillRectCoversCellAndCropsTallPhoto() {
        let cell = CGRect(x: 0, y: 0, width: 300, height: 300)
        let filled = PhotoCollageComposer.aspectFillRect(
            for: CGSize(width: 100, height: 400),
            in: cell
        )

        XCTAssertEqual(filled.width, 300, accuracy: 0.01, "短边先填满格子宽度")
        XCTAssertEqual(filled.height, 1200, accuracy: 0.01, "高图上下会被裁掉")
    }

    func testMakeCollageReturnsSquareCanvas() {
        let collage = PhotoCollageComposer.makeCollage(
            from: [makeImage(color: .red, size: CGSize(width: 600, height: 600))],
            canvasSize: 1200
        )

        XCTAssertEqual(collage?.size, CGSize(width: 1200, height: 1200))
    }

    func testMakeCollageDrawsEveryPhoto() throws {
        let image = try XCTUnwrap(
            PhotoCollageComposer.makeCollage(
                from: [
                    makeImage(color: .red, size: CGSize(width: 600, height: 600)),
                    makeImage(color: .blue, size: CGSize(width: 600, height: 600))
                ],
                canvasSize: 1200
            )
        )

        assertColor(pixelColor(at: CGPoint(x: 2, y: 2), in: image), equals: .white)
        assertColor(pixelColor(at: CGPoint(x: 300, y: 300), in: image), equals: .red)
        assertColor(pixelColor(at: CGPoint(x: 900, y: 300), in: image), equals: .blue)
    }

    func testMakeCollageWithoutPhotosReturnsNil() {
        XCTAssertNil(PhotoCollageComposer.makeCollage(from: []))
    }

    // MARK: - Helpers

    private func makeImage(color: UIColor, size: CGSize) -> UIImage {
        let format = UIGraphicsImageRendererFormat.default()
        format.scale = 1
        let renderer = UIGraphicsImageRenderer(size: size, format: format)
        return renderer.image { context in
            color.setFill()
            context.fill(CGRect(origin: .zero, size: size))
        }
    }

    /// 按 UIKit 坐标读取某个像素的颜色，便于确认拼贴真的画上了图片。
    private func pixelColor(at point: CGPoint, in image: UIImage) -> UIColor {
        guard let cgImage = image.cgImage else { return .clear }

        var pixel = [UInt8](repeating: 0, count: 4)
        guard let context = CGContext(
            data: &pixel,
            width: 1,
            height: 1,
            bitsPerComponent: 8,
            bytesPerRow: 4,
            space: CGColorSpaceCreateDeviceRGB(),
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ) else {
            return .clear
        }

        // CGContext 原点在左下，先平移到目标像素再绘制整张图。
        context.translateBy(x: -point.x, y: point.y - image.size.height)
        context.draw(cgImage, in: CGRect(origin: .zero, size: image.size))

        return UIColor(
            red: CGFloat(pixel[0]) / 255,
            green: CGFloat(pixel[1]) / 255,
            blue: CGFloat(pixel[2]) / 255,
            alpha: CGFloat(pixel[3]) / 255
        )
    }

    private func assertColor(
        _ actual: UIColor,
        equals expected: UIColor,
        accuracy: CGFloat = 0.06,
        file: StaticString = #filePath,
        line: UInt = #line
    ) {
        var actualRed: CGFloat = 0
        var actualGreen: CGFloat = 0
        var actualBlue: CGFloat = 0
        var actualAlpha: CGFloat = 0
        actual.getRed(&actualRed, green: &actualGreen, blue: &actualBlue, alpha: &actualAlpha)

        var expectedRed: CGFloat = 0
        var expectedGreen: CGFloat = 0
        var expectedBlue: CGFloat = 0
        var expectedAlpha: CGFloat = 0
        expected.getRed(&expectedRed, green: &expectedGreen, blue: &expectedBlue, alpha: &expectedAlpha)

        XCTAssertEqual(actualRed, expectedRed, accuracy: accuracy, "红色分量不匹配", file: file, line: line)
        XCTAssertEqual(actualGreen, expectedGreen, accuracy: accuracy, "绿色分量不匹配", file: file, line: line)
        XCTAssertEqual(actualBlue, expectedBlue, accuracy: accuracy, "蓝色分量不匹配", file: file, line: line)
    }
}
