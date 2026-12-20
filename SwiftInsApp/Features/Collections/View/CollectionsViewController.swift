import Combine
import Kingfisher
import SnapKit
import UIKit

/// 收藏夹列表：新建、重命名与删除收藏夹，点按进入收藏夹详情。
final class CollectionsViewController: BaseViewController {

    private let store: any CollectionsStoring
    private let favoritesStore: any FavoritesStoring
    private let sortStore: CollectionsSortStore
    private var cancellables = Set<AnyCancellable>()
    private var collections: [PhotoCollection] = []
    private var allCollections: [PhotoCollection] = []
    private var keyword = ""
    private let searchController = UISearchController(searchResultsController: nil)

    private let tableView = UITableView(frame: .zero, style: .plain)
    private let overlayView = StateOverlayView()
    private let toast = FeedbackToast()

    private lazy var createButton = UIBarButtonItem(
        image: UIImage(systemName: "plus"),
        style: .plain,
        target: self,
        action: #selector(presentCreateCollection)
    )
    private lazy var sortButton = UIBarButtonItem(
        image: UIImage(systemName: "arrow.up.arrow.down"),
        style: .plain,
        target: nil,
        action: nil
    )

    init(
        store: any CollectionsStoring = CollectionsStore.shared,
        favoritesStore: any FavoritesStoring = FavoritesStore.shared,
        sortStore: CollectionsSortStore? = nil
    ) {
        self.store = store
        self.favoritesStore = favoritesStore
        self.sortStore = sortStore ?? .shared
        super.init(nibName: nil, bundle: nil)
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        title = localized("collections.title")
        setupNavigation()
        setupSearch()
        setupViews()
        bindStore()
        bindSort()
        render(store.collections)
    }

    private func setupSearch() {
        searchController.searchResultsUpdater = self
        searchController.obscuresBackgroundDuringPresentation = false
        searchController.searchBar.placeholder = localized("collections.search.folders.placeholder")
        searchController.searchBar.autocapitalizationType = .none
        searchController.searchBar.autocorrectionType = .no
        searchController.searchBar.searchTextField.returnKeyType = .search
        navigationItem.hidesSearchBarWhenScrolling = false
        definesPresentationContext = true
    }

    private func setupNavigation() {
        createButton.accessibilityIdentifier = "createCollection"
        createButton.accessibilityLabel = localized("collections.create")
        sortButton.accessibilityIdentifier = "sortCollections"
        sortButton.accessibilityLabel = localized("collections.listSort.title")
        updateSortMenu()
        navigationItem.rightBarButtonItems = [createButton, sortButton]
    }

    /// 排序菜单：三种排序方式，当前生效项打勾。
    private func updateSortMenu() {
        sortButton.menu = UIMenu(
            title: localized("collections.listSort.title"),
            children: CollectionsSortOrder.allCases.map { order in
                UIAction(
                    title: localized(order.titleKey),
                    state: order == sortStore.order ? .on : .off
                ) { [weak self] _ in
                    self?.sortStore.set(order)
                }
            }
        )
    }

    private func bindSort() {
        sortStore.orderPublisher
            .receive(on: RunLoop.main)
            .sink { [weak self] _ in
                guard let self else { return }
                self.updateSortMenu()
                self.render(self.allCollections)
            }
            .store(in: &cancellables)
    }

    private func setupViews() {
        tableView.backgroundColor = .clear
        tableView.separatorInset = UIEdgeInsets(top: 0, left: 84, bottom: 0, right: 20)
        tableView.rowHeight = 76
        tableView.dataSource = self
        tableView.delegate = self
        tableView.register(CollectionCell.self, forCellReuseIdentifier: CollectionCell.reuseIdentifier)

        view.addSubview(tableView)
        view.addSubview(overlayView)

        tableView.snp.makeConstraints { make in
            make.edges.equalToSuperview()
        }

        overlayView.snp.makeConstraints { make in
            make.edges.equalToSuperview()
        }
    }

