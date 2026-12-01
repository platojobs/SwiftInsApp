import Foundation
import Kingfisher
import Photos
import UIKit

enum PhotoExportError: LocalizedError {
    case downloadFailed
    case permissionDenied
    case saveFailed

    var errorDescription: String? {
        switch self {
        case .downloadFailed:
            return localized("export.downloadFailed")
        case .permissionDenied:
            return localized("export.permissionDenied")
        case .saveFailed:
            return localized("export.saveFailed")
        }
    }
}

protocol PhotoExporting {
    /// 下载原图，用于保存或分享。
    func downloadOriginal(for photo: Photo) async throws -> UIImage
    /// 保存图片到系统相册，首次调用会请求「仅添加照片」权限。
    func saveToPhotoLibrary(_ image: UIImage) async throws
}

struct PhotoExportService: PhotoExporting {

    func downloadOriginal(for photo: Photo) async throws -> UIImage {
        try await withCheckedThrowingContinuation { continuation in
            ImageDownloader.default.downloadImage(with: photo.downloadUrl) { result in
                switch result {
                case .success(let value):
                    continuation.resume(returning: value.image)
                case .failure:
                    continuation.resume(throwing: PhotoExportError.downloadFailed)
                }
            }
        }
    }

    func saveToPhotoLibrary(_ image: UIImage) async throws {
        let status = await PHPhotoLibrary.requestAuthorization(for: .addOnly)
        guard status == .authorized || status == .limited else {
            throw PhotoExportError.permissionDenied
        }

        do {
            try await PHPhotoLibrary.shared().performChanges {
                PHAssetChangeRequest.creationRequestForAsset(from: image)
            }
        } catch {
            throw PhotoExportError.saveFailed
        }
    }
}
