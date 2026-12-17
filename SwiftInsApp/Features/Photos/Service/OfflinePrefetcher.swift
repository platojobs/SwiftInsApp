import Combine
import Foundation
import Kingfisher

/// 一次离线缓存的结果，供界面拼装提示文案。
struct OfflinePrefetchResult {
    let succeeded: Int
    let failed: Int
    let total: Int
}

/// 离线浏览：把收藏图片的缩略图与预览图逐张写入 Kingfisher 磁盘缓存。
/// 缓存完成后即使断网，收藏页（缩略图）、详情页与全屏查看器（预览图）也能直接命中本地缓存。
@MainActor
final class OfflinePrefetcher: ObservableObject {

    static let shared = OfflinePrefetcher()

    @Published private(set) var isRunning = false
    /// 已处理的张数（成功 + 失败），配合 total 展示「正在缓存 3/12」。
    @Published private(set) var completed = 0
    @Published private(set) var total = 0

    private let manager: KingfisherManager
    private var task: Task<Void, Never>?
    /// 自动缓存新收藏的任务，与手动批量缓存相互独立。
    private var automaticTask: Task<Void, Never>?
    /// 当前这一轮任务的身份，用于丢弃取消之后残留任务的回调。
    private var runID: UUID?

    init(manager: KingfisherManager = .shared) {
        self.manager = manager
    }

    /// 串行缓存传入的图片；已有任务在跑或列表为空时直接忽略。
    func prefetch(photos: [Photo], onFinished: ((OfflinePrefetchResult) -> Void)? = nil) {
        guard !isRunning, !photos.isEmpty else { return }

        let runID = UUID()
        self.runID = runID
        total = photos.count
        completed = 0
        isRunning = true

        task = Task { [weak self] in
            guard let self else { return }

            var succeeded = 0
            var failed = 0

            for photo in photos {
                if Task.isCancelled { break }
                if await self.cache(photo) {
                    succeeded += 1
                } else {
                    failed += 1
                }
                // 被取消后 runID 已被清空，直接结束，避免覆盖新一轮任务的状态。
                guard self.runID == runID else { return }
                self.completed = succeeded + failed
            }

            guard self.runID == runID else { return }
            self.runID = nil
            self.task = nil
            self.isRunning = false
            onFinished?(
                OfflinePrefetchResult(
                    succeeded: succeeded,
                    failed: failed,
                    total: photos.count
                )
            )
        }
    }

    /// 关闭「自动缓存新收藏」时立即中止正在进行的自动缓存任务。
    func cancelAutomatic() {
        automaticTask?.cancel()
        automaticTask = nil
    }

    /// 自动缓存新收藏的单张图片：开启「自动缓存新收藏」后才生效，
    /// 与手动批量缓存互不影响（不占用它的进度与取消状态），失败静默忽略。
    func cacheAutomatically(photo: Photo) {
        guard OfflineCacheSettings.isAutoCacheEnabled else { return }

        automaticTask = Task { [weak self] in
            guard let self else { return }
            _ = await self.cache(photo)
        }
    }

    /// 取消当前任务：立即回到空闲状态，进行中的请求会随 Task 取消一起中断。
    func cancel() {
        guard isRunning else { return }
        runID = nil
        task?.cancel()
        task = nil
        isRunning = false
    }

    // MARK: - Private

    /// 下载并缓存单张图片的缩略图与预览图，两个地址相同时只下载一次。
    /// 任一步失败都记为这张失败，但不影响后续图片。
    private func cache(_ photo: Photo) async -> Bool {
        var urls: [URL] = []
        for url in [photo.thumbnailURL, photo.previewURL].compactMap({ $0 }) where !urls.contains(url) {
            urls.append(url)
        }
        guard !urls.isEmpty else { return false }

        var succeeded = true
        for url in urls {
            if Task.isCancelled { return false }
            do {
                // .cacheOriginalImage 让原图落盘，断网时 kf.setImage 能直接命中磁盘缓存。
                _ = try await manager.retrieveImage(with: url, options: [.cacheOriginalImage])
            } catch {
                succeeded = false
            }
        }
        return succeeded
    }
}
