import UIKit

/// 批量保存的结果统计。
struct BatchExportOutcome {
    let savedCount: Int
    let failedCount: Int
    /// 相册权限被拒绝时为 true，此时剩余图片不再尝试保存。
    let permissionDenied: Bool
    /// 保存失败的图片，供界面提供「重试失败项」。
    let failedPhotos: [Photo]
    /// 用户中途取消时为 true，此时剩余图片不再继续保存。
    let cancelled: Bool
}

/// 批量下载的结果统计。
struct BatchDownloadOutcome {
    let images: [UIImage]
    let failedCount: Int
}

/// 串行把多张图片保存到相册：避免并发下载与重复的权限请求，并能逐张回报进度。
@MainActor
final class FavoritesBatchExporter {

    private let exportService: any PhotoExporting

    init(exportService: any PhotoExporting = PhotoExportService()) {
        self.exportService = exportService
    }

    /// `progress` 在每张图片处理完成后回调，参数为已完成数量与总数。
    /// `shouldContinue` 在每张图片开始前询问，返回 false 时立即停止，已保存的图片保留在相册里。
    func save(
        photos: [Photo],
        progress: ((Int, Int) -> Void)? = nil,
        shouldContinue: () -> Bool = { true }
    ) async -> BatchExportOutcome {
        var savedCount = 0
        var failedPhotos: [Photo] = []

        for (index, photo) in photos.enumerated() {
            guard shouldContinue() else {
                return BatchExportOutcome(
                    savedCount: savedCount,
                    failedCount: failedPhotos.count,
                    permissionDenied: false,
                    failedPhotos: failedPhotos,
                    cancelled: true
                )
            }

            do {
                let image = try await exportService.downloadOriginal(for: photo)
                try await exportService.saveToPhotoLibrary(image)
                savedCount += 1
            } catch PhotoExportError.permissionDenied {
                return BatchExportOutcome(
                    savedCount: savedCount,
                    failedCount: photos.count - savedCount,
                    permissionDenied: true,
                    failedPhotos: failedPhotos,
                    cancelled: false
                )
            } catch {
                failedPhotos.append(photo)
            }
            progress?(index + 1, photos.count)
        }

        return BatchExportOutcome(
            savedCount: savedCount,
            failedCount: failedPhotos.count,
            permissionDenied: false,
            failedPhotos: failedPhotos,
            cancelled: false
        )
    }

    /// 串行下载原图用于分享：单张失败时跳过该张，最后返回成功的图片与失败数量。
    func download(
        photos: [Photo],
        progress: ((Int, Int) -> Void)? = nil
    ) async -> BatchDownloadOutcome {
        var images: [UIImage] = []
        var failedCount = 0

        for (index, photo) in photos.enumerated() {
            do {
                images.append(try await exportService.downloadOriginal(for: photo))
            } catch {
                failedCount += 1
            }
            progress?(index + 1, photos.count)
        }

        return BatchDownloadOutcome(images: images, failedCount: failedCount)
    }
}
