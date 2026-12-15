import Foundation

/// 从图片目录聚合出的作者概览，用于搜索页的「热门作者」入口。
struct PhotoAuthorSummary {

    let name: String
    let photoCount: Int
    let coverPhoto: Photo
}
