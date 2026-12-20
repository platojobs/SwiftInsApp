import Combine
import SnapKit
import UIKit

final class MainTabBarController: UITabBarController {

    private let favoritesStore: any FavoritesStoring
    private let connectivity: ConnectivityStore
    private let offlineBanner = OfflineBannerView()
    private var offlineBannerBottomConstraint: Constraint?
    private weak var favoritesNavigationController: UINavigationController?
    private var cancellables = Set<AnyCancellable>()

    init(
        favoritesStore: any FavoritesStoring = FavoritesStore.shared,
        connectivity: ConnectivityStore? = nil
    ) {
        self.favoritesStore = favoritesStore
        // 默认值在 init 内解析，避免在非隔离的默认参数里访问 MainActor 单例。
        self.connectivity = connectivity ?? .shared
        super.init(nibName: nil, bundle: nil)
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        configureAppearance()
        setupOfflineBanner()
        viewControllers = [
            makePhotosTab(),
            makeSearchTab(),
            makeFavoritesTab(),
            makeHistoryTab(),
            makeAboutTab()
        ]
        selectedIndex = 0
        bindFavoritesBadge()
        bindConnectivity()
        bindDailyPicksRequests()
    }

    private func makePhotosTab() -> UIViewController {
        let navigationController = UINavigationController(
            rootViewController: PhotoListViewController(
                favoritesStore: favoritesStore,
                connectivity: connectivity
            )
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

    /// 断网提示条固定在标签栏上方，切换标签时也一直可见。
    private func setupOfflineBanner() {
        offlineBanner.isHidden = true
        view.addSubview(offlineBanner)
        offlineBanner.snp.makeConstraints { make in
            make.leading.trailing.equalToSuperview().inset(AppTheme.Metrics.screenPadding)
            // 标签栏高度要到布局阶段才确定，这里先占位，在 viewDidLayoutSubviews 里校正。
            offlineBannerBottomConstraint = make.bottom.equalToSuperview().constraint
        }
    }

    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()

        let offset = -(tabBar.frame.height + 10)
        guard offlineBannerBottomConstraint?.layoutConstraints.first?.constant != offset else { return }
        offlineBannerBottomConstraint?.update(offset: offset)
    }

    private func bindConnectivity() {
        connectivity.$isOffline
            .receive(on: RunLoop.main)
            .sink { [weak self] isOffline in
                self?.offlineBanner.isHidden = !isOffline
            }
            .store(in: &cancellables)
    }

    /// 点按每日精选提醒后回到图库并弹出今日精选；冷启动的请求在这里补齐。
    private func bindDailyPicksRequests() {
        NotificationCenter.default.publisher(for: DailyPicksLauncher.requestNotification)
            .receive(on: RunLoop.main)
            .sink { [weak self] _ in
                self?.openDailyPicksIfNeeded()
            }
            .store(in: &cancellables)

        openDailyPicksIfNeeded()
    }

    private func openDailyPicksIfNeeded() {
        guard DailyPicksLauncher.shared.consume() else { return }
        selectedIndex = 0

        guard let navigation = viewControllers?.first as? UINavigationController else { return }
        navigation.popToRootViewController(animated: false)
        (navigation.viewControllers.first as? PhotoListViewController)?.presentDailyPicks()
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
