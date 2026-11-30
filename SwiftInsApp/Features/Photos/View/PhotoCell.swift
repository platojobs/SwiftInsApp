import Kingfisher
import SnapKit
import UIKit

final class PhotoCell: UICollectionViewCell {

    static let reuseIdentifier = "PhotoCell"

    private let imageView = UIImageView()
    private let overlayView = UIView()
    private let gradientLayer = CAGradientLayer()
    private let authorLabel = UILabel()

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
        imageView.kf.cancelDownloadTask()
        imageView.image = nil
        authorLabel.text = nil
    }

    func configure(with photo: Photo) {
        authorLabel.text = photo.author
        imageView.kf.setImage(
            with: photo.thumbnailURL,
            options: [.transition(.fade(0.25)), .cacheOriginalImage]
        )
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

        authorLabel.font = .systemFont(ofSize: 12, weight: .medium)
        authorLabel.textColor = .white
        authorLabel.numberOfLines = 1
        overlayView.addSubview(authorLabel)

        imageView.snp.makeConstraints { make in
            make.edges.equalToSuperview()
        }

        overlayView.snp.makeConstraints { make in
            make.leading.trailing.bottom.equalToSuperview()
            make.height.equalToSuperview().multipliedBy(0.45)
        }

        authorLabel.snp.makeConstraints { make in
            make.leading.trailing.equalToSuperview().inset(10)
            make.bottom.equalToSuperview().inset(10)
        }
    }
}
