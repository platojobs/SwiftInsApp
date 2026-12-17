import Kingfisher
import SnapKit
import UIKit

/// 详情页底部的「该作者其他作品」横滑区：点按缩略图即可在当前详情页切换到那张图片。
final class AuthorWorksCarousel: UIView {

    var onSelect: ((Photo) -> Void)?

    private let titleLabel = UILabel()
    private let collectionView: UICollectionView
    private var photos: [Photo] = []

    init(title: String) {
        let layout = UICollectionViewFlowLayout()
        layout.scrollDirection = .horizontal
        layout.itemSize = CGSize(width: 104, height: 84)
        layout.minimumLineSpacing = 10
        layout.sectionInset = .zero
        collectionView = UICollectionView(frame: .zero, collectionViewLayout: layout)

        super.init(frame: .zero)

        titleLabel.text = title
        titleLabel.font = .appFont(
            size: 16,
            weight: .semibold,
            textStyle: .headline,
            maximumPointSize: 22
        )
        titleLabel.adjustsFontForContentSizeCategory = true
        titleLabel.textColor = AppTheme.primaryText

        collectionView.backgroundColor = .clear
        collectionView.showsHorizontalScrollIndicator = false
        collectionView.alwaysBounceHorizontal = true
        collectionView.dataSource = self
        collectionView.delegate = self
        collectionView.register(
            AuthorWorkCell.self,
            forCellWithReuseIdentifier: AuthorWorkCell.reuseIdentifier
        )
        collectionView.accessibilityIdentifier = "detail.authorWorks"

        let stackView = UIStackView(arrangedSubviews: [titleLabel, collectionView])
        stackView.axis = .vertical
        stackView.spacing = 10
        addSubview(stackView)

        stackView.snp.makeConstraints { make in
            make.edges.equalToSuperview()
        }

        collectionView.snp.makeConstraints { make in
            make.height.equalTo(84)
        }

        isHidden = true
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    /// 更新作品列表；为空时整块隐藏，避免详情页留出空白。
    func update(photos: [Photo]) {
        self.photos = photos
        isHidden = photos.isEmpty
        collectionView.reloadData()
        collectionView.setContentOffset(.zero, animated: false)
    }
}

extension AuthorWorksCarousel: UICollectionViewDataSource {

    func collectionView(_ collectionView: UICollectionView, numberOfItemsInSection section: Int) -> Int {
        photos.count
    }

    func collectionView(
        _ collectionView: UICollectionView,
        cellForItemAt indexPath: IndexPath
    ) -> UICollectionViewCell {
        let cell = collectionView.dequeueReusableCell(
            withReuseIdentifier: AuthorWorkCell.reuseIdentifier,
            for: indexPath
        )
        if let cell = cell as? AuthorWorkCell, photos.indices.contains(indexPath.item) {
            cell.apply(photo: photos[indexPath.item])
        }
        return cell
    }
}

extension AuthorWorksCarousel: UICollectionViewDelegate {

    func collectionView(_ collectionView: UICollectionView, didSelectItemAt indexPath: IndexPath) {
        guard photos.indices.contains(indexPath.item) else { return }
        UISelectionFeedbackGenerator().selectionChanged()
        onSelect?(photos[indexPath.item])
    }
}

/// 单张作品缩略图。
private final class AuthorWorkCell: UICollectionViewCell {

    static let reuseIdentifier = "AuthorWorkCell"

    private let imageView = UIImageView()

    override init(frame: CGRect) {
        super.init(frame: frame)

        imageView.contentMode = .scaleAspectFill
        imageView.clipsToBounds = true
        imageView.layer.cornerRadius = 10
        imageView.layer.cornerCurve = .continuous
        imageView.backgroundColor = AppTheme.cardBackground

        contentView.addSubview(imageView)
        imageView.snp.makeConstraints { make in
            make.edges.equalToSuperview()
        }

        isAccessibilityElement = true
        accessibilityTraits = .button
        accessibilityIdentifier = "detail.authorWork"
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    func apply(photo: Photo) {
        imageView.kf.setImage(
            with: photo.thumbnailURL,
            options: [.transition(.fade(0.15))]
        )
        accessibilityLabel = photo.author
        accessibilityValue = photo.id
    }

    override func prepareForReuse() {
        super.prepareForReuse()
        imageView.kf.cancelDownloadTask()
        imageView.image = nil
    }
}
