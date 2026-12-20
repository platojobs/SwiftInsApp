import Kingfisher
import SnapKit
import UIKit

/// 详情页底部的横滑作品区：点按缩略图即可在当前详情页切换到那张图片。
/// 「该作者其他作品」与「相似图片」共用这套布局，用 identifier 区分两块的辅助功能标识。
final class AuthorWorksCarousel: UIView {

    var onSelect: ((Photo) -> Void)?

    private let titleLabel = UILabel()
    private let collectionView: UICollectionView
    private let itemIdentifier: String
    private var photos: [Photo] = []

    init(title: String, identifier: String = "detail.authorWorks") {
        let layout = UICollectionViewFlowLayout()
        layout.scrollDirection = .horizontal
        layout.itemSize = CGSize(width: 104, height: 84)
        layout.minimumLineSpacing = 10
        layout.sectionInset = .zero
        collectionView = UICollectionView(frame: .zero, collectionViewLayout: layout)
        itemIdentifier = "\(identifier).item"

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
        collectionView.accessibilityIdentifier = identifier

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
            cell.accessibilityIdentifier = itemIdentifier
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
