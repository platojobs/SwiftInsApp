import Foundation

/// 「随机一张」的取图规则：从候选池里随机挑一张，且连续两次不挑到同一张。
enum SurprisePicker {

    /// 随机选一张：候选池只有一张时仍然返回它，池为空返回 nil。
    /// 排除上次挑中的图片后池为空时退回整个候选池，避免重复点击后没有反应。
    static func pick<G: RandomNumberGenerator>(
        from photos: [Photo],
        excluding lastID: String?,
        using generator: inout G
    ) -> Photo? {
        guard !photos.isEmpty else { return nil }

        let remaining = lastID.map { id in photos.filter { $0.id != id } } ?? photos
        let candidates = remaining.isEmpty ? photos : remaining
        return candidates.randomElement(using: &generator)
    }

    static func pick(from photos: [Photo], excluding lastID: String?) -> Photo? {
        var generator = SystemRandomNumberGenerator()
        return pick(from: photos, excluding: lastID, using: &generator)
    }
}
