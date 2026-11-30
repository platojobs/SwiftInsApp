import Foundation

struct Photo: Codable, Hashable, Identifiable {
    let id: String
    let author: String
    let width: Int
    let height: Int
    let url: URL
    let downloadUrl: URL
}

extension Photo {

    /// 列表缩略图，固定裁切尺寸，减少流量。
    var thumbnailURL: URL? {
        URL(string: "https://picsum.photos/id/\(id)/400/400")
    }

    /// 详情预览图。
    var previewURL: URL? {
        URL(string: "https://picsum.photos/id/\(id)/1200/800")
    }

    var resolutionText: String {
        "\(width) × \(height)"
    }
}
