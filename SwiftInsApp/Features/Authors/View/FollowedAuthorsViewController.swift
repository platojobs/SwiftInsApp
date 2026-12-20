import Combine
import Kingfisher
import SnapKit
import UIKit

/// 关注作者页：列出关注的作者，点按进入其作品页，左滑或长按可取消关注。
final class FollowedAuthorsViewController: BaseViewController {

    private let viewModel: FollowedAuthorsViewModel
    private let favoritesStore: any FavoritesStoring
    private let collectionsStore: any CollectionsStoring
    private var cancellables = Set<AnyCancellable>()
    private let toast = FeedbackToast()

    private let tableView = UITableView(frame: .zero, style: .plain)
    private let overlayView = StateOverlayView()

    init(
        viewModel: FollowedAuthorsViewModel? = nil,
        favoritesStore: any FavoritesStoring = FavoritesStore.shared,
        collectionsStore: any CollectionsStoring = CollectionsStore.shared
    ) {
        self.viewModel = viewModel ?? FollowedAuthorsViewModel()
        self.favoritesStore = favoritesStore
        self.collectionsStore = collectionsStore
        super.init(nibName: nil, bundle: nil)
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        title = localized("authors.followed.title")
        setupViews()
        bindViewModel()
        render(viewModel.state)
        viewModel.load()
    }

    private func setupViews() {
        tableView.backgroundColor = .clear
        tableView.alwaysBounceVertical = true
        tableView.rowHeight = 80
        tableView.separatorInset = UIEdgeInsets(top: 0, left: 88, bottom: 0, right: 20)
        tableView.dataSource = self
        tableView.delegate = self
        tableView.accessibilityIdentifier = "followedAuthors.list"
        tableView.register(
            FollowedAuthorCell.self,
            forCellReuseIdentifier: FollowedAuthorCell.reuseIdentifier
        )

        overlayView.onRetry = { [weak self] in
            self?.viewModel.load()
        }

        view.addSubview(tableView)
        view.addSubview(overlayView)
        view.addSubview(toast)

        tableView.snp.makeConstraints { make in
            make.edges.equalToSuperview()
        }

        overlayView.snp.makeConstraints { make in
            make.edges.equalToSuperview()
        }

        toast.snp.makeConstraints { make in
            make.centerX.equalToSuperview()
            make.bottom.equalTo(view.safeAreaLayoutGuide).offset(-24)
            make.leading.greaterThanOrEqualTo(view.safeAreaLayoutGuide).offset(20)
            make.trailing.lessThanOrEqualTo(view.safeAreaLayoutGuide).offset(-20)
        }
    }

    private func bindViewModel() {
        viewModel.$rows
            .receive(on: RunLoop.main)
            .sink { [weak self] _ in
                self?.tableView.reloadData()
            }
            .store(in: &cancellables)

        viewModel.$state
            .receive(on: RunLoop.main)
            .sink { [weak self] state in
                self?.render(state)
            }
            .store(in: &cancellables)
    }

    private func render(_ state: FollowedAuthorsViewModel.ViewState) {
        switch state {
        case .idle, .loading:
            tableView.isHidden = true
            overlayView.showLoading()
        case .loaded:
            tableView.isHidden = false
            overlayView.hide()
        case .empty:
            tableView.isHidden = true
            overlayView.showEmpty(
                title: localized("authors.followed.empty.title"),
                message: localized("authors.followed.empty.message"),
                icon: "person.badge.plus",
                actionTitle: localized("authors.followed.browse"),
                onAction: { [weak self] in
                    self?.navigationController?.popViewController(animated: true)
                }
            )
        case .failed(let message):
            tableView.isHidden = true
            overlayView.showError(title: localized("authors.loadFailed"), message: message)
        }
    }

    private func unfollow(_ author: String) {
        viewModel.unfollow(author)
        UIImpactFeedbackGenerator(style: .light).impactOccurred()
        toast.show(localized("authors.unfollowed.toast", author), in: view)
    }

    private func openAuthor(named name: String) {
        navigationController?.pushViewController(
            AuthorPhotosViewController(
                author: name,
                photos: viewModel.photos(forAuthor: name),
                favoritesStore: favoritesStore,
                collectionsStore: collectionsStore
            ),
            animated: true
        )
    }
}

