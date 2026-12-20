import Foundation

/// 相似图片推荐：按比例、尺寸与作者从图片目录里挑出与当前图片相近的作品。
///
/// 只看图片元数据、不下载图片，因此结果确定、可单测；评分相同时按图片 ID 排序，避免每次刷新顺序变化。
enum SimilarPhotoRecommender {

    /// 宽高比的相对差异不超过 5% 视为同比例。
    static let sameRatioTolerance = 0.05
    /// 宽高比的相对差异不超过 20% 视为比例接近。
    static let closeRatioTolerance = 0.2

    static func recommend(for photo: Photo, from candidates: [Photo], limit: Int = 12) -> [Photo] {
        guard limit > 0 else { return [] }

        return candidates
            .filter { $0.id != photo.id }
            .map { candidate in (candidate: candidate, score: score(photo, candidate)) }
            .sorted { lhs, rhs in
                guard lhs.score == rhs.score else { return lhs.score > rhs.score }
                return lhs.candidate.id < rhs.candidate.id
            }
            .prefix(limit)
            .map(\.candidate)
    }

    /// 相似度评分：同比例最重要，其次同作者，最后是尺寸接近程度。
    static func score(_ photo: Photo, _ candidate: Photo) -> Int {
        var score = 0

        let ratioDelta = ratioDifference(photo, candidate)
        if ratioDelta <= sameRatioTolerance {
            score += 6
        } else if ratioDelta <= closeRatioTolerance {
            score += 3
        } else if ratioDelta <= 0.5 {
            score += 1
        }

        if photo.author == candidate.author {
            score += 2
        }

        if sizeDifference(photo, candidate) <= 0.25 {
            score += 1
        }

        return score
    }

    /// 宽高比的相对差异，0 表示比例完全一致。
    static func ratioDifference(_ photo: Photo, _ candidate: Photo) -> Double {
        let ratio = aspectRatio(photo)
        let other = aspectRatio(candidate)
        return abs(ratio - other) / max(ratio, other)
    }

    /// 长边尺寸的相对差异，用于判断两张图是否属于相近的清晰度档位。
    static func sizeDifference(_ photo: Photo, _ candidate: Photo) -> Double {
        let first = Double(photo.longestSide)
        let second = Double(candidate.longestSide)
        return abs(first - second) / max(first, second)
    }

    private static func aspectRatio(_ photo: Photo) -> Double {
        Double(photo.width) / Double(max(photo.height, 1))
    }
}
