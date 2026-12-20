import UIKit

/// 拼贴合成：把多张图片按网格拼成一张方形画布，供保存或分享。
///
/// 布局与裁切规则都是静态纯函数，便于单元测试；合成本身只做 UIKit 绘制。
enum PhotoCollageComposer {

    /// 单张拼贴最多合成的图片数。
    static let maxPhotoCount = 9
    static let defaultCanvasSize: CGFloat = 1200
    /// 画布四周与格子之间的间距。
    static let defaultSpacing: CGFloat = 12

    /// 列数：1 张铺满画布，2-4 张两列，5 张及以上三列。
    static func columns(for count: Int) -> Int {
        switch count {
        case ...1:
            return 1
        case 2...4:
            return 2
        default:
            return 3
        }
    }

    static func rows(for count: Int) -> Int {
        guard count > 0 else { return 0 }
        return Int(ceil(Double(count) / Double(columns(for: count))))
    }

    /// 每张图片在画布上的目标矩形，按行优先排列；最后一行不足时左侧依次排列。
    static func frames(
        for count: Int,
        canvasSize: CGFloat = defaultCanvasSize,
        spacing: CGFloat = defaultSpacing
    ) -> [CGRect] {
        guard count > 0 else { return [] }

        let columnCount = columns(for: count)
        let rowCount = rows(for: count)
        let cellWidth = (canvasSize - spacing * CGFloat(columnCount + 1)) / CGFloat(columnCount)
        let cellHeight = (canvasSize - spacing * CGFloat(rowCount + 1)) / CGFloat(rowCount)

        return (0..<count).map { index in
            let column = index % columnCount
            let row = index / columnCount
            return CGRect(
                x: spacing + CGFloat(column) * (cellWidth + spacing),
                y: spacing + CGFloat(row) * (cellHeight + spacing),
                width: cellWidth,
                height: cellHeight
            )
        }
    }

    /// 等比填满目标矩形所需的绘制区域：短边裁切、居中，不拉伸图片。
    static func aspectFillRect(for imageSize: CGSize, in rect: CGRect) -> CGRect {
        guard imageSize.width > 0, imageSize.height > 0, rect.width > 0, rect.height > 0 else {
            return rect
        }

        let scale = max(rect.width / imageSize.width, rect.height / imageSize.height)
        let size = CGSize(width: imageSize.width * scale, height: imageSize.height * scale)
        return CGRect(
            x: rect.midX - size.width / 2,
            y: rect.midY - size.height / 2,
            width: size.width,
            height: size.height
        )
    }

    /// 合成拼贴；没有图片时返回 nil。
    static func makeCollage(
        from images: [UIImage],
        canvasSize: CGFloat = defaultCanvasSize,
        spacing: CGFloat = defaultSpacing,
        backgroundColor: UIColor = .white
    ) -> UIImage? {
        let photos = Array(images.prefix(maxPhotoCount))
        guard !photos.isEmpty else { return nil }

        let side = max(canvasSize, 1)
        let format = UIGraphicsImageRendererFormat.default()
        format.scale = 1
        format.opaque = true
        let renderer = UIGraphicsImageRenderer(
            size: CGSize(width: side, height: side),
            format: format
        )

        return renderer.image { context in
            backgroundColor.setFill()
            context.fill(CGRect(x: 0, y: 0, width: side, height: side))

            let rects = frames(for: photos.count, canvasSize: side, spacing: spacing)
            for (image, rect) in zip(photos, rects) {
                context.cgContext.saveGState()
                context.cgContext.clip(to: rect)
                image.draw(in: aspectFillRect(for: image.size, in: rect))
                context.cgContext.restoreGState()
            }
        }
    }
}
