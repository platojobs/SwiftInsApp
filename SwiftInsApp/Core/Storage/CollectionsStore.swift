import Combine
import Foundation

/// 用户创建的收藏夹：把已保存的图片按主题归类。
struct PhotoCollection: Codable, Identifiable, Equatable {

    let id: String
    var name: String
    let createdAt: Date
    var photos: [Photo]
    /// 自定义封面图片；为空表示自动使用收藏夹里的第一张。
    /// 可选属性在解码时缺失即为 nil，旧版本写入的 JSON 无需迁移。
    var coverPhotoID: String? = nil

    /// 列表实际展示的封面：自定义封面不在收藏夹里（例如已被移出）时退回第一张。
    var coverPhoto: Photo? {
        guard let coverPhotoID else { return photos.first }
        return photos.first(where: { $0.id == coverPhotoID }) ?? photos.first
    }
}

@MainActor
protocol CollectionsStoring: AnyObject {

    var collections: [PhotoCollection] { get }

    var collectionsPublisher: AnyPublisher<[PhotoCollection], Never> { get }

    @discardableResult
    func create(name: String) -> PhotoCollection

    func rename(id: String, to name: String)

    func delete(id: String)

    func restore(_ collections: [PhotoCollection])

    func add(_ photo: Photo, to collectionID: String)

    func remove(photoID: String, from collectionID: String)

    func remove(photoIDs: Set<String>, from collectionID: String)

    func replacePhotos(_ photos: [Photo], in collectionID: String)

    /// 把图片移动到集合内的新位置，供拖动排序使用。
    func move(photoID: String, to index: Int, in collectionID: String)

    /// 把 sourceID 收藏夹的图片并入 targetID 收藏夹，并删除 sourceID 收藏夹。
    func merge(id sourceID: String, into targetID: String)

    /// 设置自定义封面；传入 nil 表示恢复「自动（第一张）」。
    func setCover(photoID: String?, in collectionID: String)

    func contains(photoID: String, in collectionID: String) -> Bool
}

/// 收藏夹的本地存储：新建的收藏夹排在最前，写入 Application Support 下的 JSON 文件。
/// 收藏夹与收藏相互独立：删除收藏夹不会取消收藏，取消收藏也不会删除收藏夹内的图片。
@MainActor
final class CollectionsStore: CollectionsStoring {

    static let shared = CollectionsStore()

    private let subject: CurrentValueSubject<[PhotoCollection], Never>
    private let fileURL: URL
    private let writeQueue = DispatchQueue(
        label: "com.platojobs.SwiftInsApp.collections",
        qos: .utility
    )

    var collections: [PhotoCollection] { subject.value }

    var collectionsPublisher: AnyPublisher<[PhotoCollection], Never> {
        subject.eraseToAnyPublisher()
    }

    init(fileURL: URL? = nil) {
        let resolvedURL = fileURL ?? Self.makeDefaultFileURL()
        self.fileURL = resolvedURL
        self.subject = CurrentValueSubject(Self.read(from: resolvedURL))
    }

    @discardableResult
    func create(name: String) -> PhotoCollection {
        let collection = PhotoCollection(
            id: UUID().uuidString,
            name: name.trimmingCharacters(in: .whitespacesAndNewlines),
            createdAt: Date(),
            photos: []
        )
        apply([collection] + collections)
        return collection
    }

    func rename(id: String, to name: String) {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        apply(collections.map { collection in
            guard collection.id == id else { return collection }
            var updated = collection
            updated.name = trimmed
            return updated
        })
    }

    func delete(id: String) {
        apply(collections.filter { $0.id != id })
    }

    /// 用删除前的快照整体恢复收藏夹，供「撤销」使用。
    func restore(_ collections: [PhotoCollection]) {
        apply(collections)
    }

    func add(_ photo: Photo, to collectionID: String) {
        guard let index = collections.firstIndex(where: { $0.id == collectionID }) else { return }
        guard !collections[index].photos.contains(where: { $0.id == photo.id }) else { return }

        var updated = collections
        updated[index].photos.append(photo)
        apply(updated)
    }

