import Combine
import SnapKit
import UIKit

/// 浏览历史页：按自然日分组展示浏览过的图片，支持下钻详情、移除单条与清空全部。
final class BrowsingHistoryViewController: BaseViewController {

    private let store: any BrowsingHistoryStoring
    private let favoritesStore: any FavoritesStoring
    private var cancellables = Set<AnyCancellable>()
    private var days: [BrowsingHistoryDay] = []

    private let collectionView = UICollectionView(
        frame: .zero,
        collectionViewLayout: PhotoGridLayout.make(showsSectionHeader: true)
    )
    private let overlayView = StateOverlayView()
    private lazy var densityMenu = GridDensityMenuController { [weak self] density in
        self?.applyGridDensity(density)
    }

    private lazy var clearButton = UIBarButtonItem(
        title: localized("history.clear"),
        style: .plain,
        target: self,
        action: #selector(confirmClear)
    )

    init(
        store: any BrowsingHistoryStoring = BrowsingHistoryStore.shared,
        favoritesStore: any FavoritesStoring = FavoritesStore.shared
    ) {
        self.store = store
        self.favoritesStore = favoritesStore
        super.init(nibName: nil, bundle: nil)
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        title = localized("tab.history")
        navigationItem.largeTitleDisplayMode = .always
        setupViews()
        bindStore()
        bindFavorites()
        render(store.entries)
    }

    private func setupViews() {
        clearButton.accessibilityIdentifier = "clearHistory"

        collectionView.backgroundColor = .clear
        collectionView.alwaysBounceVertical = true
        collectionView.dataSource = self
        collectionView.delegate = self
        collectionView.register(PhotoCell.self, forCellWithReuseIdentifier: PhotoCell.reuseIdentifier)
        collectionView.register(
            HistorySectionHeaderView.self,
            forSupplementaryViewOfKind: UICollectionView.elementKindSectionHeader,
            withReuseIdentifier: HistorySectionHeaderView.reuseIdentifier
        )

        view.addSubview(collectionView)
        view.addSubview(overlayView)

        collectionView.snp.makeConstraints { make in
            make.edges.equalToSuperview()
        }

        overlayView.snp.makeConstraints { make in
            make.edges.equalToSuperview()
        }
    }

    private func bindStore() {
        store.entriesPublisher
            .receive(on: RunLoop.main)
            .sink { [weak self] entries in
                self?.render(entries)
            }
            .store(in: &cancellables)
    }

    private func bindFavorites() {
        favoritesStore.favoritesPublisher
            .receive(on: RunLoop.main)
            .sink { [weak self] _ in
                self?.refreshVisibleFavoriteStates()
            }
            .store(in: &cancellables)
    }

    private func refreshVisibleFavoriteStates() {
        for indexPath in collectionView.indexPathsForVisibleItems {
            guard
                let photo = photo(at: indexPath),
                let cell = collectionView.cellForItem(at: indexPath) as? PhotoCell
            else { continue }
            cell.applyFavoriteState(favoritesStore.isFavorite(photo.id))
        }
    }

    private func photo(at indexPath: IndexPath) -> Photo? {
        guard
            days.indices.contains(indexPath.section),
            days[indexPath.section].entries.indices.contains(indexPath.item)
        else { return nil }
        return days[indexPath.section].entries[indexPath.item].photo
    }

    private func render(_ entries: [BrowsingHistoryEntry]) {
        days = BrowsingHistoryGrouping.group(entries)
        collectionView.reloadData()
        navigationItem.rightBarButtonItems = entries.isEmpty
            ? [densityMenu.item]
            : [densityMenu.item, clearButton]

        if entries.isEmpty {
            overlayView.showEmpty(
                title: localized("history.empty.title"),
                message: localized("history.empty.message"),
                icon: "clock.arrow.circlepath"
            )
        } else {
            overlayView.hide()
        }
    }

    private func applyGridDensity(_ density: PhotoGridDensity) {
        collectionView.setCollectionViewLayout(
            PhotoGridLayout.make(columns: density.columns, showsSectionHeader: true),
            animated: false
        )
    }

