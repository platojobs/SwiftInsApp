import Combine
import SnapKit
import UIKit

/// 隐私锁锁屏：以整屏遮罩展示，解锁成功后由 SceneDelegate 收起。
final class AppLockViewController: BaseViewController {

    private let manager: AppLockManager
    private var cancellables = Set<AnyCancellable>()
    /// 首次展示时自动唤起一次验证，之后由用户点按按钮重试。
    private var hasAttemptedUnlock = false

    private let iconContainer = UIView()
    private let iconView = UIImageView()
    private let titleLabel = UILabel()
    private let messageLabel = UILabel()
    private let unlockButton = UIButton(type: .system)
    private let errorLabel = UILabel()
    private let hintLabel = UILabel()

    init(manager: AppLockManager = .shared) {
        self.manager = manager
        super.init(nibName: nil, bundle: nil)
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        setupViews()
        bindManager()
        render()
    }

    override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        guard !hasAttemptedUnlock else { return }
        hasAttemptedUnlock = true
        attemptUnlock()
    }

    private func setupViews() {
        iconContainer.backgroundColor = AppTheme.accent.withAlphaComponent(0.12)
        iconContainer.layer.cornerRadius = 36
        iconContainer.layer.cornerCurve = .continuous

        iconView.image = UIImage(systemName: "lock.shield.fill")
        iconView.tintColor = AppTheme.accent
        iconView.contentMode = .scaleAspectFit

        titleLabel.text = localized("appLock.locked.title")
        titleLabel.font = .appFont(
            size: 22,
            weight: .bold,
            textStyle: .title2,
            maximumPointSize: 30
        )
        titleLabel.adjustsFontForContentSizeCategory = true
        titleLabel.textColor = AppTheme.primaryText
        titleLabel.textAlignment = .center
        titleLabel.numberOfLines = 0

        messageLabel.text = localized("appLock.locked.message")
        messageLabel.font = .appFont(
            size: 14,
            textStyle: .subheadline,
            maximumPointSize: 20
        )
        messageLabel.adjustsFontForContentSizeCategory = true
        messageLabel.textColor = AppTheme.secondaryText
        messageLabel.textAlignment = .center
        messageLabel.numberOfLines = 0

        var configuration = UIButton.Configuration.filled()
        configuration.title = localized("appLock.unlock")
        configuration.baseBackgroundColor = AppTheme.accent
        configuration.cornerStyle = .large
        configuration.contentInsets = NSDirectionalEdgeInsets(
            top: 12,
            leading: 28,
            bottom: 12,
            trailing: 28
        )
        configuration.titleTextAttributesTransformer = UIConfigurationTextAttributesTransformer { incoming in
            var outgoing = incoming
            outgoing.font = .appFont(
                size: 16,
                weight: .semibold,
                textStyle: .headline,
                maximumPointSize: 22
            )
            return outgoing
        }
        unlockButton.configuration = configuration
        unlockButton.accessibilityIdentifier = "appLock.unlock"
        unlockButton.addTarget(self, action: #selector(handleUnlockTapped), for: .touchUpInside)

        errorLabel.font = .appFont(
            size: 13,
            textStyle: .footnote,
            maximumPointSize: 18
        )
        errorLabel.adjustsFontForContentSizeCategory = true
        errorLabel.textColor = .systemRed
        errorLabel.textAlignment = .center
        errorLabel.numberOfLines = 0
        errorLabel.isHidden = true
        errorLabel.accessibilityIdentifier = "appLock.error"

        hintLabel.text = localized("appLock.hint", manager.biometryName)
        hintLabel.font = .appFont(
            size: 12,
            textStyle: .caption1,
            maximumPointSize: 16
        )
        hintLabel.adjustsFontForContentSizeCategory = true
        hintLabel.textColor = AppTheme.tertiaryText
        hintLabel.textAlignment = .center
        hintLabel.numberOfLines = 0

        let stack = UIStackView(arrangedSubviews: [
            iconContainer,
            titleLabel,
            messageLabel,
            unlockButton,
            errorLabel
        ])
        stack.axis = .vertical
        stack.alignment = .center
        stack.spacing = 12
        stack.setCustomSpacing(20, after: iconContainer)
        stack.setCustomSpacing(24, after: messageLabel)
        stack.setCustomSpacing(12, after: unlockButton)

        iconContainer.addSubview(iconView)
        view.addSubview(stack)
        view.addSubview(hintLabel)

        iconContainer.snp.makeConstraints { make in
            make.width.height.equalTo(72)
        }

        iconView.snp.makeConstraints { make in
            make.center.equalToSuperview()
            make.width.height.equalTo(32)
        }

        unlockButton.snp.makeConstraints { make in
            make.width.greaterThanOrEqualTo(160)
            make.height.equalTo(48)
        }

        stack.snp.makeConstraints { make in
            make.centerY.equalTo(view.safeAreaLayoutGuide)
            make.leading.greaterThanOrEqualTo(view.safeAreaLayoutGuide).offset(32)
            make.trailing.lessThanOrEqualTo(view.safeAreaLayoutGuide).offset(-32)
            make.centerX.equalToSuperview()
        }

        hintLabel.snp.makeConstraints { make in
            make.leading.trailing.equalToSuperview().inset(32)
            make.bottom.equalTo(view.safeAreaLayoutGuide).offset(-24)
        }
    }

    private func bindManager() {
        manager.$isAuthenticating
            .receive(on: RunLoop.main)
            .sink { [weak self] _ in
                self?.render()
            }
            .store(in: &cancellables)

        manager.$errorMessage
            .receive(on: RunLoop.main)
            .sink { [weak self] _ in
                self?.render()
            }
            .store(in: &cancellables)
    }

    private func render() {
        let isAuthenticating = manager.isAuthenticating
        unlockButton.isEnabled = !isAuthenticating
        unlockButton.configuration?.title = localized(
            isAuthenticating ? "appLock.unlocking" : "appLock.unlock"
        )
        unlockButton.accessibilityValue = unlockButton.configuration?.title

        errorLabel.text = manager.errorMessage
        errorLabel.isHidden = manager.errorMessage == nil
    }

    private func attemptUnlock() {
        Task { [weak self] in
            await self?.manager.unlock()
        }
    }

    @objc private func handleUnlockTapped() {
        attemptUnlock()
    }
}
