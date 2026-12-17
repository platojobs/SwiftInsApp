import UIKit

extension UITabBarController {

    /// 按标签页标题的本地化键切换标签页，供空态引导按钮使用。
    func selectTab(titleKey: String) {
        let title = localized(titleKey)
        guard let index = viewControllers?.firstIndex(where: {
            $0.tabBarItem.title == title
        }) else { return }
        selectedIndex = index
    }
}
