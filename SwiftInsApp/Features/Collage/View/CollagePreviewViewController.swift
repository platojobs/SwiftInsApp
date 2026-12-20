import SnapKit
import UIKit

/// 拼贴预览页：展示合成后的拼贴图，可保存到相册或分享。
final class CollagePreviewViewController: BaseViewController {

    private let images: [UIImage]
    private let exportService: any PhotoExporting
    private let toast = FeedbackToast()

    private let imageView = UIImageView()
    private let hintLabel = UILabel()
    private let scrollView = UIScrollView()
    private let saveButton = UIButton(type: .system)
    private let shareButton = UIButton(type: .system)
    private var isBusy = false

    /// 合成结果在首次展示时计算一次，旋转屏幕或滚动不会重复绘制。
    private lazy var collage: UIImage? = PhotoCollageComposer.makeCollage(from: images)

    init(images: [UIImage], exportService: any PhotoExporting = PhotoExportService()) {
        self.images = Array(images.prefix(PhotoCollageComposer.maxPhotoCount))
        self.exportService = exportService
        super.init(nibName: nil, bundle: nil)
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        title = localized("collage.title")
        setupViews()
    }

    private func setupViews() {
        imageView.image = collage
        imageView.contentMode = .scaleAspectFit
        imageView.backgroundColor = AppTheme.cardBackground
        imageView.layer.cornerRadius = AppTheme.Metrics.cardRadius
        imageView.layer.cornerCurve = .continuous
        imageView.clipsToBounds = true
        imageView.isAccessibilityElement = true
        imageView.accessibilityIdentifier = "collagePreviewImage"
        imageView.accessibilityLabel = localized("collage.title")

        hintLabel.text = localized("collage.previewHint", images.count)
        hintLabel.font = .appFont(
            size: 13,
            textStyle: .footnote,
            maximumPointSize: 18
        )
        hintLabel.adjustsFontForContentSizeCategory = true
        hintLabel.textColor = AppTheme.secondaryText
        hintLabel.numberOfLines = 0
        hintLabel.textAlignment = .center
        hintLabel.accessibilityIdentifier = "collageHint"

        scrollView.alwaysBounceVertical = true
        scrollView.addSubview(imageView)
        view.addSubview(scrollView)

        scrollView.snp.makeConstraints { make in
            make.top.leading.trailing.equalTo(view.safeAreaLayoutGuide)
            make.bottom.equalTo(view.safeAreaLayoutGuide).offset(-88)
        }

        imageView.snp.makeConstraints { make in
            make.top.equalTo(scrollView.contentLayoutGuide.snp.top).offset(20)
            make.leading.equalTo(scrollView.contentLayoutGuide.snp.leading).offset(AppTheme.Metrics.screenPadding)
            make.trailing.equalTo(scrollView.contentLayoutGuide.snp.trailing).offset(-AppTheme.Metrics.screenPadding)
            make.bottom.equalTo(scrollView.contentLayoutGuide.snp.bottom).offset(-20)
            make.width.equalTo(scrollView.frameLayoutGuide.snp.width).offset(-AppTheme.Metrics.screenPadding * 2)
            make.height.equalTo(imageView.snp.width)
        }

        saveButton.configuration = makeConfiguration(
            titleKey: "collage.save",
            imageName: "square.and.arrow.down"
        )
        saveButton.accessibilityIdentifier = "collageSave"
        saveButton.addTarget(self, action: #selector(saveCollage), for: .touchUpInside)

        shareButton.configuration = makeConfiguration(
            titleKey: "collage.share",
            imageName: "square.and.arrow.up"
        )
        shareButton.accessibilityIdentifier = "collageShare"
        shareButton.addTarget(self, action: #selector(shareCollage), for: .touchUpInside)

        let actionStack = UIStackView(arrangedSubviews: [saveButton, shareButton])
        actionStack.axis = .horizontal
        actionStack.distribution = .fillEqually
        actionStack.spacing = 12
        view.addSubview(actionStack)
        view.addSubview(hintLabel)

        hintLabel.snp.makeConstraints { make in
            make.leading.trailing.equalTo(view.safeAreaLayoutGuide).inset(AppTheme.Metrics.screenPadding)
            make.bottom.equalTo(actionStack.snp.top).offset(-12)
        }

        actionStack.snp.makeConstraints { make in
            make.leading.trailing.equalTo(view.safeAreaLayoutGuide).inset(AppTheme.Metrics.screenPadding)
            make.bottom.equalTo(view.safeAreaLayoutGuide).offset(-16)
            make.height.equalTo(48)
        }
    }

    private func makeConfiguration(titleKey: String, imageName: String) -> UIButton.Configuration {
        var configuration = UIButton.Configuration.tinted()
        configuration.title = localized(titleKey)
        configuration.image = UIImage(systemName: imageName)
        configuration.imagePlacement = .leading
        configuration.imagePadding = 8
        configuration.baseForegroundColor = AppTheme.accent
        configuration.cornerStyle = .medium
        configuration.titleTextAttributesTransformer = UIConfigurationTextAttributesTransformer { incoming in
            var outgoing = incoming
            outgoing.font = .appFont(
                size: 15,
                weight: .semibold,
                textStyle: .callout,
                maximumPointSize: 20
            )
            return outgoing
        }
        configuration.preferredSymbolConfigurationForImage = UIImage.SymbolConfiguration(
            pointSize: 14,
            weight: .semibold
        )
        return configuration
    }

    @objc private func saveCollage() {
        guard let collage, !isBusy else { return }
        isBusy = true
        updateButtons()
        toast.show(localized("detail.saving"), in: view, duration: 30)

        Task { [weak self] in
            guard let self else { return }
            defer {
                self.isBusy = false
                self.updateButtons()
            }

            do {
                try await self.exportService.saveToPhotoLibrary(collage)
                UINotificationFeedbackGenerator().notificationOccurred(.success)
                self.toast.show(localized("collage.saved"), in: self.view)
            } catch {
                self.toast.isHidden = true
                self.presentError(error)
            }
        }
    }

    @objc private func shareCollage() {
        guard let collage, !isBusy else { return }
        let activity = UIActivityViewController(
            activityItems: [collage],
            applicationActivities: nil
        )
        activity.popoverPresentationController?.sourceView = shareButton
        activity.popoverPresentationController?.sourceRect = shareButton.bounds
        present(activity, animated: true)
    }

    private func updateButtons() {
        saveButton.isEnabled = !isBusy
        shareButton.isEnabled = !isBusy
    }

    /// 保存失败提示：权限被拒时额外提供「去设置」入口。
    private func presentError(_ error: Error) {
        let message = (error as? LocalizedError)?.errorDescription ?? error.localizedDescription
        let alert = UIAlertController(
            title: localized("common.actionFailed"),
            message: message,
            preferredStyle: .alert
        )

        if let exportError = error as? PhotoExportError, case .permissionDenied = exportError {
            alert.addAction(UIAlertAction(title: localized("common.settings"), style: .default) { _ in
                guard let url = URL(string: UIApplication.openSettingsURLString) else { return }
                UIApplication.shared.open(url)
            })
        }

        alert.addAction(UIAlertAction(title: localized("common.ok"), style: .cancel))
        present(alert, animated: true)
    }
}
