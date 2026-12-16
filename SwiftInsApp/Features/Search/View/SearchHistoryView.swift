import SnapKit
import UIKit

/// 搜索页空闲态展示的最近搜索：标题、清空按钮和一行可横向滚动的关键字胶囊。
final class SearchHistoryView: UIView {

    var onSelect: ((String) -> Void)?
    var onDelete: ((String) -> Void)?
    var onClear: (() -> Void)?

    private let titleLabel = UILabel()
    private let clearButton = UIButton(type: .system)
    private let scrollView = UIScrollView()
    private let chipStack = UIStackView()

    override init(frame: CGRect) {
        super.init(frame: frame)
        setup()
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    func update(history: [String]) {
        chipStack.arrangedSubviews.forEach { $0.removeFromSuperview() }
        history.forEach { keyword in
            chipStack.addArrangedSubview(makeChip(keyword))
        }
        isHidden = history.isEmpty
    }

    private func setup() {
        isHidden = true

        titleLabel.text = localized("search.history.title")
        titleLabel.font = .appFont(
            size: 13,
            weight: .semibold,
            textStyle: .footnote,
            maximumPointSize: 17
        )
        titleLabel.adjustsFontForContentSizeCategory = true
        titleLabel.textColor = AppTheme.secondaryText

        clearButton.setTitle(localized("search.history.clear"), for: .normal)
        clearButton.titleLabel?.font = .appFont(
            size: 13,
            weight: .medium,
            textStyle: .footnote,
            maximumPointSize: 17
        )
        clearButton.titleLabel?.adjustsFontForContentSizeCategory = true
        clearButton.setTitleColor(AppTheme.accent, for: .normal)
        clearButton.accessibilityIdentifier = "searchHistoryClear"
        clearButton.addAction(
            UIAction { [weak self] _ in self?.onClear?() },
            for: .touchUpInside
        )

        scrollView.showsHorizontalScrollIndicator = false
        scrollView.alwaysBounceHorizontal = true
        scrollView.contentInset = UIEdgeInsets(top: 0, left: 20, bottom: 0, right: 20)

        chipStack.axis = .horizontal
        chipStack.spacing = 8
        chipStack.alignment = .center

        scrollView.addSubview(chipStack)
        addSubview(titleLabel)
        addSubview(clearButton)
        addSubview(scrollView)

        titleLabel.snp.makeConstraints { make in
            make.top.equalToSuperview()
            make.leading.equalToSuperview().offset(20)
        }

        clearButton.snp.makeConstraints { make in
            make.centerY.equalTo(titleLabel)
            make.trailing.equalToSuperview().offset(-20)
            make.leading.greaterThanOrEqualTo(titleLabel.snp.trailing).offset(12)
        }

        scrollView.snp.makeConstraints { make in
            make.top.equalTo(titleLabel.snp.bottom).offset(10)
            make.leading.trailing.bottom.equalToSuperview()
            make.height.equalTo(34)
        }

        chipStack.snp.makeConstraints { make in
            make.edges.equalToSuperview()
            make.height.equalToSuperview()
        }
    }

    private func makeChip(_ keyword: String) -> UIButton {
        var config = UIButton.Configuration.gray()
        var title = AttributedString(keyword)
        title.font = .appFont(
            size: 14,
            weight: .medium,
            textStyle: .callout,
            maximumPointSize: 17
        )
        config.attributedTitle = title
        config.image = UIImage(systemName: "clock.arrow.circlepath")
        config.imagePadding = 6
        config.cornerStyle = .capsule
        config.contentInsets = NSDirectionalEdgeInsets(top: 7, leading: 14, bottom: 7, trailing: 14)
        config.baseForegroundColor = AppTheme.secondaryText

        let button = UIButton(configuration: config)
        button.accessibilityIdentifier = "searchHistoryChip"
        button.addAction(
            UIAction { [weak self] _ in self?.onSelect?(keyword) },
            for: .touchUpInside
        )
        // 长按单条记录可直接删除，不必清空全部历史。
        button.menu = UIMenu(children: [
            UIAction(
                title: localized("search.history.delete"),
                image: UIImage(systemName: "trash"),
                attributes: .destructive
            ) { [weak self] _ in
                self?.onDelete?(keyword)
            }
        ])
        return button
    }
}
