import Combine
import UIKit

final class MainTabBarController: UITabBarController {

    private let favoritesStore: any FavoritesStoring
    private weak var favoritesNavigationController: UINavigationController?
    private var cancellables = Set<AnyCancellable>()

    init(favoritesStore: any FavoritesStoring = FavoritesStore.shared) {
        self.favoritesStore = favoritesStore
        super.init(nibName: nil, bundle: nil)
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        configureAppearance()
        viewControllers = [
            makePhotosTab(),
            makeSearchTab(),
            makeFavoritesTab(),
            makeHistoryTab(),
            makeAboutTab()
        ]
        selectedIndex = 0
        bindFavoritesBadge()
    }

    private func makePhotosTab() -> UIViewController {
        let navigationController = UINavigationController(
            rootViewController: PhotoListViewController(favoritesStore: favoritesStore)
        )
        navigationController.navigationBar.prefersLargeTitles = true
        navigationController.tabBarItem = UITabBarItem(
            title: localized("tab.gallery"),
            image: UIImage(systemName: "photo.on.rectangle"),
            selectedImage: UIImage(systemName: "photo.on.rectangle.fill")
        )
        return navigationController
    }

    private func makeSearchTab() -> UIViewController {
        let navigationController = UINavigationController(
            rootViewController: PhotoSearchViewController(favoritesStore: favoritesStore)
        )
        navigationController.navigationBar.prefersLargeTitles = true
        navigationController.tabBarItem = UITabBarItem(
            title: localized("tab.search"),
            image: UIImage(systemName: "magnifyingglass"),
            selectedImage: nil
        )
        return navigationController
    }

    private func makeFavoritesTab() -> UIViewController {
        let navigationController = UINavigationController(
            rootViewController: FavoritesViewController(store: favoritesStore)
        )
        navigationController.navigationBar.prefersLargeTitles = true
        navigationController.tabBarItem = UITabBarItem(
            title: localized("tab.favorites"),
            image: UIImage(systemName: "heart"),
            selectedImage: UIImage(systemName: "heart.fill")
        )
        favoritesNavigationController = navigationController
        return navigationController
    }

    private func makeHistoryTab() -> UIViewController {
        let navigationController = UINavigationController(
            rootViewController: BrowsingHistoryViewController()
        )
        navigationController.navigationBar.prefersLargeTitles = true
        navigationController.tabBarItem = UITabBarItem(
            title: localized("tab.history"),
            image: UIImage(systemName: "clock"),
            selectedImage: UIImage(systemName: "clock.fill")
        )
        return navigationController
    }

    private func makeAboutTab() -> UIViewController {
        let navigationController = UINavigationController(rootViewController: AboutViewController())
        navigationController.navigationBar.prefersLargeTitles = true
        navigationController.tabBarItem = UITabBarItem(
            title: localized("tab.about"),
            image: UIImage(systemName: "info.circle"),
            selectedImage: UIImage(systemName: "info.circle.fill")
        )
        return navigationController
    }

    private func bindFavoritesBadge() {
        favoritesStore.favoritesPublisher
            .receive(on: RunLoop.main)
            .sink { [weak self] photos in
                self?.updateFavoritesBadge(count: photos.count)
            }
            .store(in: &cancellables)

        updateFavoritesBadge(count: favoritesStore.favorites.count)
    }

    private func updateFavoritesBadge(count: Int) {
        favoritesNavigationController?.tabBarItem.badgeValue = count > 0 ? "\(count)" : nil
    }

    private func configureAppearance() {
        view.backgroundColor = AppTheme.background

        let appearance = UITabBarAppearance()
        appearance.configureWithDefaultBackground()
        tabBar.standardAppearance = appearance
        tabBar.scrollEdgeAppearance = appearance
        tabBar.tintColor = AppTheme.accent
    }
}
