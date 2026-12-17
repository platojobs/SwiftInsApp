import UIKit

final class SceneDelegate: UIResponder, UIWindowSceneDelegate {

    var window: UIWindow?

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

        // 开启「自动缓存新收藏」后，新收藏的图片会立刻落到本机缓存，断网也能看。
        FavoritesStore.shared.onPhotoFavorited = { photo in
            OfflinePrefetcher.shared.cacheAutomatically(photo: photo)
        }
    }
}
