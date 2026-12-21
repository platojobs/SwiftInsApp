import UIKit

@main
final class AppDelegate: UIResponder, UIApplicationDelegate {

    func application(
        _ application: UIApplication,
        didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]? = nil
    ) -> Bool {
        // UI 测试默认从干净的数据与偏好开始，避免上一条用例的残留影响结果。
        AppDataEnvironment.resetUITestDataIfNeeded()
        return true
    }

    /// 仅在全屏查看器展示期间允许横屏，其余界面固定竖屏。
    func application(
        _ application: UIApplication,
        supportedInterfaceOrientationsFor window: UIWindow?
    ) -> UIInterfaceOrientationMask {
        AppOrientation.supported
    }
}
