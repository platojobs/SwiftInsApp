import Combine
import SnapKit
import UIKit

/// 收藏夹封面选择器：从收藏夹里挑一张图片作为列表封面，也可以恢复默认的「自动（第一张）」。
final class CollectionCoverPickerViewController: BaseViewController {

    private let collectionID: String
    private let store: any CollectionsStoring
    /// 选定封面后的回调，参数为更新后的收藏夹；在 dismiss 动画结束后触发。
    private let onUpdated: (PhotoCollection) -> Void
    private var cancellables = Set<AnyCancellable>()

    private var photos: [Photo] = []
    /// 当前实际展示的封面图片，用于给对应格子打勾。
    private var currentCoverID: String?
    /// 是否使用自动封面，决定「自动（第一张）」一栏的勾选状态。
    private var usesAutomaticCover = true

    private let autoButton = UIButton(type: .system)
    private let overlayView = StateOverlayView()
    private let collectionView = UICollectionView(
        frame: .zero,
        collectionViewLayout: PhotoGridLayout.make()
    )

    private lazy var cancelButton = UIBarButtonItem(
        title: localized("common.cancel"),
        style: .plain,
        target: self,
        action: #selector(cancel)
    )

    init(
        collectionID: String,
        store: any CollectionsStoring,
        onUpdated: @escaping (PhotoCollection) -> Void
    ) {
        self.collectionID = collectionID
        self.store = store
        self.onUpdated = onUpdated
        super.init(nibName: nil, bundle: nil)
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        title = localized("collections.cover.title")
        cancelButton.accessibilityIdentifier = "cancelCoverPicker"
        navigationItem.leftBarButtonItem = cancelButton

        setupAutoButton()
        setupViews()
        bindStore()
        render()
    }

    // MARK: - Setup

    private func setupAutoButton() {
        autoButton.contentHorizontalAlignment = .leading
        autoButton.accessibilityIdentifier = "coverAuto"
        autoButton.addTarget(self, action: #selector(applyAutomaticCover), for: .touchUpInside)

        view.addSubview(autoButton)
        autoButton.snp.makeConstraints { make in
            make.top.equalTo(view.safeAreaLayoutGuide)
            make.leading.trailing.equalToSuperview().inset(20)
            make.height.equalTo(52)
        }
    }

    private func setupViews() {
        collectionView.backgroundColor = .clear
        collectionView.alwaysBounceVertical = true
        collectionView.dataSource = self
        collectionView.delegate = self
        collectionView.accessibilityIdentifier = "cover.photos"
        collectionView.register(PhotoCell.self, forCellWithReuseIdentifier: PhotoCell.reuseIdentifier)

        view.addSubview(collectionView)
        view.addSubview(overlayView)

        collectionView.snp.makeConstraints { make in
            make.top.equalTo(autoButton.snp.bottom).offset(12)
            make.leading.trailing.bottom.equalToSuperview()
        }

        overlayView.snp.makeConstraints { make in
            make.edges.equalTo(collectionView)
        }
    }

    private func bindStore() {
        store.collectionsPublisher
            .receive(on: RunLoop.main)
            .sink { [weak self] _ in
                self?.render()
            }
            .store(in: &cancellables)
    }

    // MARK: - Data

    private func render() {
        guard let collection = store.collections.first(where: { $0.id == collectionID }) else {
            // 收藏夹在别处被删除时直接关闭，避免停留在无内容的选择页。
            dismiss(animated: true)
            return
        }

        photos = collection.photos
        usesAutomaticCover = collection.coverPhotoID == nil
        currentCoverID = collection.coverPhoto?.id

        updateAutoButton()
        collectionView.reloadData()
        updateEmptyState()
    }

    private func updateAutoButton() {
        var configuration = UIButton.Configuration.plain()
        configuration.title = localized("collections.cover.auto")
        configuration.image = UIImage(
            systemName: usesAutomaticCover ? "checkmark.circle.fill" : "circle",
            withConfiguration: UIImage.SymbolConfiguration(pointSize: 16, weight: .semibold)
        )
        configuration.imagePlacement = .trailing
        configuration.imagePadding = 8
        configuration.baseForegroundColor = usesAutomaticCover ? AppTheme.accent : AppTheme.secondaryText
        configuration.contentInsets = .zero
        configuration.titleTextAttributesTransformer = UIConfigurationTextAttributesTransformer { incoming in
            var outgoing = incoming
            outgoing.font = .appFont(
                size: 15,
                weight: .medium,
                textStyle: .body,
                maximumPointSize: 20
            )
            return outgoing
        }
        autoButton.configuration = configuration
        autoButton.isEnabled = !photos.isEmpty
        autoButton.accessibilityValue = localized(
            usesAutomaticCover ? "collections.cover.selected" : "collections.cover.notSelected"
        )
    }

    private func updateEmptyState() {
        let isEmpty = photos.isEmpty
        collectionView.isHidden = isEmpty

        guard isEmpty else {
            overlayView.hide()
            return
        }

        overlayView.showEmpty(
            title: localized("collections.cover.empty.title"),
            message: localized("collections.cover.empty.message"),
            icon: "photo.on.rectangle"
        )
    }

    // MARK: - Actions

    @objc private func applyAutomaticCover() {
        store.setCover(photoID: nil, in: collectionID)
        finish()
    }

    private func applyCover(_ photo: Photo) {
        store.setCover(photoID: photo.id, in: collectionID)
        finish()
    }

    /// 先关闭选择页再回调，提示条才能落在收藏夹列表上。
    private func finish() {
        guard let collection = store.collections.first(where: { $0.id == collectionID }) else {
            dismiss(animated: true)
            return
        }
        UISelectionFeedbackGenerator().selectionChanged()
        let completion = onUpdated
        dismiss(animated: true) {
            completion(collection)
        }
    }

    @objc private func cancel() {
        dismiss(animated: true)
    }
}

extension CollectionCoverPickerViewController: UICollectionViewDataSource {

    func collectionView(_ collectionView: UICollectionView, numberOfItemsInSection section: Int) -> Int {
        photos.count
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
            photos.indices.contains(indexPath.item)
        else {
            return UICollectionViewCell()
        }

        let photo = photos[indexPath.item]
        // 选择页里勾选态用于标注当前封面，收藏态与心形按钮都无关，直接隐藏。
        cell.configure(with: photo, isFavorite: false)
        cell.setSelecting(true, selected: photo.id == currentCoverID)
        cell.onFavoriteTapped = nil
        return cell
    }
}

extension CollectionCoverPickerViewController: UICollectionViewDelegate {

    func collectionView(_ collectionView: UICollectionView, didSelectItemAt indexPath: IndexPath) {
        collectionView.deselectItem(at: indexPath, animated: true)
        guard photos.indices.contains(indexPath.item) else { return }
        applyCover(photos[indexPath.item])
    }
}
