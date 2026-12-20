import Foundation

/// 把备份快照写回本地存储，支持「覆盖」与「合并」两种策略。
@MainActor
enum BackupRestorer {

    enum Strategy {
        /// 用备份整体替换现有数据。
        case replace
        /// 保留现有数据，把备份里多出来的收藏、收藏夹图片与历史补进去。
        case merge
    }

    /// 恢复完成后的数据总量，用于界面反馈。
    struct Summary: Equatable {
        let favorites: Int
        let collections: Int
        let history: Int
    }

    @discardableResult
    static func apply(
        _ snapshot: AppBackupSnapshot,
        strategy: Strategy,
        favoritesStore: any FavoritesStoring,
        collectionsStore: any CollectionsStoring,
        historyStore: any BrowsingHistoryStoring
    ) -> Summary {
        switch strategy {
        case .replace:
            favoritesStore.restore(snapshot.favorites)
            collectionsStore.restore(snapshot.collections)
            historyStore.restore(snapshot.history)

        case .merge:
            favoritesStore.restore(
                mergedFavorites(existing: favoritesStore.favorites, incoming: snapshot.favorites)
            )
            collectionsStore.restore(
                mergedCollections(existing: collectionsStore.collections, incoming: snapshot.collections)
            )
            historyStore.restore(
                mergedHistory(existing: historyStore.entries, incoming: snapshot.history)
            )
        }

        return Summary(
            favorites: favoritesStore.favorites.count,
            collections: collectionsStore.collections.count,
            history: historyStore.entries.count
        )
    }

    /// 合并收藏：保留现有顺序，只追加备份里还没有的图片。
    static func mergedFavorites(existing: [Photo], incoming: [Photo]) -> [Photo] {
        var seen = Set(existing.map(\.id))
        var result = existing
        for photo in incoming where seen.insert(photo.id).inserted {
            result.append(photo)
        }
        return result
    }

    /// 合并收藏夹：id 或名称相同的视为同一个收藏夹，图片去重后追加；其余收藏夹追加到列表末尾。
    static func mergedCollections(
        existing: [PhotoCollection],
        incoming: [PhotoCollection]
    ) -> [PhotoCollection] {
        var result = existing
        for collection in incoming {
            guard let index = result.firstIndex(where: {
                $0.id == collection.id || $0.name == collection.name
            }) else {
                result.append(collection)
                continue
            }
            result[index].photos = mergedFavorites(
                existing: result[index].photos,
                incoming: collection.photos
            )
        }
        return result
    }

    /// 合并历史：按图片去重，同一张图保留较新的浏览时间，最终按时间倒序。
    static func mergedHistory(
        existing: [BrowsingHistoryEntry],
        incoming: [BrowsingHistoryEntry]
    ) -> [BrowsingHistoryEntry] {
        var latest: [String: BrowsingHistoryEntry] = [:]
        for entry in existing + incoming {
            guard let current = latest[entry.photo.id] else {
                latest[entry.photo.id] = entry
                continue
            }
            if entry.viewedAt > current.viewedAt {
                latest[entry.photo.id] = entry
            }
        }
        return latest.values.sorted { $0.viewedAt > $1.viewedAt }
    }
}
