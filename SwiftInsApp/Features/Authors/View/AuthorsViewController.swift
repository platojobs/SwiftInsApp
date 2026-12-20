import Combine
import Kingfisher
import SnapKit
import UIKit

/// 作者目录页：可搜索全部作者，点按进入该作者的作品网格。
final class AuthorsViewController: BaseViewController {

    private let viewModel: AuthorsViewModel
    private let favoritesStore: any FavoritesStoring
    private let collectionsStore: any CollectionsStoring
    private var cancellables = Set<AnyCancellable>()

    private let tableView = UITableView(frame: .zero, style: .plain)
    private let overlayView = StateOverlayView()
    private let refreshControl = UIRefreshControl()
    private let searchController = UISearchController(searchResultsController: nil)
    private lazy var followedItem = UIBarButtonItem(
        title: localized("authors.followed.entry"),
        style: .plain,
        target: self,
        action: #selector(openFollowedAuthors)
    )

    init(
        viewModel: AuthorsViewModel? = nil,
        favoritesStore: (any FavoritesStoring)? = nil,
        collectionsStore: any CollectionsStoring = CollectionsStore.shared
    ) {
        self.viewModel = viewModel ?? AuthorsViewModel()
        self.favoritesStore = favoritesStore ?? FavoritesStore.shared
        self.collectionsStore = collectionsStore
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
        render(viewModel.state)
        viewModel.load()
    }

    private func setupNavigation() {
        title = localized("authors.title")
        navigationItem.largeTitleDisplayMode = .always

        searchController.searchResultsUpdater = self
        searchController.obscuresBackgroundDuringPresentation = false
        searchController.searchBar.placeholder = localized("authors.search.placeholder")
        searchController.searchBar.autocapitalizationType = .none
        searchController.searchBar.autocorrectionType = .no
        searchController.searchBar.searchTextField.returnKeyType = .search

        navigationItem.searchController = searchController
        navigationItem.hidesSearchBarWhenScrolling = false
        followedItem.accessibilityIdentifier = "authors.followed"
        navigationItem.rightBarButtonItem = followedItem
        definesPresentationContext = true
    }

    private func setupViews() {
        tableView.backgroundColor = .clear
        tableView.alwaysBounceVertical = true
        tableView.keyboardDismissMode = .onDrag
        tableView.rowHeight = 80
        tableView.separatorInset = UIEdgeInsets(top: 0, left: 88, bottom: 0, right: 20)
        tableView.dataSource = self
        tableView.delegate = self
        tableView.accessibilityIdentifier = "authors.list"
        tableView.register(AuthorRowCell.self, forCellReuseIdentifier: AuthorRowCell.reuseIdentifier)

        refreshControl.tintColor = AppTheme.accent
        refreshControl.addTarget(self, action: #selector(handleRefresh), for: .valueChanged)
        tableView.refreshControl = refreshControl

        overlayView.onRetry = { [weak self] in
            self?.viewModel.retry()
        }

        view.addSubview(tableView)
        view.addSubview(overlayView)

        tableView.snp.makeConstraints { make in
            make.edges.equalToSuperview()
        }

        overlayView.snp.makeConstraints { make in
            make.edges.equalToSuperview()
        }
    }

    private func bindViewModel() {
        viewModel.$authors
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

    @objc private func handleRefresh() {
        viewModel.reload()
    }

    private func render(_ state: AuthorsViewModel.ViewState) {
        if state != .loading {
            refreshControl.endRefreshing()
        }

        switch state {
        case .idle, .loading:
            tableView.isHidden = true
            overlayView.showLoading()
        case .loaded:
            tableView.isHidden = false
            overlayView.hide()
        case .empty:
            tableView.isHidden = true
            // 有关键词说明是过滤掉了全部作者，否则是目录本身为空。
            if viewModel.keyword.isEmpty {
                overlayView.showEmpty(
                    title: localized("authors.empty.title"),
                    message: localized("authors.empty.message"),
                    icon: "person.2"
                )
            } else {
                overlayView.showEmpty(
                    title: localized("authors.search.empty.title"),
                    message: localized("authors.search.empty.message"),
                    icon: "magnifyingglass"
                )
            }
        case .failed(let message):
            tableView.isHidden = true
            overlayView.showError(title: localized("authors.loadFailed"), message: message)
        }
    }

    private func openAuthor(_ summary: PhotoAuthorSummary) {
        navigationController?.pushViewController(
            AuthorPhotosViewController(
                author: summary.name,
                photos: viewModel.photos(forAuthor: summary.name),
                favoritesStore: favoritesStore,
                collectionsStore: collectionsStore
            ),
            animated: true
        )
    }

    /// 打开关注的作者：从这里可以直接回到作者目录继续关注其他人。
    @objc private func openFollowedAuthors() {
        navigationController?.pushViewController(
            FollowedAuthorsViewController(
                favoritesStore: favoritesStore,
                collectionsStore: collectionsStore
            ),
            animated: true
        )
    }
}

extension AuthorsViewController: UISearchResultsUpdating {

    func updateSearchResults(for searchController: UISearchController) {
        viewModel.updateKeyword(searchController.searchBar.text ?? "")
    }
}

extension AuthorsViewController: UITableViewDataSource {

    func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int {
        viewModel.authors.count
    }

    func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
        guard let cell = tableView.dequeueReusableCell(
            withIdentifier: AuthorRowCell.reuseIdentifier,
            for: indexPath
        ) as? AuthorRowCell else {
            return UITableViewCell()
        }
        cell.configure(with: viewModel.authors[indexPath.row])
        return cell
    }
}

extension AuthorsViewController: UITableViewDelegate {

    func tableView(_ tableView: UITableView, didSelectRowAt indexPath: IndexPath) {
        tableView.deselectRow(at: indexPath, animated: true)
        openAuthor(viewModel.authors[indexPath.row])
    }
}

/// 作者行：圆角封面、作者名与作品数量。
private final class AuthorRowCell: UITableViewCell {

    static let reuseIdentifier = "AuthorRowCell"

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

    func configure(with summary: PhotoAuthorSummary) {
        nameLabel.text = summary.name
        countLabel.text = localized("authors.row.count", summary.photoCount)
        coverView.kf.setImage(
            with: summary.coverPhoto.thumbnailURL,
            options: [.transition(.fade(0.2))]
        )

        isAccessibilityElement = true
        accessibilityLabel = summary.name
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
