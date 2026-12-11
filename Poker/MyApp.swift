import SwiftUI
import SwiftData

@main
struct MyApp: App {
    @State private var preferences = AppPreferences()

    var body: some Scene {
        WindowGroup {
            ContentView()
                .environment(preferences)
        }
        .modelContainer(for: [PokerSession.self, GameSettlement.self, SettlementPlayer.self])
    }
}
