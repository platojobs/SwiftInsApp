import Combine
import UIKit
import UserNotifications

final class SceneDelegate: UIResponder, UIWindowSceneDelegate {

    var window: UIWindow?

    private var cancellables = Set<AnyCancellable>()
    /// 通知代理需要强引用，否则点按提醒时收不到回调。
    private let notificationDelegate = AppNotificationDelegate()

    func scene(
        _ scene: UIScene,
        willConnectTo session: UISceneSession,
        options connectionOptions: UIScene.ConnectionOptions
    ) {
        guard let windowScene = scene as? UIWindowScene else { return }

        let window = UIWindow(windowScene: windowScene)
        window.rootViewController = MainTabBarController()
        window.makeKeyAndVisible()
        self.window = window

        AppAppearanceStore.apply()

        // 点按每日精选提醒时回到今日精选，前台收到提醒也展示横幅。
        UNUserNotificationCenter.current().delegate = notificationDelegate

        // 开启「自动缓存新收藏」后，新收藏的图片会立刻落到本机缓存，断网也能看。
        FavoritesStore.shared.onPhotoFavorited = { photo in
            OfflinePrefetcher.shared.cacheAutomatically(photo: photo)
        }

        // 隐私锁状态变化时同步锁屏：锁定盖住当前界面，解锁后自动收起。
        AppLockManager.shared.$isLocked
            .receive(on: RunLoop.main)
            .sink { [weak self] _ in
                self?.updateLockScreen()
            }
            .store(in: &cancellables)

        // 切换界面语言后重建根界面，让所有文案立即以新语言呈现。
        LanguageStore.shared.$selection
            .dropFirst()
            .receive(on: RunLoop.main)
            .sink { [weak self] _ in
                self?.rebuildRoot()
            }
            .store(in: &cancellables)
    }

    /// 重建标签页并停留在当前标签；收藏、收藏夹等数据都来自本地单例，不受影响。
    private func rebuildRoot() {
        guard let window else { return }
        let selectedTab = (window.rootViewController as? UITabBarController)?.selectedIndex ?? 0

        let root = MainTabBarController()
        root.loadViewIfNeeded()
        root.selectedIndex = selectedTab

        UIView.transition(with: window, duration: 0.25, options: .transitionCrossDissolve) {
            window.rootViewController = root
        }
    }

    /// 进入后台时上锁，下次回到 App 需要验证。
    func sceneDidEnterBackground(_ scene: UIScene) {
        AppLockManager.shared.lockIfNeeded()
    }

    private func updateLockScreen() {
        guard let root = window?.rootViewController else { return }

        let manager = AppLockManager.shared
        let presenter = topPresentable(from: root)

        if manager.isLocked {
            guard presenter.presentedViewController == nil else { return }
            let lock = AppLockViewController(manager: manager)
            lock.modalPresentationStyle = .fullScreen
            presenter.present(lock, animated: false)
        } else if presenter.presentedViewController is AppLockViewController {
            presenter.dismiss(animated: false)
        }
    }

    /// 从根控制器往下找最上层的可展示控制器，锁屏自身不计入。
    private func topPresentable(from controller: UIViewController) -> UIViewController {
        guard
            let presented = controller.presentedViewController,
            !(presented is AppLockViewController)
        else {
            return controller
        }
        return topPresentable(from: presented)
    }
}
