import Combine
import Foundation

@MainActor
protocol FavoritesStoring: AnyObject {

    var favorites: [Photo] { get }

    var favoritesPublisher: AnyPublisher<[Photo], Never> { get }

    func isFavorite(_ photoID: String) -> Bool

    func toggle(_ photo: Photo)

    func remove(_ photoID: String)

    func remove(ids: Set<String>)

    func restore(_ photos: [Photo])
}

/// 收藏的本地存储：内存中维护一份有序列表，写入 Application Support 下的 JSON 文件。
/// 收藏顺序为最近一次收藏在前，App 重启后通过文件恢复。
@MainActor
final class FavoritesStore: FavoritesStoring {

    static let shared = FavoritesStore()

    private let subject: CurrentValueSubject<[Photo], Never>
    private let fileURL: URL
    private let writeQueue = DispatchQueue(
        label: "com.platojobs.SwiftInsApp.favorites",
        qos: .utility
    )

    private(set) var favoriteIDs: Set<String> = []

    /// 新收藏成功后的回调，供离线缓存等能力挂钩；取消收藏不会触发。
    var onPhotoFavorited: ((Photo) -> Void)?

    var favorites: [Photo] { subject.value }

    var favoritesPublisher: AnyPublisher<[Photo], Never> {
        subject.eraseToAnyPublisher()
    }

    init(fileURL: URL? = nil) {
        let resolvedURL = fileURL ?? Self.makeDefaultFileURL()
        self.fileURL = resolvedURL

        let stored = Self.read(from: resolvedURL)
        self.subject = CurrentValueSubject(stored)
        self.favoriteIDs = Set(stored.map(\.id))
    }

    func isFavorite(_ photoID: String) -> Bool {
        favoriteIDs.contains(photoID)
    }

    func toggle(_ photo: Photo) {
        if favoriteIDs.contains(photo.id) {
            apply(favorites.filter { $0.id != photo.id })
        } else {
            apply([photo] + favorites)
            onPhotoFavorited?(photo)
        }
    }

    func remove(_ photoID: String) {
        guard favoriteIDs.contains(photoID) else { return }
        apply(favorites.filter { $0.id != photoID })
    }

    func remove(ids: Set<String>) {
        let remaining = favorites.filter { !ids.contains($0.id) }
        guard remaining.count != favorites.count else { return }
        apply(remaining)
    }

    /// 用删除前的快照整体恢复，供「撤销」使用。
    func restore(_ photos: [Photo]) {
        apply(photos)
    }

    // MARK: - Private

    private func apply(_ photos: [Photo]) {
        favoriteIDs = Set(photos.map(\.id))
        subject.send(photos)
        persist(photos)
    }

    private func persist(_ photos: [Photo]) {
        let url = fileURL
        writeQueue.async {
            do {
                try FileManager.default.createDirectory(
                    at: url.deletingLastPathComponent(),
                    withIntermediateDirectories: true
                )
                let data = try JSONEncoder().encode(photos)
                try data.write(to: url, options: .atomic)
            } catch {
                print("[FavoritesStore] 保存收藏失败：\(error)")
            }
        }
    }

    private static func read(from url: URL) -> [Photo] {
        guard
            let data = try? Data(contentsOf: url),
            let photos = try? JSONDecoder().decode([Photo].self, from: data)
        else {
            return []
        }
        return photos
    }

    private static func makeDefaultFileURL() -> URL {
        let base = FileManager.default.urls(
            for: .applicationSupportDirectory,
            in: .userDomainMask
        )[0]
        return base
            .appendingPathComponent("SwiftInsApp", isDirectory: true)
            .appendingPathComponent("favorites.json")
    }
}
