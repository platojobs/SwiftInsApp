import Combine
import Foundation

@MainActor
protocol FollowedAuthorsStoring: AnyObject {

    var authors: [String] { get }

    var authorsPublisher: AnyPublisher<[String], Never> { get }

    func isFollowing(_ author: String) -> Bool

    func toggle(_ author: String)

    func unfollow(_ author: String)
}

/// 关注作者的本地存储：最近关注的排在前面，写入 Application Support 下的 JSON 文件。
@MainActor
final class FollowedAuthorsStore: FollowedAuthorsStoring {

    static let shared = FollowedAuthorsStore()

    private let subject: CurrentValueSubject<[String], Never>
    private let fileURL: URL
    private let writeQueue = DispatchQueue(
        label: "com.platojobs.SwiftInsApp.followedAuthors",
        qos: .utility
    )

    var authors: [String] { subject.value }

    var authorsPublisher: AnyPublisher<[String], Never> {
        subject.eraseToAnyPublisher()
    }

    init(fileURL: URL? = nil) {
        let resolvedURL = fileURL ?? Self.makeDefaultFileURL()
        self.fileURL = resolvedURL
        self.subject = CurrentValueSubject(Self.read(from: resolvedURL))
    }

    func isFollowing(_ author: String) -> Bool {
        authors.contains(author)
    }

    func toggle(_ author: String) {
        if isFollowing(author) {
            unfollow(author)
        } else {
            apply([author] + authors)
        }
    }

    func unfollow(_ author: String) {
        let remaining = authors.filter { $0 != author }
        guard remaining.count != authors.count else { return }
        apply(remaining)
    }

    // MARK: - Private

    private func apply(_ names: [String]) {
        subject.send(names)
        persist(names)
    }

    private func persist(_ names: [String]) {
        let url = fileURL
        writeQueue.async {
            do {
                try FileManager.default.createDirectory(
                    at: url.deletingLastPathComponent(),
                    withIntermediateDirectories: true
                )
                let data = try JSONEncoder().encode(names)
                try data.write(to: url, options: .atomic)
            } catch {
                print("[FollowedAuthorsStore] 保存关注的作者失败：\(error)")
            }
        }
    }

    private static func read(from url: URL) -> [String] {
        guard
            let data = try? Data(contentsOf: url),
            let names = try? JSONDecoder().decode([String].self, from: data)
        else {
            return []
        }
        return names
    }

    private static func makeDefaultFileURL() -> URL {
        let base = FileManager.default.urls(
            for: .applicationSupportDirectory,
            in: .userDomainMask
        )[0]
        return base
            .appendingPathComponent("SwiftInsApp", isDirectory: true)
            .appendingPathComponent("followedAuthors.json")
    }
}
