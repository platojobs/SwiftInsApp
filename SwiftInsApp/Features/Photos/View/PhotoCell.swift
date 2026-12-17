import Kingfisher
import SnapKit
import UIKit

final class PhotoCell: UICollectionViewCell {

    static let reuseIdentifier = "PhotoCell"

    /// 点击右上角心形按钮时回调，由列表负责真正的收藏 / 取消收藏。
    var onFavoriteTapped: ((Photo) -> Void)?

    private var photo: Photo?

    private let imageView = UIImageView()
    private let overlayView = UIView()
    private let gradientLayer = CAGradientLayer()
    private let authorLabel = UILabel()
    private let favoriteButton = UIButton(type: .system)
    private let dimView = UIView()
    private let selectionBadge = UIImageView()
    private let retryButton = UIButton(type: .system)

    override init(frame: CGRect) {
        super.init(frame: frame)
        setup()
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        gradientLayer.frame = overlayView.bounds
    }

    override func prepareForReuse() {
        super.prepareForReuse()
        photo = nil
        imageView.kf.cancelDownloadTask()
        imageView.image = nil
        authorLabel.text = nil
        favoriteButton.transform = .identity
        favoriteButton.isHidden = false
        dimView.isHidden = true
        selectionBadge.isHidden = true
        retryButton.isHidden = true
    }

    func configure(with photo: Photo, isFavorite: Bool) {
        self.photo = photo
        authorLabel.text = photo.author
        loadThumbnail()
        applyFavoriteState(isFavorite)
    }

    private func loadThumbnail() {
        guard let photo else { return }
        retryButton.isHidden = true
        imageView.kf.setImage(
            with: photo.thumbnailURL,
            options: [.transition(.fade(0.25)), .cacheOriginalImage]
        ) { [weak self] result in
            guard let self, self.photo?.id == photo.id else { return }
            if case .failure = result {
                self.retryButton.isHidden = false
            }
        }
    }

    @objc private func handleRetryTapped() {
        loadThumbnail()
    }

    /// 切换收藏页的选择模式：选择模式下隐藏心形按钮，左上角展示勾选标记。
    /// - Parameter keepsFavoriteButtonVisible: 收藏夹选择器需要同时看到收藏态与勾选态，
    ///   传入 true 时保留心形按钮；此时心形按钮不响应点击，避免抢走整格的勾选手势。
    func setSelecting(
        _ selecting: Bool,
        selected: Bool,
        keepsFavoriteButtonVisible: Bool = false
    ) {
        favoriteButton.isHidden = selecting && !keepsFavoriteButtonVisible
        favoriteButton.isUserInteractionEnabled = !selecting
        selectionBadge.isHidden = !selecting
        dimView.isHidden = !(selecting && selected)
        selectionBadge.image = UIImage(
            systemName: selected ? "checkmark.circle.fill" : "circle",
            withConfiguration: UIImage.SymbolConfiguration(pointSize: 22, weight: .semibold)
        )
        selectionBadge.tintColor = selected ? AppTheme.accent : .white
    }

    func applyFavoriteState(_ isFavorite: Bool) {
        let configuration = UIImage.SymbolConfiguration(pointSize: 13, weight: .bold)
        let symbol = isFavorite ? "heart.fill" : "heart"
        favoriteButton.setImage(
            UIImage(systemName: symbol, withConfiguration: configuration),
            for: .normal
        )
        favoriteButton.tintColor = isFavorite ? .systemPink : .white
        favoriteButton.accessibilityLabel = localized(
            isFavorite ? "common.unfavorite" : "common.favorite"
        )
        favoriteButton.accessibilityValue = photo?.author
    }

    @objc private func handleFavoriteTapped() {
        guard let photo else { return }
        UIView.animate(withDuration: 0.12) {
            self.favoriteButton.transform = CGAffineTransform(scaleX: 0.82, y: 0.82)
        } completion: { _ in
            UIView.animate(withDuration: 0.18) {
                self.favoriteButton.transform = .identity
            }
        }
        onFavoriteTapped?(photo)
    }

