import Foundation

/// 「自动缓存新收藏」偏好：开启后新收藏的图片会立刻写入本机缓存，断网也能看。
/// 默认关闭，选择写入 UserDefaults 并在重启后保留。
@MainActor
enum OfflineCacheSettings {

    private static let key = "offline.autoCacheFavorites"

    static var isAutoCacheEnabled: Bool {
        get { UserDefaults.standard.bool(forKey: key) }
        set { UserDefaults.standard.set(newValue, forKey: key) }
    }
}