    private func bindStore() {
        store.collectionsPublisher
            .receive(on: RunLoop.main)
            .sink { [weak self] collections in
                self?.render(collections)
            }
            .store(in: &cancellables)
    }

    private func render(_ collections: [PhotoCollection]) {
        allCollections = collections
        let filtered = CollectionsQuery.filter(collections, keyword: keyword)
        self.collections = CollectionsQuery.sort(filtered, by: sortStore.order)

        // 只有一个收藏夹时排序没有意义，禁掉入口避免误解。
        sortButton.isEnabled = allCollections.count > 1

        updateSearchVisibility()
        tableView.reloadData()

        if allCollections.isEmpty {
            tableView.isHidden = true
            overlayView.showEmpty(
                title: localized("collections.empty.title"),
                message: localized("collections.empty.message"),
                icon: "folder",
                actionTitle: localized("common.goToFavorites"),
                onAction: { [weak self] in
                    self?.tabBarController?.selectTab(titleKey: "tab.favorites")
                }
            )
        } else if self.collections.isEmpty {
            tableView.isHidden = true
            overlayView.showEmpty(
                title: localized("collections.search.empty.title"),
                message: localized("collections.search.empty.message"),
                icon: "magnifyingglass"
            )
        } else {
            tableView.isHidden = false
            overlayView.hide()
        }
    }

    /// 有收藏夹时才展示搜索框，空列表交给空态页引导。
    private func updateSearchVisibility() {
        if allCollections.isEmpty {
            if navigationItem.searchController != nil {
                navigationItem.searchController = nil
            }
        } else if navigationItem.searchController !== searchController {
            navigationItem.searchController = searchController
        }
    }

    @objc private func presentCreateCollection() {
        presentNameAlert(
            title: localized("collections.create"),
            name: "",
            actionTitle: localized("collections.createAction")
        ) { [weak self] name in
            guard let self else { return }
            self.resetSearch()
            self.store.create(name: name)
        }
    }

    /// 清空搜索，确保新建的收藏夹不会被当前关键词过滤掉。
    private func resetSearch() {
        keyword = ""
        searchController.isActive = false
        searchController.searchBar.text = ""
    }

    private func presentRename(_ collection: PhotoCollection) {
        presentNameAlert(
            title: localized("collections.rename"),
            name: collection.name,
            actionTitle: localized("collections.saveAction")
        ) { [weak self] name in
            self?.store.rename(id: collection.id, to: name)
        }
    }

    private func presentNameAlert(
        title: String,
        name: String,
        actionTitle: String,
        onConfirm: @escaping (String) -> Void
    ) {
        let alert = UIAlertController(title: title, message: nil, preferredStyle: .alert)
        alert.addTextField { field in
            field.text = name
            field.placeholder = localized("collections.namePlaceholder")
            field.clearButtonMode = .whileEditing
        }
        alert.addAction(UIAlertAction(title: localized("common.cancel"), style: .cancel))
        alert.addAction(UIAlertAction(title: actionTitle, style: .default) { [weak alert] _ in
            let text = alert?.textFields?.first?.text?
                .trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            guard !text.isEmpty else { return }
            onConfirm(text)
        })
        present(alert, animated: true)
    }

    /// 删除收藏夹并给出撤销入口，避免误删整理好的分类。
    private func delete(_ collection: PhotoCollection) {
        let snapshot = store.collections
        store.delete(id: collection.id)

        toast.show(
            localized("collections.deleted", collection.name),
            in: view,
            actionTitle: localized("common.undo"),
            duration: 5
        ) { [weak self] in
            self?.store.restore(snapshot)
        }
    }

    /// 选择合并目标：列出除当前收藏夹以外的收藏夹。
    private func presentMerge(_ collection: PhotoCollection) {
        let targets = store.collections.filter { $0.id != collection.id }
        guard !targets.isEmpty else {
            toast.show(localized("collections.merge.empty"), in: view)
            return
        }

        let sheet = UIAlertController(
            title: localized("collections.merge.title"),
            message: localized("collections.merge.message", collection.name),
            preferredStyle: .actionSheet
        )
        targets.forEach { target in
            sheet.addAction(UIAlertAction(title: target.name, style: .default) { [weak self] _ in
                self?.merge(collection, into: target)
            })
        }
        sheet.addAction(UIAlertAction(title: localized("common.cancel"), style: .cancel))
        present(sheet, animated: true)
    }

