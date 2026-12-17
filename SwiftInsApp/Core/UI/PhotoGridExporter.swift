import UIKit

/// 网格长按菜单的保存与分享：统一处理原图下载、权限提示、并发保护与结果反馈。
@MainActor
final class PhotoGridExporter {

    private let service: any PhotoExporting
    private let toast: FeedbackToast
    private weak var controller: UIViewController?
    private var isExporting = false

    init(controller: UIViewController, service: any PhotoExporting, toast: FeedbackToast) {
        self.controller = controller
        self.service = service
        self.toast = toast
    }

    /// 保存原图到相册，并在提示条上展示进度与结果。
    func save(_ photo: Photo) {
        guard let controller, !isExporting else { return }
        isExporting = true
        toast.show(localized("detail.saving"), in: controller.view, duration: 30)

        Task { [weak self] in
            guard let self else { return }
            defer { self.isExporting = false }

            do {
                let image = try await self.service.downloadOriginal(for: photo)
                try await self.service.saveToPhotoLibrary(image)
                self.toast.show(localized("detail.saved"), in: controller.view)
            } catch {
                self.toast.isHidden = true
                self.presentError(error, from: controller)
            }
        }
    }

    /// 下载原图后弹出系统分享面板。
    func share(_ photo: Photo) {
        guard let controller, !isExporting else { return }
        isExporting = true

        Task { [weak self] in
            guard let self else { return }
            defer { self.isExporting = false }

            do {
                let image = try await self.service.downloadOriginal(for: photo)
                let activity = UIActivityViewController(
                    activityItems: [image],
                    applicationActivities: nil
                )
                activity.popoverPresentationController?.sourceView = controller.view
                activity.popoverPresentationController?.sourceRect = controller.view.bounds
                controller.present(activity, animated: true)
            } catch {
                self.presentError(error, from: controller)
            }
        }
    }

    /// 复制图片的来源链接，并在提示条上确认。
    func copyLink(_ photo: Photo) {
        guard let controller else { return }
        UIPasteboard.general.string = photo.url.absoluteString
        UIImpactFeedbackGenerator(style: .light).impactOccurred()
        toast.show(localized("detail.linkCopied"), in: controller.view)
    }

    /// 导出失败提示：权限被拒时额外提供「去设置」入口。
    private func presentError(_ error: Error, from controller: UIViewController) {
        let message = (error as? LocalizedError)?.errorDescription ?? error.localizedDescription
        let alert = UIAlertController(
            title: localized("common.actionFailed"),
            message: message,
            preferredStyle: .alert
        )

        if let exportError = error as? PhotoExportError, case .permissionDenied = exportError {
            alert.addAction(UIAlertAction(title: localized("common.settings"), style: .default) { _ in
                guard let url = URL(string: UIApplication.openSettingsURLString) else { return }
                UIApplication.shared.open(url)
            })
        }

        alert.addAction(UIAlertAction(title: localized("common.ok"), style: .cancel))
        controller.present(alert, animated: true)
    }
}
