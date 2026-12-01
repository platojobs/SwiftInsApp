import Combine
import Kingfisher
import SafariServices
import SnapKit
import UIKit

final class PhotoDetailViewController: BaseViewController {

    private let viewModel: PhotoDetailViewModel
    private let favoritesStore: any FavoritesStoring
    private var cancellables = Set<AnyCancellable>()

    private let imageView = UIImageView()
    private let infoCard = CardView()
    private let authorLabel = UILabel()
    private let metaLabel = UILabel()
    private let statusLabel = UILabel()
    private let openButton = UIButton(type: .system)
    private lazy var favoriteButton = UIBarButtonItem(
        image: UIImage(systemName: "heart"),
        style: .plain,
        target: self,
        action: #selector(toggleFavorite)
    )

    init(photo: Photo, favoritesStore: any FavoritesStoring = FavoritesStore.shared) {
        self.viewModel = PhotoDetailViewModel(photo: photo)
        self.favoritesStore = favoritesStore
        super.init(nibName: nil, bundle: nil)
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        title = "图片详情"
        setupFavoriteButton()
        setupViews()
        bindViewModel()
        bindFavorites()
        render(viewModel.photo)

        Task { [weak self] in
            await self?.viewModel.load()
        }
    }

    private func setupFavoriteButton() {
        navigationItem.rightBarButtonItem = favoriteButton
        updateFavoriteAppearance()
    }

    private func bindFavorites() {
        favoritesStore.favoritesPublisher
            .receive(on: RunLoop.main)
            .sink { [weak self] _ in
                self?.updateFavoriteAppearance()
            }
            .store(in: &cancellables)
    }

    private func updateFavoriteAppearance() {
        let isFavorite = favoritesStore.isFavorite(viewModel.photo.id)
        let configuration = UIImage.SymbolConfiguration(pointSize: 17, weight: .semibold)
        let symbol = isFavorite ? "heart.fill" : "heart"
        favoriteButton.image = UIImage(systemName: symbol, withConfiguration: configuration)
        favoriteButton.tintColor = isFavorite ? .systemPink : AppTheme.secondaryText
        favoriteButton.accessibilityLabel = isFavorite ? "取消收藏" : "收藏"
    }

    @objc private func toggleFavorite() {
        UIImpactFeedbackGenerator(style: .light).impactOccurred()
        favoritesStore.toggle(viewModel.photo)
    }

    private func setupViews() {
        imageView.contentMode = .scaleAspectFill
        imageView.clipsToBounds = true
        imageView.backgroundColor = AppTheme.cardBackground
        imageView.layer.cornerRadius = AppTheme.Metrics.cardRadius
        imageView.layer.cornerCurve = .continuous
        imageView.kf.indicatorType = .activity

        authorLabel.font = .systemFont(ofSize: 20, weight: .semibold)
        authorLabel.textColor = AppTheme.primaryText
        authorLabel.numberOfLines = 0

        metaLabel.font = .systemFont(ofSize: 14)
        metaLabel.textColor = AppTheme.secondaryText
        metaLabel.numberOfLines = 0

        statusLabel.font = .systemFont(ofSize: 13)
        statusLabel.textColor = .systemOrange
        statusLabel.numberOfLines = 0
        statusLabel.isHidden = true

        var configuration = UIButton.Configuration.filled()
        configuration.title = "查看原图"
        configuration.image = UIImage(systemName: "safari")
        configuration.imagePlacement = .leading
        configuration.imagePadding = 8
        configuration.baseBackgroundColor = AppTheme.accent
        configuration.cornerStyle = .large
        configuration.titleTextAttributesTransformer = UIConfigurationTextAttributesTransformer { incoming in
            var outgoing = incoming
            outgoing.font = .systemFont(ofSize: 16, weight: .semibold)
            return outgoing
        }
        configuration.preferredSymbolConfigurationForImage = UIImage.SymbolConfiguration(pointSize: 16, weight: .semibold)
        openButton.configuration = configuration
        openButton.addTarget(self, action: #selector(openOriginal), for: .touchUpInside)

        let infoStack = UIStackView(arrangedSubviews: [authorLabel, metaLabel, statusLabel])
        infoStack.axis = .vertical
        infoStack.spacing = 8
        infoCard.addSubview(infoStack)

        view.addSubview(imageView)
        view.addSubview(infoCard)
        view.addSubview(openButton)

        imageView.snp.makeConstraints { make in
            make.top.equalTo(view.safeAreaLayoutGuide).offset(12)
            make.leading.trailing.equalToSuperview().inset(AppTheme.Metrics.screenPadding)
            make.height.equalTo(imageView.snp.width).multipliedBy(0.68)
        }

        infoStack.snp.makeConstraints { make in
            make.edges.equalToSuperview().inset(16)
        }

        infoCard.snp.makeConstraints { make in
            make.top.equalTo(imageView.snp.bottom).offset(16)
            make.leading.trailing.equalToSuperview().inset(AppTheme.Metrics.screenPadding)
        }

        openButton.snp.makeConstraints { make in
            make.top.equalTo(infoCard.snp.bottom).offset(20)
            make.leading.trailing.equalToSuperview().inset(AppTheme.Metrics.screenPadding)
            make.height.equalTo(50)
        }
    }

    private func bindViewModel() {
        viewModel.$photo
            .receive(on: RunLoop.main)
            .sink { [weak self] photo in
                self?.render(photo)
            }
            .store(in: &cancellables)

        viewModel.$errorMessage
            .receive(on: RunLoop.main)
            .sink { [weak self] message in
                self?.statusLabel.text = message
                self?.statusLabel.isHidden = message == nil
            }
            .store(in: &cancellables)
    }

    private func render(_ photo: Photo) {
        authorLabel.text = photo.author
        metaLabel.text = "原始尺寸 \(photo.resolutionText)  ·  Picsum ID \(photo.id)"
        imageView.kf.setImage(
            with: photo.previewURL,
            options: [.transition(.fade(0.25))]
        )
    }

    @objc private func openOriginal() {
        let safari = SFSafariViewController(url: viewModel.photo.downloadUrl)
        safari.preferredControlTintColor = AppTheme.accent
        present(safari, animated: true)
    }
}
