import Combine
import Foundation

/// 批量保存队列：串行下载原图并写入相册，支持中途取消与失败项重试。
///
/// 状态通过 `$state` 交给界面渲染，界面只负责把文案和按钮接上去；
/// 取消后已保存的图片保留在相册里，失败项会随 `failedPhotos` 一起留住，供「重试失败项」复用。
@MainActor
final class BatchSaveQueue: ObservableObject {

    enum State: Equatable {
        /// 空闲：没有任何进行中或可重试的任务。
        case idle
        /// 正在保存，completed 为已完成张数（成功 + 失败）。
        case running(completed: Int, total: Int)
        /// 全部处理完成，failed 大于 0 时界面应提供重试入口。
        case finished(saved: Int, failed: Int)
        /// 相册权限被拒绝，剩余图片不再尝试。
        case permissionDenied(saved: Int)
    }

    @Published private(set) var state: State = .idle

    /// 最近一轮保存失败的图片，按原始顺序保留。
    private(set) var failedPhotos: [Photo] = []

    private let exporter: FavoritesBatchExporter
    private var currentTask: Task<Void, Never>?
    /// 当前这一轮任务的身份，取消后旧任务的回调会被丢弃。
    private var runID = UUID()

    init(exporter: FavoritesBatchExporter) {
        self.exporter = exporter
    }

    var isRunning: Bool {
        if case .running = state { return true }
        return false
    }

    /// 开始保存一组图片；已有任务在跑或列表为空时直接忽略。
    func start(photos: [Photo]) {
        guard !isRunning, !photos.isEmpty else { return }

        let current = UUID()
        runID = current
        failedPhotos = []
        state = .running(completed: 0, total: photos.count)

        currentTask = Task { [weak self] in
            guard let self else { return }

            let outcome = await self.exporter.save(
                photos: photos,
                progress: { [weak self] completed, total in
                    guard let self, self.runID == current else { return }
                    self.state = .running(completed: completed, total: total)
                },
                shouldContinue: { [weak self] in
                    guard let self else { return false }
                    return self.runID == current
                }
            )

            // 取消后状态已经被重置，这里不能再覆盖新一轮任务的结果。
            guard self.runID == current else { return }
            self.currentTask = nil
            self.failedPhotos = outcome.failedPhotos

            if outcome.permissionDenied {
                self.state = .permissionDenied(saved: outcome.savedCount)
            } else if outcome.cancelled {
                self.state = .idle
            } else {
                self.state = .finished(
                    saved: outcome.savedCount,
                    failed: outcome.failedCount
                )
            }
        }
    }

    /// 取消当前任务：立即回到空闲状态，进行中的请求会随 Task 取消一起中断。
    func cancel() {
        guard isRunning else { return }
        runID = UUID()
        currentTask?.cancel()
        currentTask = nil
        failedPhotos = []
        state = .idle
    }

    /// 只重新保存上一轮失败的图片。
    func retryFailed() {
        let photos = failedPhotos
        guard !photos.isEmpty, !isRunning else { return }
        failedPhotos = []
        start(photos: photos)
    }

    /// 收起已完成的结果。
    func dismiss() {
        guard !isRunning else { return }
        failedPhotos = []
        state = .idle
    }
}
