import SwiftUI
import SwiftData

private enum AppTab: Hashable {
    case home
    case records
    case createSettlement
    case analytics
    case profile
}

struct ContentView: View {
    @Environment(\.modelContext) private var modelContext
    @Environment(AppLockManager.self) private var appLock
    @Query(sort: \PokerSession.date, order: .reverse) private var sessions: [PokerSession]
    @Query(sort: \GameSettlement.createdAt, order: .reverse) private var settlements: [GameSettlement]

    @State private var selectedTab: AppTab = .home
    @State private var lastNonActionTab: AppTab = .home
    @State private var recordsSegment: RecordsSegment = .personal
    @State private var recordsNavigationPath: [RecordsRoute] = []
    @State private var pendingSettlement: GameSettlement? = nil

    @State private var showAddSession: Bool = false
    @State private var editingSession: PokerSession? = nil
    @State private var showNewSettlement: Bool = false
    @State private var showSettings: Bool = false

    private var records: [SessionRecord] {
        sessions.map(\.record)
    }

    private var suggestedSessionLocations: [String] {
        PokerAnalyticsEngine.suggestedLocations(from: records)
    }

    private var suggestedBlinds: [String] {
        PokerAnalyticsEngine.suggestedBlinds(from: records)
    }

    private var suggestedSettlementLocations: [String] {
        SettlementCreationHelper.suggestedLocations(from: settlements)
    }

    private var lastGamePlayerCandidates: [SelectablePlayerCandidate] {
        SettlementCreationHelper.lastGamePlayerCandidates(from: settlements)
    }

    private var otherHistoricalPlayerCandidates: [SelectablePlayerCandidate] {
        SettlementCreationHelper.otherHistoricalPlayerCandidates(from: settlements)
    }

    var body: some View {
        ZStack(alignment: .bottom) {
            TabView(selection: $selectedTab) {
                HomeView(onStartSessionTap: { showAddSession = true })
                    .tabItem {
                        Label("首页", systemImage: "square.grid.2x2")
                    }
                    .tag(AppTab.home)

                RecordsHubView(
                    sessions: sessions,
                    settlements: settlements,
                    segment: $recordsSegment,
                    navigationPath: $recordsNavigationPath,
                    pendingSettlement: $pendingSettlement,
                    onAddSessionTap: { showAddSession = true },
                    onEditSession: { session in editingSession = session },
                    onRequestNewSettlement: { showNewSettlement = true }
                )
                .tabItem {
                    Label("战绩", systemImage: "list.bullet.rectangle")
                }
                .tag(AppTab.records)

                Color.clear
                    .tabItem {
                        #if os(iOS)
                        Text("")
                        #else
                        Label("新建结算", systemImage: "plus.circle.fill")
                        #endif
                    }
                    .tag(AppTab.createSettlement)

                AnalyticsView(
                    sessions: sessions,
                    onSettingsTap: { showSettings = true },
                    onAddTap: { showAddSession = true }
                )
                .tabItem {
                    Label("统计", systemImage: "chart.bar.xaxis")
                }
                .tag(AppTab.analytics)

                ProfileView()
                    .tabItem {
                        Label("我的", systemImage: "person")
                    }
                    .tag(AppTab.profile)
            }

            #if os(iOS)
            VStack {
                Spacer()
                centerCreateButton
            }
            .ignoresSafeArea(.keyboard, edges: .bottom)
            #endif
        }
        .onChange(of: selectedTab) { _, newTab in
            if newTab == .createSettlement {
                selectedTab = lastNonActionTab
                PokerTheme.hapticImpact()
                showNewSettlement = true
            } else {
                lastNonActionTab = newTab
            }
        }
        .sheet(isPresented: $showAddSession) {
            SessionEditorView(
                existingSession: nil,
                suggestedLocations: suggestedSessionLocations,
                suggestedBlinds: suggestedBlinds
            )
        }
        .sheet(item: $editingSession) { session in
            SessionEditorView(
                existingSession: session,
                suggestedLocations: suggestedSessionLocations,
                suggestedBlinds: suggestedBlinds
            )
        }
        .sheet(isPresented: $showNewSettlement) {
            NewSettlementSheet(
                existingSettlement: nil,
                suggestedLocations: suggestedSettlementLocations,
                suggestedBlinds: suggestedBlinds,
                lastGamePlayers: lastGamePlayerCandidates,
                otherHistoricalPlayers: otherHistoricalPlayerCandidates
            ) { date, location, blinds, defaultBuyIn, durationHours, initialPlayers in
                let created = SettlementCreationHelper.createSettlement(
                    date: date,
                    location: location,
                    blinds: blinds,
                    defaultBuyIn: defaultBuyIn,
                    durationHours: durationHours,
                    initialPlayers: initialPlayers,
                    context: modelContext,
                    isDecoyMode: appLock.isDecoyMode
                )
                pendingSettlement = created
                recordsSegment = .settlement
                recordsNavigationPath = [.settlement(created.id)]
                selectedTab = .records
                lastNonActionTab = .records
            }
        }
        .sheet(isPresented: $showSettings) {
            SettingsView(sessions: sessions)
        }
    }

    #if os(iOS)
    private var centerCreateButton: some View {
        Button {
            PokerTheme.hapticImpact()
            showNewSettlement = true
        } label: {
            ZStack {
                Circle()
                    .fill(Color.accentColor)
                    .frame(width: 54, height: 54)
                    .shadow(color: Color.accentColor.opacity(0.32), radius: 8, x: 0, y: 4)

                Image(systemName: "plus")
                    .font(.system(size: 24, weight: .bold))
                    .foregroundStyle(.white)
            }
        }
        .buttonStyle(.plain)
        .accessibilityLabel("新建银行结算")
        .padding(.bottom, 6)
    }
    #endif
}

#Preview {
    ContentView()
        .environment(AppPreferences())
        .environment(AppLockManager())
        .modelContainer(for: [PokerSession.self, GameSettlement.self, SettlementPlayer.self], inMemory: true)
}
