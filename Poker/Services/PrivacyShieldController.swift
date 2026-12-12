#if canImport(UIKit)
import UIKit

/// Covers all windows (including presented `.sheet`, `.fullScreenCover`, and `.alert` modals)
/// synchronously inside UIKit lifecycle notifications, BEFORE iOS captures the app-switcher
/// snapshot. This prevents stale app content from flashing when returning from background.
@MainActor
final class PrivacyShieldController {
    private weak var appLock: AppLockManager?
    private weak var preferences: AppPreferences?
    private var shieldWindow: UIWindow?
    nonisolated(unsafe) private var observers: [NSObjectProtocol] = []

    init(appLock: AppLockManager, preferences: AppPreferences) {
        self.appLock = appLock
        self.preferences = preferences
        registerNotifications()
    }

    deinit {
        for observer in observers {
            NotificationCenter.default.removeObserver(observer)
        }
    }

    private func registerNotifications() {
        let nc = NotificationCenter.default

        // Use queue: nil so callbacks run synchronously inline on the posting (main) thread
        // before UIKit advances to app-switcher snapshotting.
        observers.append(
            nc.addObserver(
                forName: UIApplication.willResignActiveNotification,
                object: nil,
                queue: nil
            ) { [weak self] _ in
                MainActor.assumeIsolated {
                    self?.handleWillResignActive()
                }
            }
        )

        observers.append(
            nc.addObserver(
                forName: UIApplication.didEnterBackgroundNotification,
                object: nil,
                queue: nil
            ) { [weak self] _ in
                MainActor.assumeIsolated {
                    self?.handleDidEnterBackground()
                }
            }
        )

        observers.append(
            nc.addObserver(
                forName: UIApplication.didBecomeActiveNotification,
                object: nil,
                queue: nil
            ) { [weak self] _ in
                MainActor.assumeIsolated {
                    self?.handleDidBecomeActive()
                }
            }
        )
    }

    private func handleWillResignActive() {
        guard let appLock, appLock.isPasscodeEnabled else { return }
        // Only cover while unlocked (when app content or a sheet is visible).
        // When already locked, PasscodeLockView is the sole root view and should stay visible
        // during Face ID / Touch ID system prompts.
        if appLock.isUnlocked {
            showShieldWindow()
        }
    }

    private func handleDidEnterBackground() {
        guard let appLock, appLock.isPasscodeEnabled else { return }
        showShieldWindow()
        appLock.lockIfNeeded()
    }

    private func handleDidBecomeActive() {
        guard shieldWindow != nil else { return }
        // Wait one runloop turn so SwiftUI commits PasscodeLockView (or ContentView) before removing the shield.
        DispatchQueue.main.async { [weak self] in
            guard UIApplication.shared.applicationState == .active else { return }
            self?.hideShieldWindow()
        }
    }

    private func showShieldWindow() {
        if let existing = shieldWindow {
            existing.overrideUserInterfaceStyle = preferences?.appearanceMode.userInterfaceStyle ?? .unspecified
            existing.isHidden = false
            existing.layoutIfNeeded()
            CATransaction.flush()
            return
        }

        let scenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
        guard let scene = scenes.first(where: {
            $0.activationState == .foregroundActive || $0.activationState == .foregroundInactive
        }) ?? scenes.first else {
            return
        }

        let window = UIWindow(windowScene: scene)
        window.windowLevel = .alert + 1
        window.overrideUserInterfaceStyle = preferences?.appearanceMode.userInterfaceStyle ?? .unspecified
        window.backgroundColor = .systemGroupedBackground
        window.rootViewController = makeShieldViewController()
        window.isHidden = false
        window.layoutIfNeeded()
        CATransaction.flush()
        shieldWindow = window
    }

    private func hideShieldWindow() {
        shieldWindow?.isHidden = true
        shieldWindow?.rootViewController = nil
        shieldWindow = nil
    }

    private func makeShieldViewController() -> UIViewController {
        let controller = UIViewController()
        controller.view.backgroundColor = .systemGroupedBackground

        let accentColor = UIColor(named: "AccentColor") ?? .systemBlue

        let badge = UIView()
        badge.translatesAutoresizingMaskIntoConstraints = false
        badge.backgroundColor = accentColor.withAlphaComponent(0.14)
        badge.layer.cornerRadius = 20
        badge.layer.cornerCurve = .continuous

        let iconConfig = UIImage.SymbolConfiguration(pointSize: 28, weight: .semibold)
        let iconView = UIImageView(image: UIImage(systemName: "lock.fill", withConfiguration: iconConfig))
        iconView.translatesAutoresizingMaskIntoConstraints = false
        iconView.tintColor = accentColor
        iconView.contentMode = .scaleAspectFit
        badge.addSubview(iconView)

        let titleLabel = UILabel()
        titleLabel.translatesAutoresizingMaskIntoConstraints = false
        titleLabel.text = "德州记"
        titleLabel.textColor = .label
        titleLabel.textAlignment = .center
        if let roundedDescriptor = UIFont.preferredFont(forTextStyle: .title2)
            .fontDescriptor
            .withDesign(.rounded)?
            .withSymbolicTraits(.traitBold) {
            titleLabel.font = UIFont(descriptor: roundedDescriptor, size: 0)
        } else {
            titleLabel.font = .boldSystemFont(ofSize: 22)
        }

        let stack = UIStackView(arrangedSubviews: [badge, titleLabel])
        stack.translatesAutoresizingMaskIntoConstraints = false
        stack.axis = .vertical
        stack.alignment = .center
        stack.spacing = 12

        controller.view.addSubview(stack)

        NSLayoutConstraint.activate([
            badge.widthAnchor.constraint(equalToConstant: 64),
            badge.heightAnchor.constraint(equalToConstant: 64),
            iconView.centerXAnchor.constraint(equalTo: badge.centerXAnchor),
            iconView.centerYAnchor.constraint(equalTo: badge.centerYAnchor),
            stack.centerXAnchor.constraint(equalTo: controller.view.centerXAnchor),
            stack.centerYAnchor.constraint(equalTo: controller.view.centerYAnchor)
        ])

        return controller
    }
}
#endif
