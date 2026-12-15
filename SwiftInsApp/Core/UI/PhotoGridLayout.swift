import UIKit

/// 图库、收藏页与历史页共用的网格布局，支持两列 / 三列与日期分区标题。
enum PhotoGridLayout {

    static func make(
        columns: Int = PhotoGridDensity.two.columns,
        showsSectionHeader: Bool = false
    ) -> UICollectionViewCompositionalLayout {
        let columnCount = max(columns, 1)

        let item = NSCollectionLayoutItem(
            layoutSize: NSCollectionLayoutSize(
                widthDimension: .fractionalWidth(1.0 / CGFloat(columnCount)),
                heightDimension: .fractionalHeight(1.0)
            )
        )
        item.contentInsets = NSDirectionalEdgeInsets(top: 6, leading: 6, bottom: 6, trailing: 6)

        let group = NSCollectionLayoutGroup.horizontal(
            layoutSize: NSCollectionLayoutSize(
                widthDimension: .fractionalWidth(1.0),
                heightDimension: .fractionalWidth(1.44 / CGFloat(columnCount))
            ),
            subitems: Array(repeating: item, count: columnCount)
        )

        let section = NSCollectionLayoutSection(group: group)
        section.contentInsets = NSDirectionalEdgeInsets(top: 6, leading: 10, bottom: 24, trailing: 10)

        if showsSectionHeader {
            let header = NSCollectionLayoutBoundarySupplementaryItem(
                layoutSize: NSCollectionLayoutSize(
                    widthDimension: .fractionalWidth(1.0),
                    heightDimension: .absolute(40)
                ),
                elementKind: UICollectionView.elementKindSectionHeader,
                alignment: .top
            )
            section.boundarySupplementaryItems = [header]
        }

        return UICollectionViewCompositionalLayout(section: section)
    }
}
