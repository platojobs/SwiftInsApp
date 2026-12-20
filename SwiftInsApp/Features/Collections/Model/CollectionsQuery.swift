import Combine
import Foundation

/// 收藏夹列表的排序方式。
enum CollectionsSortOrder: String, CaseIterable {

    /// 按创建时间，最近创建的排在最前（即存储中的原始顺序）。
    case recent

    /// 按名称升序，忽略大小写；同名时保持创建时间顺序。
    case name

    /// 按收藏夹内的图片数从多到少，数量相同时保持创建时间顺序。
    case photos

    var titleKey: String {
        switch self {
        case .recent:
            return "collections.listSort.recent"
        case .name:
            return "collections.listSort.name"
        case .photos:
            return "collections.listSort.photos"
        }
    }
}

/// 收藏夹列表的搜索与排序规则，抽成纯函数便于单元测试。
enum CollectionsQuery {

    /// 按收藏夹名称过滤，关键字为空时原样返回。
    static func filter(_ collections: [PhotoCollection], keyword: String) -> [PhotoCollection] {
        let trimmed = keyword.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return collections }

        return collections.filter { $0.name.localizedCaseInsensitiveContains(trimmed) }
    }

    /// 排序：名称或图片数相同时按原始顺序兜底，保证结果稳定。
    static func sort(
        _ collections: [PhotoCollection],
        by order: CollectionsSortOrder
    ) -> [PhotoCollection] {
        guard order != .recent else { return collections }

        return collections.enumerated()
            .sorted { lhs, rhs in
                switch order {
                case .name:
                    let result = lhs.element.name
                        .localizedCaseInsensitiveCompare(rhs.element.name)
                    if result == .orderedSame {
                        return lhs.offset < rhs.offset
                    }
                    return result == .orderedAscending
                case .photos:
                    if lhs.element.photos.count != rhs.element.photos.count {
                        return lhs.element.photos.count > rhs.element.photos.count
                    }
                    return lhs.offset < rhs.offset
                case .recent:
                    return lhs.offset < rhs.offset
                }
            }
            .map(\.element)
    }
}

/// 收藏夹列表排序的本地偏好：写入 UserDefaults，重启后保持。
@MainActor
final class CollectionsSortStore {

    static let shared = CollectionsSortStore()

    private static let key = "collections.listSort.order"

    private let defaults: UserDefaults
    private let subject: CurrentValueSubject<CollectionsSortOrder, Never>

    var order: CollectionsSortOrder { subject.value }

    var orderPublisher: AnyPublisher<CollectionsSortOrder, Never> {
        subject.eraseToAnyPublisher()
    }

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        let stored = defaults.string(forKey: Self.key) ?? ""
        self.subject = CurrentValueSubject(CollectionsSortOrder(rawValue: stored) ?? .recent)
    }

    func set(_ order: CollectionsSortOrder) {
        guard order != subject.value else { return }
        subject.send(order)
        defaults.set(order.rawValue, forKey: Self.key)
    }
}