    /// 合并收藏夹：图片去重后并入目标并删除来源，提示条上提供撤销。
    private func merge(_ source: PhotoCollection, into target: PhotoCollection) {
        let snapshot = store.collections
        store.merge(id: source.id, into: target.id)

        toast.show(
            localized("collections.merged", source.name, target.name),
            in: view,
            actionTitle: localized("common.undo"),
            duration: 5
        ) { [weak self] in
            self?.store.restore(snapshot)
        }
    }

    /// 弹出封面选择面板：从收藏夹里的图片中挑一张，或恢复「自动（第一张）」。
    private func presentCover(_ collection: PhotoCollection) {
        guard !collection.photos.isEmpty else {
            toast.show(localized("collections.cover.emptyToast"), in: view)
            return
        }

        let picker = CollectionCoverPickerViewController(collectionID: collection.id, store: store) {
            [weak self] updated in
            guard let self else { return }
            self.toast.show(
                localized("collections.cover.updated", updated.name),
                in: self.view
            )
        }
        let navigation = UINavigationController(rootViewController: picker)
        navigation.modalPresentationStyle = .pageSheet
        present(navigation, animated: true)
    }

    private func presentDelete(_ collection: PhotoCollection) {
        let alert = UIAlertController(
            title: localized("collections.delete"),
            message: localized("collections.deleteConfirm"),
            preferredStyle: .alert
        )
        alert.addAction(UIAlertAction(title: localized("common.cancel"), style: .cancel))
        alert.addAction(UIAlertAction(title: localized("common.delete"), style: .destructive) { [weak self] _ in
            self?.store.delete(id: collection.id)
        })
        present(alert, animated: true)
    }
}

extension CollectionsViewController: UISearchResultsUpdating {

    func updateSearchResults(for searchController: UISearchController) {
        let newKeyword = searchController.searchBar.text ?? ""
        guard newKeyword != keyword else { return }
        keyword = newKeyword
        render(allCollections)
    }
}

extension CollectionsViewController: UITableViewDataSource {

    func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int {
        collections.count
    }

    func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
        guard let cell = tableView.dequeueReusableCell(
            withIdentifier: CollectionCell.reuseIdentifier,
            for: indexPath
        ) as? CollectionCell else {
            return UITableViewCell()
        }
        cell.configure(with: collections[indexPath.row])
        return cell
    }
}

extension CollectionsViewController: UITableViewDelegate {

    func tableView(_ tableView: UITableView, didSelectRowAt indexPath: IndexPath) {
        tableView.deselectRow(at: indexPath, animated: true)
        let collection = collections[indexPath.row]
        navigationController?.pushViewController(
            CollectionDetailViewController(
                collectionID: collection.id,
                store: store,
                favoritesStore: favoritesStore
            ),
            animated: true
        )
    }

    func tableView(
        _ tableView: UITableView,
        trailingSwipeActionsConfigurationForRowAt indexPath: IndexPath
    ) -> UISwipeActionsConfiguration? {
        let collection = collections[indexPath.row]

        let delete = UIContextualAction(
            style: .destructive,
            title: localized("common.delete")
        ) { [weak self] _, _, completion in
            self?.delete(collection)
            completion(true)
        }

        let rename = UIContextualAction(
            style: .normal,
            title: localized("collections.rename")
        ) { [weak self] _, _, completion in
            self?.presentRename(collection)
            completion(true)
        }
        rename.backgroundColor = AppTheme.accent

        return UISwipeActionsConfiguration(actions: [delete, rename])
    }

