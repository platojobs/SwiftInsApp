import Kingfisher
import SnapKit
import UIKit

/// 搜索页空闲态展示的热门作者：标题 + 一行可横向滚动的作者卡片。
final class AuthorCarouselView: UIView {

    var onSelect: ((PhotoAuthorSummary) -> Void)?

    private let titleLabel = UILabel()
    private let collectionView: UICollectionView
    private var authors: [PhotoAuthorSummary] = []

    override init(frame: CGRect) {
        let layout = UICollectionViewFlowLayout()
        layout.scrollDirection = .horizontal
        layout.itemSize = CGSize(width: 96, height: 128)
        layout.minimumLineSpacing = 12
        layout.sectionInset = UIEdgeInsets(top: 0, left: 20, bottom: 0, right: 20)
        collectionView = UICollectionView(frame: .zero, collectionViewLayout: layout)

        super.init(frame: frame)
        setup()
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    func update(authors: [PhotoAuthorSummary]) {
        self.authors = authors
        isHidden = authors.isEmpty
        collectionView.reloadData()
    }

    private func setup() {
        isHidden = true

        titleLabel.text = localized("search.authors.title")
        titleLabel.font = .appFont(
            size: 13,
            weight: .semibold,
            textStyle: .footnote,
            maximumPointSize: 17
        )
        titleLabel.adjustsFontForContentSizeCategory = true
        titleLabel.textColor = AppTheme.secondaryText
        titleLabel.accessibilityIdentifier = "search.authors.title"

        collectionView.backgroundColor = .clear
        collectionView.showsHorizontalScrollIndicator = false
        collectionView.alwaysBounceHorizontal = true
        collectionView.dataSource = self
        collectionView.delegate = self
        collectionView.accessibilityIdentifier = "search.authors"
        collectionView.register(
            AuthorCardCell.self,
            forCellWithReuseIdentifier: AuthorCardCell.reuseIdentifier
        )

        addSubview(titleLabel)
        addSubview(collectionView)

        titleLabel.snp.makeConstraints { make in
            make.top.equalToSuperview()
            make.leading.equalToSuperview().offset(20)
            make.trailing.lessThanOrEqualToSuperview().offset(-20)
        }

        collectionView.snp.makeConstraints { make in
            make.top.equalTo(titleLabel.snp.bottom).offset(10)
            make.leading.trailing.bottom.equalToSuperview()
            make.height.equalTo(128)
        }
    }
}

extension AuthorCarouselView: UICollectionViewDataSource {

    func collectionView(_ collectionView: UICollectionView, numberOfItemsInSection section: Int) -> Int {
        authors.count
    }

    func collectionView(
        _ collectionView: UICollectionView,
        cellForItemAt indexPath: IndexPath
    ) -> UICollectionViewCell {
        guard let cell = collectionView.dequeueReusableCell(
            withReuseIdentifier: AuthorCardCell.reuseIdentifier,
            for: indexPath
        ) as? AuthorCardCell else {
            return UICollectionViewCell()
        }
        cell.configure(with: authors[indexPath.item])
        return cell
    }
}

extension AuthorCarouselView: UICollectionViewDelegate {

    func collectionView(_ collectionView: UICollectionView, didSelectItemAt indexPath: IndexPath) {
        collectionView.deselectItem(at: indexPath, animated: true)
        onSelect?(authors[indexPath.item])
    }
}

/// 作者卡片：封面、姓名与作品数量。
private final class AuthorCardCell: UICollectionViewCell {

    static let reuseIdentifier = "AuthorCardCell"

    private let coverView = UIImageView()
    private let nameLabel = UILabel()
    private let countLabel = UILabel()

    override init(frame: CGRect) {
        super.init(frame: frame)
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
        countLabel.text = localized("search.authors.count", summary.photoCount)
        coverView.kf.setImage(
            with: summary.coverPhoto.thumbnailURL,
            options: [.transition(.fade(0.2))]
        )
        isAccessibilityElement = true
        accessibilityLabel = summary.name
        accessibilityTraits = .button
    }

    private func setup() {
        coverView.contentMode = .scaleAspectFill
        coverView.clipsToBounds = true
        coverView.backgroundColor = AppTheme.cardBackground
        coverView.layer.cornerRadius = 14
        coverView.layer.cornerCurve = .continuous
        coverView.kf.indicatorType = .activity

        nameLabel.font = .appFont(
            size: 12,
            weight: .semibold,
            textStyle: .caption1,
            maximumPointSize: 16
        )
        nameLabel.adjustsFontForContentSizeCategory = true
        nameLabel.textColor = AppTheme.primaryText
        nameLabel.textAlignment = .center
        nameLabel.lineBreakMode = .byTruncatingTail

        countLabel.font = .appFont(
            size: 11,
            textStyle: .caption2,
            maximumPointSize: 14
        )
        countLabel.adjustsFontForContentSizeCategory = true
        countLabel.textColor = AppTheme.secondaryText
        countLabel.textAlignment = .center

        contentView.addSubview(coverView)
        contentView.addSubview(nameLabel)
        contentView.addSubview(countLabel)

        coverView.snp.makeConstraints { make in
            make.top.equalToSuperview()
            make.centerX.equalToSuperview()
            make.width.height.equalTo(84)
        }

        nameLabel.snp.makeConstraints { make in
            make.top.equalTo(coverView.snp.bottom).offset(6)
            make.leading.trailing.equalToSuperview()
        }

        countLabel.snp.makeConstraints { make in
            make.top.equalTo(nameLabel.snp.bottom).offset(2)
            make.leading.trailing.equalToSuperview()
        }
    }
}