extension FollowedAuthorsViewController: UITableViewDataSource {

    func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int {
        viewModel.rows.count
    }

    func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
        guard let cell = tableView.dequeueReusableCell(
            withIdentifier: FollowedAuthorCell.reuseIdentifier,
            for: indexPath
        ) as? FollowedAuthorCell else {
            return UITableViewCell()
        }
        cell.configure(with: viewModel.rows[indexPath.row])
        return cell
    }
}

extension FollowedAuthorsViewController: UITableViewDelegate {

    func tableView(_ tableView: UITableView, didSelectRowAt indexPath: IndexPath) {
        tableView.deselectRow(at: indexPath, animated: true)
        guard viewModel.rows.indices.contains(indexPath.row) else { return }
        openAuthor(named: viewModel.rows[indexPath.row].name)
    }

    func tableView(
        _ tableView: UITableView,
        trailingSwipeActionsConfigurationForRowAt indexPath: IndexPath
    ) -> UISwipeActionsConfiguration? {
        guard viewModel.rows.indices.contains(indexPath.row) else { return nil }
        let author = viewModel.rows[indexPath.row].name

        let action = UIContextualAction(style: .destructive, title: localized("authors.unfollow")) {
            [weak self] _, _, completion in
            self?.unfollow(author)
            completion(true)
        }
        action.image = UIImage(systemName: "person.badge.minus")
        return UISwipeActionsConfiguration(actions: [action])
    }

    /// 长按取消关注：与左滑一致的入口，方便单手操作。
    func tableView(
        _ tableView: UITableView,
        contextMenuConfigurationForRowAt indexPath: IndexPath,
        point: CGPoint
    ) -> UIContextMenuConfiguration? {
        guard viewModel.rows.indices.contains(indexPath.row) else { return nil }
        let author = viewModel.rows[indexPath.row].name

        return UIContextMenuConfiguration(identifier: nil, previewProvider: nil) { [weak self] _ in
            let unfollow = UIAction(
                title: localized("authors.unfollow"),
                image: UIImage(systemName: "person.badge.minus"),
                attributes: .destructive
            ) { _ in
                self?.unfollow(author)
            }
            return UIMenu(children: [unfollow])
        }
    }
}

/// 关注作者行：封面、作者名与作品数量；没有目录数据时只展示作者名。
private final class FollowedAuthorCell: UITableViewCell {

    static let reuseIdentifier = "FollowedAuthorCell"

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

    func configure(with row: FollowedAuthorRow) {
        nameLabel.text = row.name
        countLabel.text = row.photoCount > 0
            ? localized("authors.row.count", row.photoCount)
            : nil
        if let coverURL = row.coverPhoto?.thumbnailURL {
            coverView.kf.setImage(with: coverURL, options: [.transition(.fade(0.2))])
        } else {
            coverView.image = UIImage(systemName: "person.fill")
        }

        isAccessibilityElement = true
        accessibilityLabel = row.name
        accessibilityValue = countLabel.text
        accessibilityTraits = .button
    }

    private func setup() {
        backgroundColor = .clear
        selectionStyle = .default
        accessoryType = .disclosureIndicator

        coverView.contentMode = .scaleAspectFill
        coverView.clipsToBounds = true
        coverView.backgroundColor = AppTheme.cardBackground
        coverView.tintColor = AppTheme.tertiaryText
        coverView.layer.cornerRadius = 12
        coverView.layer.cornerCurve = .continuous
        coverView.kf.indicatorType = .activity

        nameLabel.font = .appFont(
            size: 16,
            weight: .semibold,
            textStyle: .headline,
            maximumPointSize: 22
        )
        nameLabel.adjustsFontForContentSizeCategory = true
        nameLabel.textColor = AppTheme.primaryText
        nameLabel.lineBreakMode = .byTruncatingTail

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
            make.width.height.equalTo(56)
        }

        nameLabel.snp.makeConstraints { make in
            make.leading.equalTo(coverView.snp.trailing).offset(12)
            make.trailing.equalToSuperview().offset(-20)
            make.top.equalToSuperview().offset(17)
        }

        countLabel.snp.makeConstraints { make in
            make.leading.equalTo(nameLabel)
            make.trailing.equalTo(nameLabel)
            make.top.equalTo(nameLabel.snp.bottom).offset(3)
        }
    }
}
