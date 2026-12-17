import Combine
import SnapKit
import UIKit

/// 收藏选择器：在收藏夹详情里直接多选收藏中的图片加入当前收藏夹，
/// 省去先跳到收藏页勾选再回来的步骤。列表只展示「尚未加入当前收藏夹」的收藏。
final class CollectionPhotoPickerViewController: BaseViewController {

    private let collectionID: String
    private let store: any CollectionsStoring
    private let favoritesStore: any FavoritesStoring
    /// 添加成功后的回调，参数为实际加入的图片数量；在 dismiss 动画结束后触发。
    private let onAdded: (Int) -> Void
    private var cancellables = Set<AnyCancellable>()

    /// 收藏中尚未加入当前收藏夹的图片，顺序与收藏列表一致（最近收藏在前）。
    private var candidates: [Photo] = []
    /// 收藏列表是否为空，用于区分「没有收藏」与「收藏都已加入」两种空态。
    private var favoritesAreEmpty = true
    private var selectedIDs: Set<String> = []

    private let collectionView = UICollectionView(
        frame: .zero,
        collectionViewLayout: PhotoGridLayout.make()
    )
    private let overlayView = StateOverlayView()

    private let bottomBar = UIView()
    private let selectAllButton = UIButton(type: .system)

    private lazy var cancelButton = UIBarButtonItem(
        title: localized("common.cancel"),
        style: .plain,
        target: self,
        action: #selector(cancel)
    )
    private lazy var doneButton = UIBarButtonItem(
        title: localized("collections.picker.done"),
        style: .done,
        target: self,
        action: #selector(finish)
    )

    init(
        collectionID: String,
        store: any CollectionsStoring,
        favoritesStore: any FavoritesStoring,
        onAdded: @escaping (Int) -> Void
    ) {
        self.collectionID = collectionID
        self.store = store
        self.favoritesStore = favoritesStore
        self.onAdded = onAdded
        super.init(nibName: nil, bundle: nil)
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        title = localized("collections.picker.title")
        setupViews()
        setupBottomBar()
        setupNavigation()
        bindStores()
        reloadCandidates()
    }

    // MARK: - Setup

    private func setupNavigation() {
        cancelButton.accessibilityIdentifier = "cancelFavoritePicker"
        doneButton.accessibilityIdentifier = "addFavoritePicker"
        navigationItem.leftBarButtonItem = cancelButton
        navigationItem.rightBarButtonItem = doneButton
    }

    private func setupViews() {
        collectionView.backgroundColor = .clear
        collectionView.alwaysBounceVertical = true
        collectionView.dataSource = self
        collectionView.delegate = self
        collectionView.accessibilityIdentifier = "collection.favoritePicker"
        collectionView.register(PhotoCell.self, forCellWithReuseIdentifier: PhotoCell.reuseIdentifier)

        view.addSubview(collectionView)
        view.addSubview(overlayView)

        collectionView.snp.makeConstraints { make in
            make.edges.equalToSuperview()
        }

        overlayView.snp.makeConstraints { make in
            make.edges.equalToSuperview()
        }
    }

