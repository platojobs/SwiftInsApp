import Combine
import SnapKit
import UIKit

final class PhotoListViewController: BaseViewController {

    private let viewModel: PhotoListViewModel
    private let favoritesStore: any FavoritesStoring
    private let collectionsStore: any CollectionsStoring
    private let exportService: any PhotoExporting
    private var cancellables = Set<AnyCancellable>()
    private var isExporting = false
    private let toast = FeedbackToast()

    private let collectionView = UICollectionView(
        frame: .zero,
        collectionViewLayout: PhotoGridLayout.make()
    )
    private let refreshControl = UIRefreshControl()
    private let overlayView = StateOverlayView()
    private lazy var densityMenu = GridDensityMenuController { [weak self] density in
        self?.applyGridDensity(density)
    }
    private let footerSpinner = UIActivityIndicatorView(style: .medium)
    private let footerRetryButton = UIButton(type: .system)

    init(
        viewModel: PhotoListViewModel? = nil,
        favoritesStore: any FavoritesStoring = FavoritesStore.shared,
        collectionsStore: any CollectionsStoring = CollectionsStore.shared,
        exportService: any PhotoExporting = PhotoExportService()
    ) {
        self.viewModel = viewModel ?? PhotoListViewModel()
        self.favoritesStore = favoritesStore
        self.collectionsStore = collectionsStore
        self.exportService = exportService
        super.init(nibName: nil, bundle: nil)
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        setupNavigation()
        setupViews()
        bindViewModel()
        bindFavorites()
        viewModel.loadInitial()
    }

    private func setupNavigation() {
        title = localized("tab.gallery")
        navigationItem.largeTitleDisplayMode = .always
        navigationItem.rightBarButtonItem = densityMenu.item
    }

    private func applyGridDensity(_ density: PhotoGridDensity) {
        collectionView.setCollectionViewLayout(
            PhotoGridLayout.make(columns: density.columns),
            animated: false
        )
    }

