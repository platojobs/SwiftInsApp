import UIKit

/// 界面方向的统一开关：默认只允许竖屏，仅在全屏查看器展示期间放开横屏。
enum AppOrientation {

    /// 由全屏查看器在出现 / 消失时切换，AppDelegate 据此回答支持的方向。
    static var allowsLandscape = false

    static var supported: UIInterfaceOrientationMask {
        allowsLandscape ? .allButUpsideDown : .portrait
    }

    /// 请求窗口旋转到指定方向，用于关闭查看器后立即回到竖屏。
    static func rotate(to orientations: UIInterfaceOrientationMask, in view: UIView) {
        guard let scene = view.window?.windowScene else { return }
        scene.requestGeometryUpdate(.iOS(interfaceOrientations: orientations))
    }
}
