import UIKit

/// 壁纸比例：生成壁纸时把原图按这些比例居中裁切。
enum WallpaperAspect: CaseIterable {

    /// 竖屏手机屏幕，适合直接设为锁屏 / 主屏壁纸。
    case screen
    case square
    /// 经典 4:3。
    case classic
    /// 保持原图比例，只做尺寸收敛。
    case original

    var titleKey: String {
        switch self {
        case .screen:
            return "wallpaper.aspect.screen"
        case .square:
            return "wallpaper.aspect.square"
        case .classic:
            return "wallpaper.aspect.classic"
        case .original:
            return "wallpaper.aspect.original"
        }
    }

    /// 目标宽高比（宽 / 高）；`original` 跟随原图，返回 nil。
    var ratio: CGFloat? {
        switch self {
        case .screen:
            return 9.0 / 19.5
        case .square:
            return 1
        case .classic:
            return 4.0 / 3.0
        case .original:
            return nil
        }
    }
}

/// 壁纸生成：按目标比例居中裁切并限制最大边长，
/// 输出不拉伸、不放大原图的图片，供保存到相册或分享。
enum WallpaperComposer {

    /// 输出图片的最长边上限，兼顾清晰度与内存占用。
    static let maximumPixelSize: CGFloat = 2400

    static func compose(_ image: UIImage, aspect: WallpaperAspect) -> UIImage {
        let source = normalized(image)
        let target = targetSize(for: source.size, aspect: aspect)

        let format = UIGraphicsImageRendererFormat.default()
        format.scale = 1
        format.opaque = true

        return UIGraphicsImageRenderer(size: target, format: format).image { _ in
            // 等比放大到刚好铺满目标尺寸，再居中裁掉多余部分，避免画面被拉伸。
            let scale = max(target.width / source.size.width, target.height / source.size.height)
            let size = CGSize(
                width: source.size.width * scale,
                height: source.size.height * scale
            )
            let origin = CGPoint(
                x: (target.width - size.width) / 2,
                y: (target.height - size.height) / 2
            )
            source.draw(in: CGRect(origin: origin, size: size))
        }
    }

    /// 目标像素尺寸：先按目标比例裁掉多余的一边，再对超长边做等比收敛。
    static func targetSize(for source: CGSize, aspect: WallpaperAspect) -> CGSize {
        guard source.width > 0, source.height > 0 else { return CGSize(width: 1, height: 1) }

        let ratio = aspect.ratio ?? source.width / source.height
        var width = source.width
        var height = source.height

        if source.width / source.height > ratio {
            // 原图比目标更宽：高度不变，裁掉左右两侧。
            width = height * ratio
        } else {
            // 原图比目标更高：宽度不变，裁掉上下两侧。
            height = width / ratio
        }

        let longest = max(width, height)
        if longest > maximumPixelSize {
            let scale = maximumPixelSize / longest
            width *= scale
            height *= scale
        }

        return CGSize(width: max(width.rounded(), 1), height: max(height.rounded(), 1))
    }

    // MARK: - Private

    /// 统一成 scale 为 1 的位图：既把方向摆正，也让后续按像素计算尺寸。
    private static func normalized(_ image: UIImage) -> UIImage {
        guard image.scale != 1 || image.imageOrientation != .up else { return image }

        let pixelSize = CGSize(
            width: image.size.width * image.scale,
            height: image.size.height * image.scale
        )
        let format = UIGraphicsImageRendererFormat.default()
        format.scale = 1
        format.opaque = true

        return UIGraphicsImageRenderer(size: pixelSize, format: format).image { _ in
            image.draw(in: CGRect(origin: .zero, size: pixelSize))
        }
    }
}
