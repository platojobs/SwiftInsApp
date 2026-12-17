import Kingfisher
import SnapKit
import UIKit

/// 查看器底部的缩略图条：展示当前列表的全部图片，点按即可跳转，当前项始终滚动到中间。
final class PhotoStripView: UIView {

    /// 点按某张缩略图时回调其下标。
    var onSelect: ((Int) -> Void)?

    private let photos: [Photo]
    private var currentIndex: Int
    private let layout = UICollectionViewFlowLayout()
    private let collectionView: UICollectionView
    /// 首次布局后把当前缩略图滚到中间，避免打开查看器时停在最左侧。
    private var hasCenteredInitialItem = false

    init(photos: [Photo], currentIndex: Int) {
        self.photos = photos
        self.currentIndex = currentIndex

        layout.scrollDirection = .horizontal
        layout.itemSize = CGSize(width: 52, height: 52)
        layout.minimumLineSpacing = 8
        layout.sectionInset = .zero
        collectionView = UICollectionView(frame: .zero, collectionViewLayout: layout)

        super.init(frame: .zero)

        collectionView.backgroundColor = .clear
        collectionView.showsHorizontalScrollIndicator = false
        collectionView.alwaysBounceHorizontal = true
        collectionView.dataSource = self
        collectionView.delegate = self
        collectionView.register(
            PhotoStripCell.self,
            forCellWithReuseIdentifier: PhotoStripCell.reuseIdentifier
        )

        addSubview(collectionView)
        collectionView.snp.makeConstraints { make in
            make.edges.equalToSuperview()
        }

        accessibilityIdentifier = "viewer.strip"
        isHidden = photos.count <= 1
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func layoutSubviews() {
        super.layoutSubviews()

        guard
            !hasCenteredInitialItem,
            !photos.isEmpty,
            collectionView.bounds.width > 0
        else { return }
        hasCenteredInitialItem = true
        collectionView.scrollToItem(
            at: IndexPath(item: currentIndex, section: 0),
            at: .centeredHorizontally,
            animated: false
        )
    }

    /// 同步当前图片，并把对应缩略图滚到中间。
    func setCurrentIndex(_ index: Int, animated: Bool) {
        guard photos.indices.contains(index), index != currentIndex else { return }

        let previous = currentIndex
        currentIndex = index

        var paths = [IndexPath(item: index, section: 0)]
        if photos.indices.contains(previous) {
            paths.append(IndexPath(item: previous, section: 0))
        }
        collectionView.reloadItems(at: paths)

        collectionView.layoutIfNeeded()
        collectionView.scrollToItem(
            at: IndexPath(item: index, section: 0),
            at: .centeredHorizontally,
            animated: animated
        )
    }
}

extension PhotoStripView: UICollectionViewDataSource {

    func collectionView(_ collectionView: UICollectionView, numberOfItemsInSection section: Int) -> Int {
        photos.count
    }

    func collectionView(
        _ collectionView: UICollectionView,
        cellForItemAt indexPath: IndexPath
    ) -> UICollectionViewCell {
        let cell = collectionView.dequeueReusableCell(
            withReuseIdentifier: PhotoStripCell.reuseIdentifier,
            for: indexPath
        )
        if let cell = cell as? PhotoStripCell, photos.indices.contains(indexPath.item) {
            cell.apply(photo: photos[indexPath.item], isCurrent: indexPath.item == currentIndex)
        }
        return cell
    }
}

extension PhotoStripView: UICollectionViewDelegate {

    func collectionView(_ collectionView: UICollectionView, didSelectItemAt indexPath: IndexPath) {
        guard photos.indices.contains(indexPath.item) else { return }
        UISelectionFeedbackGenerator().selectionChanged()
        onSelect?(indexPath.item)
    }
}

/// 单张缩略图：当前项描白边并保持不透明，其余稍微压暗。
private final class PhotoStripCell: UICollectionViewCell {

    static let reuseIdentifier = "PhotoStripCell"

    private let imageView = UIImageView()

    override init(frame: CGRect) {
        super.init(frame: frame)

        imageView.contentMode = .scaleAspectFill
        imageView.clipsToBounds = true
        imageView.layer.cornerRadius = 8
        imageView.layer.cornerCurve = .continuous
        imageView.layer.borderWidth = 2
        imageView.layer.borderColor = UIColor.clear.cgColor
        imageView.backgroundColor = UIColor.white.withAlphaComponent(0.12)

        contentView.addSubview(imageView)
        imageView.snp.makeConstraints { make in
            make.edges.equalToSuperview()
        }

        isAccessibilityElement = true
        accessibilityTraits = .button
        accessibilityIdentifier = "viewer.strip.item"
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    func apply(photo: Photo, isCurrent: Bool) {
        imageView.kf.setImage(
            with: photo.thumbnailURL,
            options: [.transition(.fade(0.15))]
        )
        imageView.layer.borderColor = isCurrent
            ? UIColor.white.cgColor
            : UIColor.clear.cgColor
        imageView.alpha = isCurrent ? 1 : 0.55
        accessibilityLabel = photo.author
        if isCurrent {
            accessibilityValue = localized("viewer.strip.current")
            accessibilityTraits = [.button, .selected]
        } else {
            accessibilityValue = nil
            accessibilityTraits = .button
        }
    }

    override func prepareForReuse() {
        super.prepareForReuse()
        imageView.kf.cancelDownloadTask()
        imageView.image = nil
    }
}
