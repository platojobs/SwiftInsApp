import Foundation

/// 整包备份快照：把收藏、收藏夹与浏览历史打包成一个 JSON 文件，便于换机或重装后恢复。
struct AppBackupSnapshot: Codable, Equatable {

    /// 当前备份格式版本；结构变化时递增，遇到更高版本会给出明确提示。
    static let currentVersion = 1

    let version: Int
    let exportedAt: Date
    let favorites: [Photo]
    let collections: [PhotoCollection]
    let history: [BrowsingHistoryEntry]

    init(
        favorites: [Photo],
        collections: [PhotoCollection],
        history: [BrowsingHistoryEntry],
        exportedAt: Date = Date()
    ) {
        self.version = Self.currentVersion
        self.exportedAt = exportedAt
        self.favorites = favorites
        self.collections = collections
        self.history = history
    }

    /// 备份里是否真的包含数据。
    var isEmpty: Bool {
        favorites.isEmpty && collections.isEmpty && history.isEmpty
    }

    /// 收藏夹内的图片总数，用于界面摘要。
    var collectionPhotoCount: Int {
        collections.reduce(0) { $0 + $1.photos.count }
    }
}

/// 备份文件的读写错误，文案直接用于界面提示。
enum BackupError: Error, Equatable {
    case emptyFile
    case corrupted
    case unsupportedVersion(Int)
    case writeFailed
}

extension BackupError: LocalizedError {

    var errorDescription: String? {
        switch self {
        case .emptyFile:
            return localized("backup.error.empty")
        case .corrupted:
            return localized("backup.error.corrupted")
        case let .unsupportedVersion(version):
            return localized("backup.error.version", version)
        case .writeFailed:
            return localized("backup.error.write")
        }
    }
}

/// 备份文件的编解码与落盘：统一使用 ISO8601 时间与缩进格式，方便用户自己打开查看。
enum BackupCodec {

    static func encode(_ snapshot: AppBackupSnapshot) throws -> Data {
        try makeEncoder().encode(snapshot)
    }

    static func decode(_ data: Data) throws -> AppBackupSnapshot {
        guard !data.isEmpty else { throw BackupError.emptyFile }

        let snapshot: AppBackupSnapshot
        do {
            snapshot = try makeDecoder().decode(AppBackupSnapshot.self, from: data)
        } catch {
            throw BackupError.corrupted
        }

        guard snapshot.version == AppBackupSnapshot.currentVersion else {
            throw BackupError.unsupportedVersion(snapshot.version)
        }
        return snapshot
    }

    /// 把备份写到临时目录，返回可直接交给系统分享面板的文件地址。
    static func writeFile(_ snapshot: AppBackupSnapshot, now: Date = Date()) throws -> URL {
        let data = try encode(snapshot)

        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "yyyyMMdd-HHmm"
        let fileName = "SwiftIns-Backup-\(formatter.string(from: now)).json"
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(fileName)

        do {
            try data.write(to: url, options: .atomic)
        } catch {
            throw BackupError.writeFailed
        }
        return url
    }

    private static func makeEncoder() -> JSONEncoder {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        return encoder
    }

    private static func makeDecoder() -> JSONDecoder {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return decoder
    }
}
