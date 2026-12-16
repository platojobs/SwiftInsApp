import Combine
import Foundation

/// 单条浏览记录：图片与浏览时间，浏览时间用于在历史页按日期分组。
struct BrowsingHistoryEntry: Codable, Hashable {
    let photo: Photo
    let viewedAt: Date
}

@MainActor
protocol BrowsingHistoryStoring: AnyObject {

    var entries: [BrowsingHistoryEntry] { get }

    var entriesPublisher: AnyPublisher<[BrowsingHistoryEntry], Never> { get }

    func record(_ photo: Photo)

    func remove(_ photoID: String)

    func remove(ids: Set<String>)

    func clear()

    func restore(_ entries: [BrowsingHistoryEntry])
}

/// 浏览历史的本地存储：最近查看的图片排在最前，去重后写入 Application Support 下的 JSON 文件。
@MainActor
final class BrowsingHistoryStore: BrowsingHistoryStoring {

    static let shared = BrowsingHistoryStore()

    private let subject: CurrentValueSubject<[BrowsingHistoryEntry], Never>
    private let fileURL: URL
    private let maxCount: Int
    private let writeQueue = DispatchQueue(
        label: "com.platojobs.SwiftInsApp.browsingHistory",
        qos: .utility
    )

    var entries: [BrowsingHistoryEntry] { subject.value }

    var entriesPublisher: AnyPublisher<[BrowsingHistoryEntry], Never> {
        subject.eraseToAnyPublisher()
    }

    init(fileURL: URL? = nil, maxCount: Int = 60) {
        let resolvedURL = fileURL ?? Self.makeDefaultFileURL()
        self.fileURL = resolvedURL
        self.maxCount = max(maxCount, 1)
        self.subject = CurrentValueSubject(Self.read(from: resolvedURL))
    }

    func record(_ photo: Photo) {
        var updated = entries.filter { $0.photo.id != photo.id }
        updated.insert(BrowsingHistoryEntry(photo: photo, viewedAt: Date()), at: 0)
        apply(Array(updated.prefix(maxCount)))
    }

    func remove(_ photoID: String) {
        guard entries.contains(where: { $0.photo.id == photoID }) else { return }
        apply(entries.filter { $0.photo.id != photoID })
    }

    func remove(ids: Set<String>) {
        let remaining = entries.filter { !ids.contains($0.photo.id) }
        guard remaining.count != entries.count else { return }
        apply(remaining)
    }

    func clear() {
        apply([])
    }

    /// 用删除前的快照整体恢复，供「撤销」使用。
    func restore(_ entries: [BrowsingHistoryEntry]) {
        apply(Array(entries.prefix(maxCount)))
    }

    // MARK: - Private

    private func apply(_ items: [BrowsingHistoryEntry]) {
        subject.send(items)
        persist(items)
    }

    private func persist(_ entries: [BrowsingHistoryEntry]) {
        let url = fileURL
        writeQueue.async {
            do {
                try FileManager.default.createDirectory(
                    at: url.deletingLastPathComponent(),
                    withIntermediateDirectories: true
                )
                let data = try JSONEncoder().encode(entries)
                try data.write(to: url, options: .atomic)
            } catch {
                print("[BrowsingHistoryStore] 保存浏览历史失败：\(error)")
            }
        }
    }

    /// 优先读取带时间的记录；旧版本仅存图片数组，按文件修改时间补齐浏览时间。
    private static func read(from url: URL) -> [BrowsingHistoryEntry] {
        guard let data = try? Data(contentsOf: url) else { return [] }

        if let entries = try? JSONDecoder().decode([BrowsingHistoryEntry].self, from: data) {
            return entries
        }

        guard let photos = try? JSONDecoder().decode([Photo].self, from: data) else {
            return []
        }

        let modifiedAt = (try? FileManager.default.attributesOfItem(atPath: url.path)[.modificationDate]) as? Date
        let migratedAt = modifiedAt ?? Date()
        return photos.map { BrowsingHistoryEntry(photo: $0, viewedAt: migratedAt) }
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
