import SwiftUI
import SwiftData

@main
struct MyApp: App {
    @Environment(\.scenePhase) private var scenePhase
    @State private var preferences = AppPreferences()
    @State private var appLock = AppLockManager()

    var body: some Scene {
        WindowGroup {
            ZStack {
                ContentView()
                    .environment(preferences)
                    .environment(appLock)

                if appLock.isPasscodeEnabled && !appLock.isUnlocked {
                    PasscodeLockView()
                        .environment(appLock)
                        .transition(.opacity)
                        .zIndex(2)
                } else if appLock.isPasscodeEnabled && scenePhase == .inactive {
                    PrivacyShieldView()
                        .transition(.opacity)
                        .zIndex(1)
                }
            }
            .animation(.easeInOut(duration: 0.2), value: appLock.isUnlocked)
            .onChange(of: scenePhase) { _, newPhase in
                if newPhase == .background {
                    appLock.lockIfNeeded()
                }
            }
        }
        .modelContainer(for: [PokerSession.self, GameSettlement.self, SettlementPlayer.self])
    }
}
