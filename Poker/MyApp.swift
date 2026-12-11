import SwiftUI
import SwiftData
#if canImport(UIKit)
import UIKit
#endif

@main
struct MyApp: App {
    @Environment(\.scenePhase) private var scenePhase
    @State private var preferences = AppPreferences()
    @State private var appLock: AppLockManager
    @State private var isAppInactive: Bool = false
    #if canImport(UIKit)
    @State private var privacyShield: PrivacyShieldController
    #endif

    init() {
        let lock = AppLockManager()
        _appLock = State(initialValue: lock)
        #if canImport(UIKit)
        _privacyShield = State(initialValue: PrivacyShieldController(appLock: lock))
        #endif
    }

    private var shouldShowLockScreen: Bool {
        appLock.isPasscodeEnabled && !appLock.isUnlocked
    }

    private var shouldShowPrivacyShield: Bool {
        appLock.isPasscodeEnabled && (isAppInactive || scenePhase != .active)
    }

    var body: some Scene {
        WindowGroup {
            Group {
                if shouldShowLockScreen {
                    PasscodeLockView()
                        .environment(appLock)
                } else {
                    ZStack {
                        ContentView()
                            .environment(preferences)
                            .environment(appLock)

                        if shouldShowPrivacyShield {
                            PrivacyShieldView()
                        }
                    }
                }
            }
            .onChange(of: scenePhase) { _, newPhase in
                switch newPhase {
                case .active:
                    isAppInactive = false
                case .inactive:
                    isAppInactive = true
                case .background:
                    isAppInactive = true
                    appLock.lockIfNeeded()
                @unknown default:
                    break
                }
            }
            #if canImport(UIKit)
            .onReceive(NotificationCenter.default.publisher(for: UIApplication.willResignActiveNotification)) { _ in
                isAppInactive = true
            }
            .onReceive(NotificationCenter.default.publisher(for: UIApplication.didBecomeActiveNotification)) { _ in
                isAppInactive = false
            }
            .onReceive(NotificationCenter.default.publisher(for: UIApplication.didEnterBackgroundNotification)) { _ in
                isAppInactive = true
                appLock.lockIfNeeded()
            }
            #endif
        }
        .modelContainer(for: [PokerSession.self, GameSettlement.self, SettlementPlayer.self])
    }
}
