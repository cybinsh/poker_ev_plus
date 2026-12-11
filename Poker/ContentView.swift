import SwiftUI
import SwiftData

private enum AppTab: Hashable {
    case overview
    case history
    case settlement
    case analytics
}

struct ContentView: View {
    @Environment(\.modelContext) private var modelContext
    @Query(sort: \PokerSession.date, order: .reverse) private var sessions: [PokerSession]
    @Query(sort: \GameSettlement.createdAt, order: .reverse) private var settlements: [GameSettlement]

    @State private var selectedTab: AppTab = .overview
    @State private var tabHistory: [AppTab] = []
    @State private var isNavigatingBack: Bool = false
    @State private var showAddSession: Bool = false
    @State private var editingSession: PokerSession? = nil
    @State private var showSettings: Bool = false

    private var canGoBack: Bool {
        !tabHistory.isEmpty || selectedTab != .overview
    }

    private func navigateBack() {
        isNavigatingBack = true
        if let previous = tabHistory.popLast() {
            selectedTab = previous
        } else if selectedTab != .overview {
            selectedTab = .overview
        } else {
            isNavigatingBack = false
        }
    }

    private var records: [SessionRecord] {
        sessions.map(\.record)
    }

    private var suggestedLocations: [String] {
        PokerAnalyticsEngine.suggestedLocations(from: records)
    }

    private var suggestedBlinds: [String] {
        PokerAnalyticsEngine.suggestedBlinds(from: records)
    }

    var body: some View {
        TabView(selection: $selectedTab) {
            OverviewView(
                sessions: sessions,
                canGoBack: canGoBack,
                onBackTap: navigateBack,
                onAddTap: { showAddSession = true },
                onSettingsTap: { showSettings = true },
                onViewAllHistory: { selectedTab = .history },
                onEditSession: { session in editingSession = session }
            )
            .tabItem {
                Label("概览", systemImage: "chart.line.uptrend.xyaxis")
            }
            .tag(AppTab.overview)

            HistoryView(
                sessions: sessions,
                canGoBack: canGoBack,
                onBackTap: navigateBack,
                onAddTap: { showAddSession = true },
                onEditSession: { session in editingSession = session }
            )
            .tabItem {
                Label("战绩", systemImage: "list.bullet.rectangle")
            }
            .tag(AppTab.history)

            SettlementView(
                sessions: sessions,
                settlements: settlements,
                canGoBack: canGoBack,
                onBackTap: navigateBack
            )
            .tabItem {
                Label("结算", systemImage: "scale.3d")
            }
            .tag(AppTab.settlement)

            AnalyticsView(
                sessions: sessions,
                canGoBack: canGoBack,
                onBackTap: navigateBack,
                onSettingsTap: { showSettings = true },
                onAddTap: { showAddSession = true }
            )
            .tabItem {
                Label("统计", systemImage: "chart.bar.xaxis")
            }
            .tag(AppTab.analytics)
        }
        .onChange(of: selectedTab) { oldTab, newTab in
            guard oldTab != newTab else { return }
            if isNavigatingBack {
                isNavigatingBack = false
                return
            }
            if tabHistory.last != oldTab {
                tabHistory.append(oldTab)
                if tabHistory.count > 30 {
                    tabHistory.removeFirst()
                }
            }
        }
        .task {
            InitialSeedData.seedIfNeeded(context: modelContext)
        }
        .sheet(isPresented: $showAddSession) {
            SessionEditorView(
                existingSession: nil,
                suggestedLocations: suggestedLocations,
                suggestedBlinds: suggestedBlinds
            )
        }
        .sheet(item: $editingSession) { session in
            SessionEditorView(
                existingSession: session,
                suggestedLocations: suggestedLocations,
                suggestedBlinds: suggestedBlinds
            )
        }
        .sheet(isPresented: $showSettings) {
            SettingsView(sessions: sessions)
        }
    }
}

#Preview {
    ContentView()
        .environment(AppPreferences())
        .modelContainer(for: [PokerSession.self, GameSettlement.self, SettlementPlayer.self], inMemory: true)
}