    private func setupViews() {
        collectionView.backgroundColor = .clear
        collectionView.alwaysBounceVertical = true
        collectionView.dataSource = self
        collectionView.delegate = self
        collectionView.register(PhotoCell.self, forCellWithReuseIdentifier: PhotoCell.reuseIdentifier)

        refreshControl.tintColor = AppTheme.accent
        refreshControl.addTarget(self, action: #selector(handleRefresh), for: .valueChanged)
        collectionView.refreshControl = refreshControl

        footerSpinner.hidesWhenStopped = true
        footerSpinner.color = AppTheme.secondaryText

        var retryConfiguration = UIButton.Configuration.plain()
        retryConfiguration.title = localized("photos.loadMore.retry")
        retryConfiguration.baseForegroundColor = AppTheme.accent
        retryConfiguration.titleTextAttributesTransformer = UIConfigurationTextAttributesTransformer { incoming in
            var outgoing = incoming
            outgoing.font = .appFont(
                size: 13,
                weight: .medium,
                textStyle: .footnote,
                maximumPointSize: 18
            )
            return outgoing
        }
        footerRetryButton.configuration = retryConfiguration
        footerRetryButton.accessibilityIdentifier = "photos.loadMore.retry"
        footerRetryButton.isHidden = true
        footerRetryButton.addTarget(self, action: #selector(handleRetryLoadMore), for: .touchUpInside)

        overlayView.onRetry = { [weak self] in
            self?.viewModel.reload()
        }

        view.addSubview(collectionView)
        view.addSubview(overlayView)
        view.addSubview(footerSpinner)
        view.addSubview(footerRetryButton)

        collectionView.snp.makeConstraints { make in
            make.edges.equalToSuperview()
        }

        overlayView.snp.makeConstraints { make in
            make.edges.equalToSuperview()
        }

        footerSpinner.snp.makeConstraints { make in
            make.centerX.equalToSuperview()
            make.bottom.equalTo(view.safeAreaLayoutGuide.snp.bottom).offset(-8)
        }

        footerRetryButton.snp.makeConstraints { make in
            make.centerX.equalToSuperview()
            make.bottom.equalTo(view.safeAreaLayoutGuide.snp.bottom).offset(-8)
        }
    }

    private func bindViewModel() {
        viewModel.$photos
            .receive(on: RunLoop.main)
            .sink { [weak self] _ in
                self?.collectionView.reloadData()
            }
            .store(in: &cancellables)

        viewModel.$state
            .receive(on: RunLoop.main)
            .sink { [weak self] state in
                self?.render(state)
            }
            .store(in: &cancellables)

        viewModel.$isRefreshing
            .receive(on: RunLoop.main)
            .sink { [weak self] isRefreshing in
                guard let self, !isRefreshing else { return }
                self.refreshControl.endRefreshing()
            }
            .store(in: &cancellables)

        viewModel.$isLoadingMore
            .receive(on: RunLoop.main)
            .sink { [weak self] isLoadingMore in
                guard let self else { return }
                if isLoadingMore {
                    self.footerSpinner.startAnimating()
                } else {
                    self.footerSpinner.stopAnimating()
                }
                self.updateFooterInset()
            }
            .store(in: &cancellables)

        viewModel.$loadMoreErrorMessage
            .receive(on: RunLoop.main)
            .sink { [weak self] message in
                guard let self else { return }
                self.footerRetryButton.isHidden = message == nil
                self.updateFooterInset()
            }
            .store(in: &cancellables)

        viewModel.$refreshErrorMessage
            .receive(on: RunLoop.main)
            .compactMap { $0 }
            .sink { [weak self] message in
                self?.presentRefreshError(message)
            }
            .store(in: &cancellables)
    }

    /// 底部出现加载指示或重试按钮时预留空间，避免盖住最后一行卡片并拦截点击。
    private func updateFooterInset() {
        let hasFooter = viewModel.isLoadingMore || viewModel.loadMoreErrorMessage != nil
        let bottom: CGFloat = hasFooter ? 56 : 0
        guard collectionView.contentInset.bottom != bottom else { return }
        collectionView.contentInset.bottom = bottom
    }

    private func presentRefreshError(_ message: String) {
        guard presentedViewController == nil else { return }
        viewModel.clearRefreshError()

        let alert = UIAlertController(
            title: localized("photos.refreshFailed.title"),
            message: message,
            preferredStyle: .alert
        )
        alert.addAction(UIAlertAction(title: localized("common.ok"), style: .cancel))
        present(alert, animated: true)
    }

    private func render(_ state: PhotoListViewModel.ViewState) {
        switch state {
        case .idle, .loading:
            overlayView.showLoading()
        case .loaded:
            overlayView.hide()
        case .empty:
            overlayView.showEmpty(
                title: localized("photos.empty.title"),
                message: localized("photos.empty.message")
            )
        case .failed(let message):
            overlayView.showError(message: message)
        }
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
                indexPath.item < viewModel.photos.count,
                let cell = collectionView.cellForItem(at: indexPath) as? PhotoCell
            else { continue }
            cell.applyFavoriteState(favoritesStore.isFavorite(viewModel.photos[indexPath.item].id))
        }
    }

    private func toggleFavorite(_ photo: Photo) {
        UIImpactFeedbackGenerator(style: .light).impactOccurred()
        favoritesStore.toggle(photo)
    }

    @objc private func handleRefresh() {
        Task { [weak self] in
            await self?.viewModel.refresh()
        }
    }

    @objc private func handleRetryLoadMore() {
        viewModel.retryLoadMore()
    }
}

extension PhotoListViewController: UICollectionViewDataSource {

    func collectionView(_ collectionView: UICollectionView, numberOfItemsInSection section: Int) -> Int {
        viewModel.photos.count
    }

    func collectionView(
        _ collectionView: UICollectionView,
        cellForItemAt indexPath: IndexPath
    ) -> UICollectionViewCell {
        guard let cell = collectionView.dequeueReusableCell(
            withReuseIdentifier: PhotoCell.reuseIdentifier,
            for: indexPath
        ) as? PhotoCell else {
            return UICollectionViewCell()
        }
        cell.configure(
            with: viewModel.photos[indexPath.item],
            isFavorite: favoritesStore.isFavorite(viewModel.photos[indexPath.item].id)
        )
        cell.onFavoriteTapped = { [weak self] photo in
            self?.toggleFavorite(photo)
        }
        return cell
    }
}

extension PhotoListViewController: UICollectionViewDelegate {

