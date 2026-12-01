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
            return "图片下载失败，请检查网络后重试"
        case .permissionDenied:
            return "没有相册写入权限，请在设置中允许 SwiftIns 添加照片"
        case .saveFailed:
            return "保存到相册失败，请稍后重试"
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
