import UIKit

/// 选择模式下的批量分享：串行下载原图，成功后一次性唤起系统分享面板。
@MainActor
final class BatchPhotoSharer {

    private let exporter: FavoritesBatchExporter
    private var isSharing = false

    init(exporter: FavoritesBatchExporter) {
        self.exporter = exporter
    }

    /// 开始批量分享；已有任务在进行中时返回 false，调用方据此恢复按钮状态。
    /// - Parameters:
    ///   - progress: 每下载完一张回调一次，参数为已完成数量与总数。
    ///   - completion: 全部分享流程结束后的回调，`presented` 表示分享面板是否已弹出。
    @discardableResult
    func share(
        photos: [Photo],
        from controller: UIViewController,
        progress: ((Int, Int) -> Void)? = nil,
        completion: @escaping (_ presented: Bool, _ failedCount: Int) -> Void
    ) -> Bool {
        guard !isSharing else { return false }
        isSharing = true

        Task { [weak self] in
            guard let self else { return }
            let outcome = await self.exporter.download(photos: photos, progress: progress)
            self.isSharing = false

            guard
                !outcome.images.isEmpty,
                controller.view.window != nil,
                controller.presentedViewController == nil
            else {
                completion(false, outcome.failedCount)
                return
            }

            let activity = UIActivityViewController(
                activityItems: outcome.images,
                applicationActivities: nil
            )
            activity.popoverPresentationController?.sourceView = controller.view
            activity.popoverPresentationController?.sourceRect = controller.view.bounds
            controller.present(activity, animated: true)
            completion(true, outcome.failedCount)
        }

        return true
    }
}