    private func setup() {
        contentView.backgroundColor = AppTheme.cardBackground
        contentView.layer.cornerRadius = AppTheme.Metrics.cornerRadius
        contentView.layer.cornerCurve = .continuous
        contentView.clipsToBounds = true

        imageView.contentMode = .scaleAspectFill
        imageView.clipsToBounds = true
        imageView.backgroundColor = AppTheme.cardBackground
        imageView.kf.indicatorType = .activity
        contentView.addSubview(imageView)

        gradientLayer.colors = [
            UIColor.black.withAlphaComponent(0).cgColor,
            UIColor.black.withAlphaComponent(0.6).cgColor
        ]
        gradientLayer.locations = [0.6, 1.0]
        overlayView.layer.addSublayer(gradientLayer)
        overlayView.isUserInteractionEnabled = false
        contentView.addSubview(overlayView)

        dimView.backgroundColor = UIColor.black.withAlphaComponent(0.35)
        dimView.isUserInteractionEnabled = false
        dimView.isHidden = true
        contentView.addSubview(dimView)

        authorLabel.font = .appFont(
            size: 12,
            weight: .medium,
            textStyle: .caption1,
            maximumPointSize: 16
        )
        authorLabel.adjustsFontForContentSizeCategory = true
        authorLabel.textColor = .white
        authorLabel.numberOfLines = 1
        overlayView.addSubview(authorLabel)

        favoriteButton.backgroundColor = UIColor.black.withAlphaComponent(0.32)
        favoriteButton.layer.cornerRadius = 15
        favoriteButton.layer.cornerCurve = .continuous
        favoriteButton.addTarget(self, action: #selector(handleFavoriteTapped), for: .touchUpInside)
        contentView.addSubview(favoriteButton)

        selectionBadge.isHidden = true
        selectionBadge.layer.shadowColor = UIColor.black.cgColor
        selectionBadge.layer.shadowOpacity = 0.3
        selectionBadge.layer.shadowRadius = 2
        selectionBadge.layer.shadowOffset = CGSize(width: 0, height: 1)
        contentView.addSubview(selectionBadge)

        var retryConfiguration = UIButton.Configuration.filled()
        retryConfiguration.image = UIImage(
            systemName: "arrow.clockwise",
            withConfiguration: UIImage.SymbolConfiguration(pointSize: 16, weight: .semibold)
        )
        retryConfiguration.baseBackgroundColor = UIColor.black.withAlphaComponent(0.45)
        retryConfiguration.baseForegroundColor = .white
        retryConfiguration.cornerStyle = .capsule
        retryButton.configuration = retryConfiguration
        retryButton.accessibilityIdentifier = "photo.retry"
        retryButton.accessibilityLabel = localized("photos.imageRetry")
        retryButton.isHidden = true
        retryButton.addTarget(self, action: #selector(handleRetryTapped), for: .touchUpInside)
        contentView.addSubview(retryButton)

        imageView.snp.makeConstraints { make in
            make.edges.equalToSuperview()
        }

        overlayView.snp.makeConstraints { make in
            make.leading.trailing.bottom.equalToSuperview()
            make.height.equalToSuperview().multipliedBy(0.45)
        }

        dimView.snp.makeConstraints { make in
            make.edges.equalToSuperview()
        }

        authorLabel.snp.makeConstraints { make in
            make.leading.trailing.equalToSuperview().inset(10)
            make.bottom.equalToSuperview().inset(10)
        }

        favoriteButton.snp.makeConstraints { make in
            make.top.trailing.equalToSuperview().inset(8)
            make.size.equalTo(30)
        }

        selectionBadge.snp.makeConstraints { make in
            make.top.leading.equalToSuperview().inset(8)
            make.size.equalTo(26)
        }

        retryButton.snp.makeConstraints { make in
            make.center.equalToSuperview()
            make.size.equalTo(40)
        }
    }
}