    @objc private func confirmClear() {
        guard !days.isEmpty else { return }
        let alert = UIAlertController(
            title: localized("history.clear.confirmTitle"),
            message: localized("history.clear.confirmMessage"),
            preferredStyle: .alert
        )
        alert.addAction(UIAlertAction(title: localized("common.cancel"), style: .cancel))
        alert.addAction(UIAlertAction(title: localized("history.clear.confirm"), style: .destructive) { [weak self] _ in
            self?.store.clear()
        })
        present(alert, animated: true)
    }
}

extension BrowsingHistoryViewController: UICollectionViewDataSource {

    func numberOfSections(in collectionView: UICollectionView) -> Int {
        days.count
    }

    func collectionView(_ collectionView: UICollectionView, numberOfItemsInSection section: Int) -> Int {
        days[section].entries.count
    }

    func collectionView(
        _ collectionView: UICollectionView,
        viewForSupplementaryElementOfKind kind: String,
        at indexPath: IndexPath
    ) -> UICollectionReusableView {
        guard
            kind == UICollectionView.elementKindSectionHeader,
            let header = collectionView.dequeueReusableSupplementaryView(
                ofKind: kind,
                withReuseIdentifier: HistorySectionHeaderView.reuseIdentifier,
                for: indexPath
            ) as? HistorySectionHeaderView
        else {
            return UICollectionReusableView()
        }

        header.configure(title: BrowsingHistoryGrouping.title(for: days[indexPath.section].date))
        return header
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
            let photo = photo(at: indexPath)
        else {
            return UICollectionViewCell()
        }

        cell.configure(with: photo, isFavorite: favoritesStore.isFavorite(photo.id))
        cell.onFavoriteTapped = { [weak self] tapped in
            UIImpactFeedbackGenerator(style: .light).impactOccurred()
            self?.favoritesStore.toggle(tapped)
        }
        return cell
    }
}

extension BrowsingHistoryViewController: UICollectionViewDelegate {

    func collectionView(_ collectionView: UICollectionView, didSelectItemAt indexPath: IndexPath) {
        collectionView.deselectItem(at: indexPath, animated: true)
        guard let photo = photo(at: indexPath) else { return }
        let contextPhotos = days.flatMap { $0.entries.map(\.photo) }
        navigationController?.pushViewController(
            PhotoDetailViewController(
                photo: photo,
                favoritesStore: favoritesStore,
                contextPhotos: contextPhotos
            ),
            animated: true
        )
    }

    func collectionView(
        _ collectionView: UICollectionView,
        contextMenuConfigurationForItemAt indexPath: IndexPath,
        point: CGPoint
    ) -> UIContextMenuConfiguration? {
        guard let photo = photo(at: indexPath) else { return nil }
        return UIContextMenuConfiguration(identifier: nil, previewProvider: nil) { [weak self] _ in
            let remove = UIAction(
                title: localized("history.remove"),
                image: UIImage(systemName: "clock.badge.xmark"),
                attributes: .destructive
            ) { _ in
                self?.store.remove(photo.id)
            }
            return UIMenu(children: [remove])
        }
    }
}

/// 历史页日期分区标题，例如「今天」「昨天」或具体日期。
private final class HistorySectionHeaderView: UICollectionReusableView {

    static let reuseIdentifier = "HistorySectionHeaderView"

    private let titleLabel = UILabel()

    override init(frame: CGRect) {
        super.init(frame: frame)

        titleLabel.font = .appFont(
            size: 17,
            weight: .semibold,
            textStyle: .headline,
            maximumPointSize: 22
        )
        titleLabel.adjustsFontForContentSizeCategory = true
        titleLabel.textColor = AppTheme.primaryText

        addSubview(titleLabel)
        titleLabel.snp.makeConstraints { make in
            make.leading.equalToSuperview().offset(16)
            make.trailing.lessThanOrEqualToSuperview().offset(-16)
            make.centerY.equalToSuperview()
        }
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    func configure(title: String) {
        titleLabel.text = title
    }
}