    func remove(photoID: String, from collectionID: String) {
        guard let index = collections.firstIndex(where: { $0.id == collectionID }) else { return }
        guard collections[index].photos.contains(where: { $0.id == photoID }) else { return }

        var updated = collections
        updated[index].photos.removeAll { $0.id == photoID }
        apply(updated)
    }

    func remove(photoIDs: Set<String>, from collectionID: String) {
        guard !photoIDs.isEmpty else { return }
        guard let index = collections.firstIndex(where: { $0.id == collectionID }) else { return }

        let remaining = collections[index].photos.filter { !photoIDs.contains($0.id) }
        guard remaining.count != collections[index].photos.count else { return }

        var updated = collections
        updated[index].photos = remaining
        apply(updated)
    }

    /// 用移除前的快照整体恢复收藏夹内的图片，供「撤销」使用。
    func replacePhotos(_ photos: [Photo], in collectionID: String) {
        guard let index = collections.firstIndex(where: { $0.id == collectionID }) else { return }

        var updated = collections
        updated[index].photos = photos
        apply(updated)
    }

    /// 把图片移动到集合内的新位置：先取出再按目标下标插回，下标超出范围时收敛到末尾。
    func move(photoID: String, to index: Int, in collectionID: String) {
        guard let collectionIndex = collections.firstIndex(where: { $0.id == collectionID }) else {
            return
        }

        var photos = collections[collectionIndex].photos
        guard let from = photos.firstIndex(where: { $0.id == photoID }) else { return }

        let target = min(max(index, 0), photos.count - 1)
        guard from != target else { return }

        let photo = photos.remove(at: from)
        photos.insert(photo, at: target)

        var updated = collections
        updated[collectionIndex].photos = photos
        apply(updated)
    }

    /// 把 sourceID 收藏夹的图片并入 targetID 收藏夹（去重后追加），并删除 sourceID 收藏夹。
    func merge(id sourceID: String, into targetID: String) {
        guard sourceID != targetID else { return }
        guard
            let source = collections.first(where: { $0.id == sourceID }),
            let targetIndex = collections.firstIndex(where: { $0.id == targetID })
        else {
            return
        }

        var updated = collections
        let existingIDs = Set(updated[targetIndex].photos.map(\.id))
        updated[targetIndex].photos += source.photos.filter { !existingIDs.contains($0.id) }
        updated.removeAll { $0.id == sourceID }
        apply(updated)
    }

    /// 设置自定义封面：只接受收藏夹里已有的图片，传 nil 则清除自定义封面。
    func setCover(photoID: String?, in collectionID: String) {
        guard let index = collections.firstIndex(where: { $0.id == collectionID }) else { return }

        if let photoID, !collections[index].photos.contains(where: { $0.id == photoID }) {
            return
        }
        guard collections[index].coverPhotoID != photoID else { return }

        var updated = collections
        updated[index].coverPhotoID = photoID
        apply(updated)
    }

    func contains(photoID: String, in collectionID: String) -> Bool {
        collections
            .first(where: { $0.id == collectionID })?
            .photos
            .contains(where: { $0.id == photoID }) ?? false
    }

    // MARK: - Private

    private func apply(_ collections: [PhotoCollection]) {
        subject.send(collections)
        persist(collections)
    }

    private func persist(_ collections: [PhotoCollection]) {
        let url = fileURL
        writeQueue.async {
            do {
                try FileManager.default.createDirectory(
                    at: url.deletingLastPathComponent(),
                    withIntermediateDirectories: true
                )
                let data = try JSONEncoder().encode(collections)
                try data.write(to: url, options: .atomic)
            } catch {
                print("[CollectionsStore] 保存收藏夹失败：\(error)")
            }
        }
    }

    private static func read(from url: URL) -> [PhotoCollection] {
        guard
            let data = try? Data(contentsOf: url),
            let collections = try? JSONDecoder().decode([PhotoCollection].self, from: data)
        else {
            return []
        }
        return collections
    }

    private static func makeDefaultFileURL() -> URL {
        let base = FileManager.default.urls(
            for: .applicationSupportDirectory,
            in: .userDomainMask
        )[0]
        return base
            .appendingPathComponent("SwiftInsApp", isDirectory: true)
            .appendingPathComponent("collections.json")
    }
}