    func collectionView(_ collectionView: UICollectionView, didSelectItemAt indexPath: IndexPath) {
        collectionView.deselectItem(at: indexPath, animated: true)
        let photo = viewModel.photos[indexPath.item]
        navigationController?.pushViewController(
            PhotoDetailViewController(
                photo: photo,
                favoritesStore: favoritesStore,
                collectionsStore: collectionsStore,
                contextPhotos: viewModel.photos
            ),
            animated: true
        )
    }

    /// 长按网格快捷操作：收藏 / 取消收藏，或直接加入收藏夹。
    func collectionView(
        _ collectionView: UICollectionView,
        contextMenuConfigurationForItemAt indexPath: IndexPath,
        point: CGPoint
    ) -> UIContextMenuConfiguration? {
        guard viewModel.photos.indices.contains(indexPath.item) else { return nil }
        let photo = viewModel.photos[indexPath.item]

        return UIContextMenuConfiguration(identifier: nil, previewProvider: nil) { [weak self] _ in
            guard let self else { return nil }

            let isFavorite = self.favoritesStore.isFavorite(photo.id)
            let favorite = UIAction(
                title: localized(isFavorite ? "common.unfavorite" : "common.favorite"),
                image: UIImage(systemName: isFavorite ? "heart.slash" : "heart")
            ) { _ in
                self.toggleFavorite(photo)
            }

            let addToCollection = UIAction(
                title: localized("collections.addPhoto"),
                image: UIImage(systemName: "folder.badge.plus")
            ) { _ in
                CollectionPicker.present(
                    from: self,
                    photo: photo,
                    store: self.collectionsStore
                ) { collection in
                    self.toast.show(
                        localized("collections.added", collection.name),
                        in: self.view
                    )
                }
            }

            let save = UIAction(
                title: localized("detail.save"),
                image: UIImage(systemName: "square.and.arrow.down")
            ) { _ in
                self.saveToLibrary(photo)
            }

            let share = UIAction(
                title: localized("common.share"),
                image: UIImage(systemName: "square.and.arrow.up")
            ) { _ in
                self.share(photo)
            }

            return UIMenu(children: [favorite, addToCollection, save, share])
        }
    }

    /// 直接从网格保存原图到相册，提示条展示进度与结果。
    private func saveToLibrary(_ photo: Photo) {
        guard !isExporting else { return }
        isExporting = true
        toast.show(localized("detail.saving"), in: view, duration: 30)

        Task { [weak self] in
            guard let self else { return }
            defer { self.isExporting = false }

            do {
                let image = try await self.exportService.downloadOriginal(for: photo)
                try await self.exportService.saveToPhotoLibrary(image)
                self.toast.show(localized("detail.saved"), in: self.view)
            } catch {
                self.toast.isHidden = true
                self.presentExportError(error)
            }
        }
    }

    /// 直接从网格分享原图：下载完成后弹出系统分享面板。
    private func share(_ photo: Photo) {
        guard !isExporting else { return }
        isExporting = true

        Task { [weak self] in
            guard let self else { return }
            defer { self.isExporting = false }

            do {
                let image = try await self.exportService.downloadOriginal(for: photo)
                let controller = UIActivityViewController(
                    activityItems: [image],
                    applicationActivities: nil
                )
                controller.popoverPresentationController?.sourceView = self.view
                controller.popoverPresentationController?.sourceRect = self.view.bounds
                self.present(controller, animated: true)
            } catch {
                self.presentExportError(error)
            }
        }
    }

    /// 导出失败提示：权限被拒时额外提供「去设置」入口。
    private func presentExportError(_ error: Error) {
        let message = (error as? LocalizedError)?.errorDescription ?? error.localizedDescription
        let alert = UIAlertController(
            title: localized("common.actionFailed"),
            message: message,
            preferredStyle: .alert
        )

        if let exportError = error as? PhotoExportError, case .permissionDenied = exportError {
            alert.addAction(UIAlertAction(title: localized("common.settings"), style: .default) { _ in
                guard let url = URL(string: UIApplication.openSettingsURLString) else { return }
                UIApplication.shared.open(url)
            })
        }

        alert.addAction(UIAlertAction(title: localized("common.ok"), style: .cancel))
        present(alert, animated: true)
    }

    func collectionView(
        _ collectionView: UICollectionView,
        willDisplay cell: UICollectionViewCell,
        forItemAt indexPath: IndexPath
    ) {
        viewModel.loadMoreIfNeeded(at: indexPath.item)
    }
}
