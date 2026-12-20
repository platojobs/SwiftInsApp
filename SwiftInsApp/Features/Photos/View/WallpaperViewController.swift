import SnapKit
import UIKit

/// 壁纸生成页：按屏幕 / 方形 / 经典 / 原始比例居中裁切原图，
/// 预览确认后可保存到相册或直接分享。
final class WallpaperViewController: BaseViewController {

    private let photo: Photo
    private let exportService: any PhotoExporting

    private var originalImage: UIImage?
    private var composedImage: UIImage?
    private var aspect: WallpaperAspect = .screen
    private var isWorking = false

    private let previewContainer = CardView()
    private let previewView = UIImageView()
    private let aspectControl = UISegmentedControl(
        items: WallpaperAspect.allCases.map { localized($0.titleKey) }
    )
    private let hintLabel = UILabel()
    private let saveButton = UIButton(type: .system)
    private let shareButton = UIButton(type: .system)
    private let spinner = UIActivityIndicatorView(style: .large)
    private let toast = FeedbackToast()

    private lazy var closeButton = UIBarButtonItem(
        title: localized("common.close"),
        style: .plain,
        target: self,
        action: #selector(close)
    )

    init(photo: Photo, exportService: any PhotoExporting = PhotoExportService()) {
        self.photo = photo
        self.exportService = exportService
        super.init(nibName: nil, bundle: nil)
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        title = localized("wallpaper.title")
        closeButton.accessibilityIdentifier = "closeWallpaper"
        navigationItem.leftBarButtonItem = closeButton

        setupViews()
        loadOriginal()
    }

    // MARK: - Setup

