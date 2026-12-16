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
        let sheet = UIAlertController(
            title: localized("collections.addPhoto"),
            message: nil,
            preferredStyle: .actionSheet
        )

        store.collections.forEach { collection in
            sheet.addAction(UIAlertAction(title: collection.name, style: .default) { _ in
                add(photo, to: collection, store: store, onAdded: onAdded)
            })
        }

        sheet.addAction(UIAlertAction(title: localized("collections.create"), style: .default) { [weak controller] _ in
            guard let controller else { return }
            presentCreate(from: controller, photo: photo, store: store, onAdded: onAdded)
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
        photo: Photo,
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
            add(photo, to: collection, store: store, onAdded: onAdded)
        })
        controller.present(alert, animated: true)
    }

    private static func add(
        _ photo: Photo,
        to collection: PhotoCollection,
        store: any CollectionsStoring,
        onAdded: (PhotoCollection) -> Void
    ) {
        store.add(photo, to: collection.id)
        UINotificationFeedbackGenerator().notificationOccurred(.success)
        onAdded(collection)
    }
}
