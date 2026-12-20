import Foundation

/// 详情页「复制图片信息」的文本：作者、尺寸与编号、来源链接各占一行，抽成纯函数便于单元测试。
enum PhotoInfoText {

    static func make(for photo: Photo) -> String {
        [
            photo.author,
            localized("detail.metaFormat", photo.resolutionText, photo.id),
            photo.url.absoluteString
        ].joined(separator: "\n")
    }
}