    private func setupViews() {
        previewContainer.backgroundColor = AppTheme.cardBackground

        previewView.contentMode = .scaleAspectFit
        previewView.clipsToBounds = true
        previewView.accessibilityIdentifier = "wallpaper.preview"
        previewView.isAccessibilityElement = true
        previewView.accessibilityLabel = localized("wallpaper.preview")
        previewContainer.addSubview(previewView)

        spinner.color = AppTheme.secondaryText
        spinner.hidesWhenStopped = true
        spinner.startAnimating()
        previewContainer.addSubview(spinner)

        aspectControl.selectedSegmentIndex = WallpaperAspect.allCases.firstIndex(of: aspect) ?? 0
        aspectControl.accessibilityIdentifier = "wallpaper.aspect"
        aspectControl.addTarget(self, action: #selector(changeAspect), for: .valueChanged)

        hintLabel.font = .appFont(
            size: 13,
            textStyle: .footnote,
            maximumPointSize: 18
        )
        hintLabel.adjustsFontForContentSizeCategory = true
        hintLabel.textColor = AppTheme.secondaryText
        hintLabel.textAlignment = .center
        hintLabel.numberOfLines = 0
        hintLabel.text = localized("wallpaper.hint")

        var saveConfiguration = UIButton.Configuration.filled()
        saveConfiguration.title = localized("wallpaper.save")
        saveConfiguration.image = UIImage(systemName: "square.and.arrow.down")
        saveConfiguration.imagePlacement = .leading
        saveConfiguration.imagePadding = 6
        saveConfiguration.baseBackgroundColor = AppTheme.accent
        saveConfiguration.cornerStyle = .large
        saveConfiguration.titleTextAttributesTransformer = UIConfigurationTextAttributesTransformer { incoming in
            var outgoing = incoming
            outgoing.font = .appFont(
                size: 16,
                weight: .semibold,
                textStyle: .callout,
                maximumPointSize: 20
            )
            return outgoing
        }
        saveButton.configuration = saveConfiguration
        saveButton.accessibilityIdentifier = "wallpaper.save"
        saveButton.addTarget(self, action: #selector(saveToLibrary), for: .touchUpInside)

        var shareConfiguration = UIButton.Configuration.tinted()
        shareConfiguration.title = localized("wallpaper.share")
        shareConfiguration.image = UIImage(systemName: "square.and.arrow.up")
        shareConfiguration.imagePlacement = .leading
        shareConfiguration.imagePadding = 6
        shareConfiguration.baseForegroundColor = AppTheme.accent
        shareConfiguration.cornerStyle = .large
        shareConfiguration.titleTextAttributesTransformer = UIConfigurationTextAttributesTransformer { incoming in
            var outgoing = incoming
            outgoing.font = .appFont(
                size: 16,
                weight: .semibold,
                textStyle: .callout,
                maximumPointSize: 20
            )
            return outgoing
        }
        shareButton.configuration = shareConfiguration
        shareButton.accessibilityIdentifier = "wallpaper.share"
        shareButton.addTarget(self, action: #selector(share), for: .touchUpInside)

        let actionStack = UIStackView(arrangedSubviews: [saveButton, shareButton])
        actionStack.axis = .horizontal
        actionStack.distribution = .fillEqually
        actionStack.spacing = 12

        view.addSubview(previewContainer)
        view.addSubview(aspectControl)
        view.addSubview(hintLabel)
        view.addSubview(actionStack)

        previewContainer.snp.makeConstraints { make in
            make.top.equalTo(view.safeAreaLayoutGuide).offset(16)
            make.leading.trailing.equalToSuperview().inset(20)
        }

        previewView.snp.makeConstraints { make in
            make.edges.equalToSuperview().inset(12)
        }

        spinner.snp.makeConstraints { make in
            make.center.equalToSuperview()
        }

        aspectControl.snp.makeConstraints { make in
            make.top.equalTo(previewContainer.snp.bottom).offset(16)
            make.leading.trailing.equalToSuperview().inset(20)
            make.height.equalTo(36)
        }

        hintLabel.snp.makeConstraints { make in
            make.top.equalTo(aspectControl.snp.bottom).offset(8)
            make.leading.trailing.equalToSuperview().inset(20)
        }

        actionStack.snp.makeConstraints { make in
            make.top.greaterThanOrEqualTo(hintLabel.snp.bottom).offset(12)
            make.leading.trailing.equalToSuperview().inset(20)
            make.bottom.equalTo(view.safeAreaLayoutGuide).offset(-16)
            make.height.equalTo(50)
        }

        setActionsEnabled(false)
    }

    // MARK: - Data

    private func loadOriginal() {
        Task { [weak self] in
            guard let self else { return }
            do {
                let image = try await self.exportService.downloadOriginal(for: self.photo)
                self.originalImage = image
                self.updatePreview()
            } catch {
                self.spinner.stopAnimating()
                self.presentError(error)
            }
        }
    }

    private func updatePreview() {
        guard let originalImage else { return }

        let composed = WallpaperComposer.compose(originalImage, aspect: aspect)
        composedImage = composed
        previewView.image = composed
        previewView.accessibilityValue = localized(aspect.titleKey)
        spinner.stopAnimating()
        setActionsEnabled(true)
    }

    private func setActionsEnabled(_ enabled: Bool) {
        saveButton.isEnabled = enabled && !isWorking
        shareButton.isEnabled = enabled && !isWorking
    }

    // MARK: - Actions

    @objc private func changeAspect() {
        let index = aspectControl.selectedSegmentIndex
        guard WallpaperAspect.allCases.indices.contains(index) else { return }
        aspect = WallpaperAspect.allCases[index]
        UISelectionFeedbackGenerator().selectionChanged()
        updatePreview()
    }

    @objc private func saveToLibrary() {
        guard let composedImage, !isWorking else { return }
        isWorking = true
        setActionsEnabled(false)

        Task { [weak self] in
            guard let self else { return }
            defer {
                self.isWorking = false
                self.setActionsEnabled(self.composedImage != nil)
            }

            do {
                try await self.exportService.saveToPhotoLibrary(composedImage)
                UINotificationFeedbackGenerator().notificationOccurred(.success)
                self.toast.show(localized("wallpaper.saved"), in: self.view)
            } catch {
                self.presentError(error)
            }
        }
    }

    @objc private func share() {
        guard let composedImage else { return }

        let activityViewController = UIActivityViewController(
            activityItems: [composedImage],
            applicationActivities: nil
        )
        activityViewController.popoverPresentationController?.sourceView = shareButton
        activityViewController.popoverPresentationController?.sourceRect = shareButton.bounds
        present(activityViewController, animated: true)
    }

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

    @objc private func close() {
        dismiss(animated: true)
    }
}
