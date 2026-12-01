import Combine
import Foundation

@MainActor
protocol SearchHistoryStoring: AnyObject {

    var history: [String] { get }

    var historyPublisher: AnyPublisher<[String], Never> { get }

    func record(_ keyword: String)

    func remove(_ keyword: String)

    func clear()
}

/// 搜索历史的本地存储：最近的记录排在最前，去重后写入 UserDefaults。
@MainActor
final class SearchHistoryStore: SearchHistoryStoring {

    static let shared = SearchHistoryStore()

    private enum Keys {
        static let history = "com.platojobs.SwiftInsApp.searchHistory"
    }

    private let defaults: UserDefaults
    private let maxCount: Int
    private let subject: CurrentValueSubject<[String], Never>

    var history: [String] { subject.value }

    var historyPublisher: AnyPublisher<[String], Never> {
        subject.eraseToAnyPublisher()
    }

    init(defaults: UserDefaults = .standard, maxCount: Int = 8) {
        self.defaults = defaults
        self.maxCount = max(maxCount, 1)
        self.subject = CurrentValueSubject(defaults.stringArray(forKey: Keys.history) ?? [])
    }

    func record(_ keyword: String) {
        let trimmed = keyword.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }

        var updated = history.filter { $0.caseInsensitiveCompare(trimmed) != .orderedSame }
        updated.insert(trimmed, at: 0)
        apply(Array(updated.prefix(maxCount)))
    }

    func remove(_ keyword: String) {
        apply(history.filter { $0 != keyword })
    }

    func clear() {
        apply([])
    }

    private func apply(_ items: [String]) {
        subject.send(items)
        defaults.set(items, forKey: Keys.history)
    }
}
