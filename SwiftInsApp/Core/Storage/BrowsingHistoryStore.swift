import Combine
import Foundation

@MainActor
protocol BrowsingHistoryStoring: AnyObject {

    var photos: [Photo] { get }

    var photosPublisher: AnyPublisher<[Photo], Never> { get }

    func record(_ photo: Photo)

    func remove(_ photoID: String)

    func clear()
}

/// 浏览历史的本地存储：最近查看的图片排在最前，去重后写入 Application Support 下的 JSON 文件。
@MainActor
final class BrowsingHistoryStore: BrowsingHistoryStoring {

    static let shared = BrowsingHistoryStore()

    private let subject: CurrentValueSubject<[Photo], Never>
    private let fileURL: URL
    private let maxCount: Int
    private let writeQueue = DispatchQueue(
        label: "com.platojobs.SwiftInsApp.browsingHistory",
        qos: .utility
    )

    var photos: [Photo] { subject.value }

    var photosPublisher: AnyPublisher<[Photo], Never> {
        subject.eraseToAnyPublisher()
    }

    init(fileURL: URL? = nil, maxCount: Int = 60) {
        let resolvedURL = fileURL ?? Self.makeDefaultFileURL()
        self.fileURL = resolvedURL
        self.maxCount = max(maxCount, 1)
        self.subject = CurrentValueSubject(Self.read(from: resolvedURL))
    }

    func record(_ photo: Photo) {
        var updated = photos.filter { $0.id != photo.id }
        updated.insert(photo, at: 0)
        apply(Array(updated.prefix(maxCount)))
    }

    func remove(_ photoID: String) {
        guard photos.contains(where: { $0.id == photoID }) else { return }
        apply(photos.filter { $0.id != photoID })
    }

    func clear() {
        apply([])
    }

    // MARK: - Private

    private func apply(_ items: [Photo]) {
        subject.send(items)
        persist(items)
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
                print("[BrowsingHistoryStore] 保存浏览历史失败：\(error)")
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
            .appendingPathComponent("browsing-history.json")
    }
}
