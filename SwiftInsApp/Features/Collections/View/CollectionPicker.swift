import UIKit

/// 收藏夹选择器：从任意界面把一张图片加入已有收藏夹，或就地新建一个。
@MainActor
enum CollectionPicker {

    /// 弹出收藏夹选择面板；加入成功后通过 `onAdded` 交给调用方展示反馈。
    static func present(
        from controller: UIViewController,
        photo: Photo,
        store: any CollectionsStoring,
        onAdded: @escaping (PhotoCollection) -> Void
    ) {
        present(from: controller, photos: [photo], store: store, onAdded: onAdded)
    }

    /// 批量版本：把多张图片一次性加入同一个收藏夹。
    /// - Parameters:
    ///   - titleKey: 面板标题的本地化键，移动场景可换成「移动到收藏夹」。
    ///   - excludedCollectionID: 不在面板中列出的收藏夹，例如移动时的当前收藏夹。
    static func present(
        from controller: UIViewController,
        photos: [Photo],
        store: any CollectionsStoring,
        titleKey: String = "collections.addPhoto",
        excluding excludedCollectionID: String? = nil,
        onAdded: @escaping (PhotoCollection) -> Void
    ) {
        guard !photos.isEmpty else { return }

        let sheet = UIAlertController(
            title: localized(titleKey),
            message: nil,
            preferredStyle: .actionSheet
        )

        store.collections
            .filter { $0.id != excludedCollectionID }
            .forEach { collection in
                sheet.addAction(UIAlertAction(title: collection.name, style: .default) { _ in
                    add(photos, to: collection, store: store, onAdded: onAdded)
                })
            }

        sheet.addAction(UIAlertAction(title: localized("collections.create"), style: .default) { [weak controller] _ in
            guard let controller else { return }
            presentCreate(from: controller, photos: photos, store: store, onAdded: onAdded)
        })
        sheet.addAction(UIAlertAction(title: localized("common.cancel"), style: .cancel))

        if let popover = sheet.popoverPresentationController {
            popover.sourceView = controller.view
            popover.sourceRect = controller.view.bounds
        }
        controller.present(sheet, animated: true)
    }

    private static func presentCreate(
        from controller: UIViewController,
        photos: [Photo],
        store: any CollectionsStoring,
        onAdded: @escaping (PhotoCollection) -> Void
    ) {
        let alert = UIAlertController(
            title: localized("collections.create"),
            message: nil,
            preferredStyle: .alert
        )
        alert.addTextField { field in
            field.placeholder = localized("collections.namePlaceholder")
            field.clearButtonMode = .whileEditing
        }
        alert.addAction(UIAlertAction(title: localized("common.cancel"), style: .cancel))
        alert.addAction(UIAlertAction(title: localized("collections.createAction"), style: .default) { [weak alert] _ in
            let name = alert?.textFields?.first?.text?
                .trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            guard !name.isEmpty else { return }
            let collection = store.create(name: name)
            add(photos, to: collection, store: store, onAdded: onAdded)
        })
        controller.present(alert, animated: true)
    }

    private static func add(
        _ photos: [Photo],
        to collection: PhotoCollection,
        store: any CollectionsStoring,
        onAdded: (PhotoCollection) -> Void
    ) {
        photos.forEach { store.add($0, to: collection.id) }
        UINotificationFeedbackGenerator().notificationOccurred(.success)
        onAdded(collection)
    }
}