    /// 长按收藏夹行弹出快捷菜单：换一张封面、合并到其他收藏夹，或直接重命名。
    func tableView(
        _ tableView: UITableView,
        contextMenuConfigurationForRowAt indexPath: IndexPath,
        point: CGPoint
    ) -> UIContextMenuConfiguration? {
        guard collections.indices.contains(indexPath.row) else { return nil }
        let collection = collections[indexPath.row]

        return UIContextMenuConfiguration(identifier: nil, previewProvider: nil) { [weak self] _ in
            guard let self else { return nil }

            let cover = UIAction(
                title: localized("collections.cover"),
                image: UIImage(systemName: "photo.on.rectangle.angled")
            ) { _ in
                self.presentCover(collection)
            }

            let merge = UIAction(
                title: localized("collections.merge"),
                image: UIImage(systemName: "arrow.triangle.merge")
            ) { _ in
                self.presentMerge(collection)
            }

            let rename = UIAction(
                title: localized("collections.rename"),
                image: UIImage(systemName: "pencil")
            ) { _ in
                self.presentRename(collection)
            }

            return UIMenu(children: [cover, merge, rename])
        }
    }
}

/// 收藏夹行：封面、名称与图片数量。
private final class CollectionCell: UITableViewCell {

    static let reuseIdentifier = "CollectionCell"

    private let coverView = UIImageView()
    private let nameLabel = UILabel()
    private let countLabel = UILabel()

    override init(style: UITableViewCell.CellStyle, reuseIdentifier: String?) {
        super.init(style: style, reuseIdentifier: reuseIdentifier)
        setup()
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func prepareForReuse() {
        super.prepareForReuse()
        coverView.kf.cancelDownloadTask()
        coverView.image = nil
    }

    func configure(with collection: PhotoCollection) {
        nameLabel.text = collection.name
        countLabel.text = localized("collections.count", collection.photos.count)

        if let cover = collection.coverPhoto {
            coverView.image = UIImage(systemName: "photo")
            coverView.tintColor = AppTheme.secondaryText
            coverView.kf.setImage(
                with: cover.thumbnailURL,
                options: [.transition(.fade(0.2))]
            )
        } else {
            coverView.kf.cancelDownloadTask()
            coverView.image = UIImage(systemName: "folder")
            coverView.tintColor = AppTheme.secondaryText
        }

        isAccessibilityElement = true
        accessibilityLabel = collection.name
        accessibilityValue = countLabel.text
        accessibilityTraits = .button
    }

    private func setup() {
        backgroundColor = .clear
        selectionStyle = .none

        coverView.contentMode = .scaleAspectFill
        coverView.clipsToBounds = true
        coverView.backgroundColor = AppTheme.cardBackground
        coverView.layer.cornerRadius = 12
        coverView.layer.cornerCurve = .continuous

        nameLabel.font = .appFont(
            size: 16,
            weight: .semibold,
            textStyle: .headline,
            maximumPointSize: 22
        )
        nameLabel.adjustsFontForContentSizeCategory = true
        nameLabel.textColor = AppTheme.primaryText

        countLabel.font = .appFont(
            size: 13,
            textStyle: .footnote,
            maximumPointSize: 18
        )
        countLabel.adjustsFontForContentSizeCategory = true
        countLabel.textColor = AppTheme.secondaryText

        contentView.addSubview(coverView)
        contentView.addSubview(nameLabel)
        contentView.addSubview(countLabel)

        coverView.snp.makeConstraints { make in
            make.leading.equalToSuperview().offset(20)
            make.centerY.equalToSuperview()
            make.width.height.equalTo(52)
        }

        nameLabel.snp.makeConstraints { make in
            make.leading.equalTo(coverView.snp.trailing).offset(12)
            make.trailing.equalToSuperview().offset(-20)
            make.top.equalToSuperview().offset(16)
        }

        countLabel.snp.makeConstraints { make in
            make.leading.equalTo(nameLabel)
            make.trailing.equalTo(nameLabel)
            make.top.equalTo(nameLabel.snp.bottom).offset(3)
        }
    }
}
