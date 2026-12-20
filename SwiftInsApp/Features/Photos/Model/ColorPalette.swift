import UIKit

/// 图片主色板中的一种颜色，保留 RGB 分量以便展示与复制十六进制文案。
struct PaletteColor: Equatable {

    let red: UInt8
    let green: UInt8
    let blue: UInt8

    init(red: UInt8, green: UInt8, blue: UInt8) {
        self.red = red
        self.green = green
        self.blue = blue
    }

    /// 形如 #2F6BFF 的十六进制文案。
    var hex: String {
        String(format: "#%02X%02X%02X", red, green, blue)
    }

    var uiColor: UIColor {
        UIColor(
            red: CGFloat(red) / 255,
            green: CGFloat(green) / 255,
            blue: CGFloat(blue) / 255,
            alpha: 1
        )
    }
}

/// 主色提取：把图片缩小后统计高频颜色，过滤接近纯白 / 纯黑的背景色，再挑出彼此差异明显的几种颜色。
///
/// 采样过程不依赖网络与视图层级，便于单独用合成图片做单元测试。
enum ColorPaletteExtractor {

    /// 默认最多展示的颜色数。
    static let defaultMaxColors = 3
    /// 采样尺寸：32 × 32 已足够反映大色块，同时保证计算量很小。
    static let sampleSide = 32
    /// 归一化 RGB 距离小于该值的颜色会被视为同一种，避免主色板里出现相近色。
    static let mergeDistance: CGFloat = 0.16

    static func palette(from image: UIImage, maxColors: Int = defaultMaxColors) -> [PaletteColor] {
        guard maxColors > 0, let cgImage = image.cgImage else { return [] }

        let side = sampleSide
        var pixels = [UInt8](repeating: 0, count: side * side * 4)
        guard let context = CGContext(
            data: &pixels,
            width: side,
            height: side,
            bitsPerComponent: 8,
            bytesPerRow: side * 4,
            space: CGColorSpaceCreateDeviceRGB(),
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ) else {
            return []
        }

        context.interpolationQuality = .low
        context.draw(cgImage, in: CGRect(x: 0, y: 0, width: side, height: side))

        var counts: [Int: Int] = [:]
        for index in stride(from: 0, to: pixels.count, by: 4) {
            guard pixels[index + 3] > 32 else { continue }
            let key = bucketKey(
                red: pixels[index],
                green: pixels[index + 1],
                blue: pixels[index + 2]
            )
            counts[key, default: 0] += 1
        }
        guard !counts.isEmpty else { return [] }

        // 同频次时按色值排序，保证结果稳定可测。
        let ranked = counts.sorted { lhs, rhs in
            lhs.value == rhs.value ? lhs.key < rhs.key : lhs.value > rhs.value
        }
        let colored = ranked.filter { isBackgroundColor(key: $0.key) == false }
        let candidates = colored.isEmpty ? ranked : colored

        var result: [PaletteColor] = []
        for (key, _) in candidates {
            let color = color(at: key)
            if result.contains(where: { distance($0, color) < mergeDistance }) { continue }
            result.append(color)
            if result.count == maxColors { break }
        }
        return result
    }

    // MARK: - Private

    /// 4 位 / 通道量化后的 key：r << 8 | g << 4 | b。
    private static func bucketKey(red: UInt8, green: UInt8, blue: UInt8) -> Int {
        (Int(red) >> 4) << 8 | (Int(green) >> 4) << 4 | (Int(blue) >> 4)
    }

    private static func color(at key: Int) -> PaletteColor {
        PaletteColor(
            red: UInt8((key >> 8) & 0xF) * 17,
            green: UInt8((key >> 4) & 0xF) * 17,
            blue: UInt8(key & 0xF) * 17
        )
    }

    /// 过亮（接近纯白）或过暗（接近纯黑）的桶视为背景，不进入主色板。
    private static func isBackgroundColor(key: Int) -> Bool {
        let color = color(at: key)
        let brightness = (
            0.299 * Double(color.red)
                + 0.587 * Double(color.green)
                + 0.114 * Double(color.blue)
        ) / 255
        return brightness < 0.06 || brightness > 0.96
    }

    private static func distance(_ lhs: PaletteColor, _ rhs: PaletteColor) -> CGFloat {
        let red = CGFloat(Int(lhs.red) - Int(rhs.red))
        let green = CGFloat(Int(lhs.green) - Int(rhs.green))
        let blue = CGFloat(Int(lhs.blue) - Int(rhs.blue))
        return sqrt(red * red + green * green + blue * blue) / 441.67
    }
}
