import UIKit

final class MainTabBarController: UITabBarController {

    override func viewDidLoad() {
        super.viewDidLoad()
        configureAppearance()
        viewControllers = [makePhotosTab(), makeAboutTab()]
        selectedIndex = 0
    }

    private func makePhotosTab() -> UIViewController {
        let navigationController = UINavigationController(rootViewController: PhotoListViewController())
        navigationController.navigationBar.prefersLargeTitles = true
        navigationController.tabBarItem = UITabBarItem(
            title: "图库",
            image: UIImage(systemName: "photo.on.rectangle"),
            selectedImage: UIImage(systemName: "photo.on.rectangle.fill")
        )
        return navigationController
    }

    private func makeAboutTab() -> UIViewController {
        let navigationController = UINavigationController(rootViewController: AboutViewController())
        navigationController.navigationBar.prefersLargeTitles = true
        navigationController.tabBarItem = UITabBarItem(
            title: "关于",
            image: UIImage(systemName: "info.circle"),
            selectedImage: UIImage(systemName: "info.circle.fill")
        )
        return navigationController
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
