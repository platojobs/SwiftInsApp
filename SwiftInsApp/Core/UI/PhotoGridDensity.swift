import Combine
import UIKit

/// 网格密度：控制图片网格每行展示的列数。
enum PhotoGridDensity: Int, CaseIterable {
    case two = 2
    case three = 3

    var columns: Int { rawValue }

    var titleKey: String {
        switch self {
        case .two:
            return "grid.density.two"
        case .three:
            return "grid.density.three"
        }
    }
}

/// 网格密度的本地偏好：写入 UserDefaults，重启后保持。
@MainActor
final class GridDensityStore {

    static let shared = GridDensityStore()

    private static let key = "gridDensity.columns"

    private let defaults: UserDefaults
    private let subject: CurrentValueSubject<PhotoGridDensity, Never>

    var density: PhotoGridDensity { subject.value }

    var densityPublisher: AnyPublisher<PhotoGridDensity, Never> {
        subject.eraseToAnyPublisher()
    }

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        let stored = defaults.integer(forKey: Self.key)
        self.subject = CurrentValueSubject(PhotoGridDensity(rawValue: stored) ?? .two)
    }

    func set(_ density: PhotoGridDensity) {
        guard density != subject.value else { return }
        subject.send(density)
        defaults.set(density.rawValue, forKey: Self.key)
    }
}

/// 导航栏「网格显示」菜单按钮：切换密度并同步菜单勾选状态。
@MainActor
final class GridDensityMenuController {

    let item: UIBarButtonItem

    private let store: GridDensityStore
    private var cancellables = Set<AnyCancellable>()

    init(
        store: GridDensityStore = .shared,
        onChange: @escaping (PhotoGridDensity) -> Void
    ) {
        self.store = store
        self.item = UIBarButtonItem(
            image: UIImage(systemName: "square.grid.2x2"),
            style: .plain,
            target: nil,
            action: nil
        )
        item.accessibilityIdentifier = "gridDensity"
        item.accessibilityLabel = localized("grid.density.title")
        rebuildMenu()

        store.densityPublisher
            .receive(on: RunLoop.main)
            .sink { [weak self] density in
                self?.rebuildMenu()
                onChange(density)
            }
            .store(in: &cancellables)
    }

    private func rebuildMenu() {
        item.menu = UIMenu(
            title: localized("grid.density.title"),
            children: PhotoGridDensity.allCases.map { density in
                UIAction(
                    title: localized(density.titleKey),
                    state: density == store.density ? .on : .off
                ) { [weak self] _ in
                    self?.store.set(density)
                }
            }
        )
    }
}
