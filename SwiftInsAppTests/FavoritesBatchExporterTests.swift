import XCTest
@testable import SwiftInsApp

/// 批量保存收藏：串行保存、进度回调、失败计数与权限拒绝时提前结束。
@MainActor
final class FavoritesBatchExporterTests: XCTestCase {

    func testSavesAllPhotosAndReportsProgress() async {
        let service = StubPhotoExportService()
        let exporter = FavoritesBatchExporter(exportService: service)
        var progress: [(Int, Int)] = []

        let outcome = await exporter.save(photos: Self.makePhotos(count: 3)) { completed, total in
            progress.append((completed, total))
        }

        XCTAssertEqual(outcome.savedCount, 3)
        XCTAssertEqual(outcome.failedCount, 0)
        XCTAssertFalse(outcome.permissionDenied)
        XCTAssertEqual(progress.map(\.0), [1, 2, 3], "应逐张回报进度")
        XCTAssertEqual(progress.map(\.1), [3, 3, 3])
        XCTAssertEqual(service.saveCount, 3)
    }

    func testCountsFailuresAndContinues() async {
        let service = StubPhotoExportService()
        service.failingDownloadIDs = ["1"]
        let exporter = FavoritesBatchExporter(exportService: service)

        let outcome = await exporter.save(photos: Self.makePhotos(count: 3))

        XCTAssertEqual(outcome.savedCount, 2)
        XCTAssertEqual(outcome.failedCount, 1, "单张下载失败不应中断整批保存")
        XCTAssertFalse(outcome.permissionDenied)
        XCTAssertEqual(service.saveCount, 2)
    }

    func testPermissionDenialStopsRemainingSaves() async {
        let service = StubPhotoExportService()
        service.permissionDeniedIDs = ["1"]
        let exporter = FavoritesBatchExporter(exportService: service)

        let outcome = await exporter.save(photos: Self.makePhotos(count: 3))

        XCTAssertTrue(outcome.permissionDenied)
        XCTAssertEqual(outcome.savedCount, 1)
        XCTAssertEqual(outcome.failedCount, 2, "权限被拒绝后剩余图片不再尝试")
        XCTAssertEqual(service.saveCount, 1)
    }

    private static func makePhotos(count: Int) -> [Photo] {
        (0..<count).map { index in
            let id = String(index)
            let url = URL(string: "https://picsum.photos/id/\(id)/600/600")!
            return Photo(
                id: id,
                author: "Alejandro Escamilla",
                width: 600,
                height: 600,
                url: url,
                downloadUrl: url
            )
        }
    }
}

private final class StubPhotoExportService: PhotoExporting {

    var failingDownloadIDs: Set<String> = []
    var permissionDeniedIDs: Set<String> = []
    private(set) var saveCount = 0
    private var downloadingID = ""

    func downloadOriginal(for photo: Photo) async throws -> UIImage {
        downloadingID = photo.id
        if failingDownloadIDs.contains(photo.id) {
            throw PhotoExportError.downloadFailed
        }
        return UIImage()
    }

    func saveToPhotoLibrary(_ image: UIImage) async throws {
        if permissionDeniedIDs.contains(downloadingID) {
            throw PhotoExportError.permissionDenied
        }
        saveCount += 1
    }
}