    private func setupBottomBar() {
        bottomBar.backgroundColor = AppTheme.cardBackground

        let divider = UIView()
        divider.backgroundColor = AppTheme.separator
        bottomBar.addSubview(divider)

        selectAllButton.titleLabel?.font = .appFont(
            size: 15,
            weight: .semibold,
            textStyle: .body,
            maximumPointSize: 20
        )
        selectAllButton.titleLabel?.adjustsFontForContentSizeCategory = true
        selectAllButton.setTitle(localized("collections.picker.selectAll"), for: .normal)
        selectAllButton.setTitleColor(AppTheme.accent, for: .normal)
        selectAllButton.setTitleColor(.systemGray3, for: .disabled)
        selectAllButton.accessibilityIdentifier = "selectAllFavoritePicker"
        selectAllButton.addTarget(self, action: #selector(toggleSelectAll), for: .touchUpInside)
        bottomBar.addSubview(selectAllButton)

        view.addSubview(bottomBar)

        divider.snp.makeConstraints { make in
            make.top.leading.trailing.equalToSuperview()
            make.height.equalTo(1 / UIScreen.main.scale)
        }

        bottomBar.snp.makeConstraints { make in
            make.leading.trailing.equalToSuperview()
            make.bottom.equalTo(view.safeAreaLayoutGuide)
            make.height.equalTo(56)
        }

        selectAllButton.snp.makeConstraints { make in
            make.leading.equalToSuperview().offset(20)
            make.centerY.equalToSuperview()
            make.trailing.lessThanOrEqualToSuperview().offset(-20)
        }

        collectionView.contentInset.bottom = 56
        collectionView.verticalScrollIndicatorInsets.bottom = 56
    }

    // MARK: - Data

    private func bindStores() {
        favoritesStore.favoritesPublisher
            .receive(on: RunLoop.main)
            .sink { [weak self] _ in
                self?.reloadCandidates()
            }
            .store(in: &cancellables)

        store.collectionsPublisher
            .receive(on: RunLoop.main)
            .sink { [weak self] _ in
                self?.reloadCandidates()
            }
            .store(in: &cancellables)
    }

    /// 重新计算候选图片：收藏减去当前收藏夹已包含的图片。
    private func reloadCandidates() {
        let addedIDs = Set(
            store.collections
                .first(where: { $0.id == collectionID })?
                .photos
                .map(\.id) ?? []
        )
        favoritesAreEmpty = favoritesStore.favorites.isEmpty
        candidates = favoritesStore.favorites.filter { !addedIDs.contains($0.id) }
        selectedIDs.formIntersection(Set(candidates.map(\.id)))

        collectionView.reloadData()
        updateControls()
        updateEmptyState()
    }

    private func updateEmptyState() {
        let isEmpty = candidates.isEmpty
        collectionView.isHidden = isEmpty
        bottomBar.isHidden = isEmpty

        guard isEmpty else {
            overlayView.hide()
            return
        }

        if favoritesAreEmpty {
            overlayView.showEmpty(
                title: localized("collections.picker.empty.title"),
                message: localized("collections.picker.empty.message"),
                icon: "heart"
            )
        } else {
            overlayView.showEmpty(
                title: localized("collections.picker.allAdded.title"),
                message: localized("collections.picker.allAdded.message"),
                icon: "checkmark.circle"
            )
        }
    }

    private func updateControls() {
        let isAllSelected = !candidates.isEmpty && selectedIDs.count == candidates.count
        selectAllButton.setTitle(
            localized(isAllSelected ? "collections.picker.deselectAll" : "collections.picker.selectAll"),
            for: .normal
        )
        selectAllButton.isEnabled = !candidates.isEmpty
        doneButton.title = selectedIDs.isEmpty
            ? localized("collections.picker.done")
            : localized("collections.picker.doneCount", selectedIDs.count)
        doneButton.isEnabled = !selectedIDs.isEmpty
    }

    // MARK: - Actions

    private func toggleSelection(of photo: Photo) {
        if selectedIDs.contains(photo.id) {
            selectedIDs.remove(photo.id)
        } else {
            selectedIDs.insert(photo.id)
        }
        UISelectionFeedbackGenerator().selectionChanged()

        if let index = candidates.firstIndex(where: { $0.id == photo.id }) {
            collectionView.reloadItems(at: [IndexPath(item: index, section: 0)])
        }
        updateControls()
    }

    @objc private func toggleSelectAll() {
        if selectedIDs.count == candidates.count {
            selectedIDs.removeAll()
        } else {
            selectedIDs = Set(candidates.map(\.id))
        }
        collectionView.reloadData()
        updateControls()
    }

    @objc private func cancel() {
        dismiss(animated: true)
    }

    @objc private func finish() {
        let photosToAdd = candidates.filter { selectedIDs.contains($0.id) }
        guard !photosToAdd.isEmpty else { return }

        photosToAdd.forEach { store.add($0, to: collectionID) }
        selectedIDs.removeAll()
        UINotificationFeedbackGenerator().notificationOccurred(.success)

        // 等 dismiss 动画结束再回调，调用方的提示条才能落在收藏夹详情页上。
        let completion = onAdded
        dismiss(animated: true) {
            completion(photosToAdd.count)
        }
    }
}

extension CollectionPhotoPickerViewController: UICollectionViewDataSource {

    func collectionView(_ collectionView: UICollectionView, numberOfItemsInSection section: Int) -> Int {
        candidates.count
    }

    func collectionView(
        _ collectionView: UICollectionView,
        cellForItemAt indexPath: IndexPath
    ) -> UICollectionViewCell {
        guard
            let cell = collectionView.dequeueReusableCell(
                withReuseIdentifier: PhotoCell.reuseIdentifier,
                for: indexPath
            ) as? PhotoCell,
            candidates.indices.contains(indexPath.item)
        else {
            return UICollectionViewCell()
        }

        let photo = candidates[indexPath.item]
        // 候选图片全部来自收藏，因此固定展示收藏态，同时保留选择勾选标记。
        cell.configure(with: photo, isFavorite: true)
        cell.setSelecting(
            true,
            selected: selectedIDs.contains(photo.id),
            keepsFavoriteButtonVisible: true
        )
        cell.onFavoriteTapped = nil
        return cell
    }
}

extension CollectionPhotoPickerViewController: UICollectionViewDelegate {

    func collectionView(_ collectionView: UICollectionView, didSelectItemAt indexPath: IndexPath) {
        collectionView.deselectItem(at: indexPath, animated: true)
        guard candidates.indices.contains(indexPath.item) else { return }
        toggleSelection(of: candidates[indexPath.item])
    }
}
