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
    @Environment(AppPreferences.self) private var preferences
    @Environment(AppLockManager.self) private var appLock
    @Query(sort: \PokerSession.date, order: .reverse) private var sessions: [PokerSession]
    @Query(sort: \GameSettlement.createdAt, order: .reverse) private var settlements: [GameSettlement]

    @State private var selectedTab: AppTab = .home
    @State private var lastNonActionTab: AppTab = .home
    @State private var recordsSegment: RecordsSegment = .personal
    @State private var recordsNavigationPath: [RecordsRoute] = []
    @State private var pendingSettlement: GameSettlement? = nil
    @State private var draftSettlementID: UUID? = nil

    @State private var showAddSession: Bool = false
    @State private var editingSession: PokerSession? = nil

    private var records: [SessionRecord] {
        sessions.map(\.record)
    }

    private var suggestedSessionLocations: [String] {
        PokerAnalyticsEngine.suggestedLocations(from: records)
    }

    private var suggestedBlinds: [String] {
        PokerAnalyticsEngine.suggestedBlinds(from: records)
    }

    var body: some View {
        ZStack(alignment: .bottom) {
            TabView(selection: $selectedTab) {
                HomeView(onStartGameTap: { startNewMultiplayerGame() })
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
                    draftSettlementID: $draftSettlementID,
                    onAddSessionTap: { showAddSession = true },
                    onEditSession: { session in editingSession = session },
                    onRequestNewSettlement: { startNewMultiplayerGame() }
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
                        Label("新建对局", systemImage: "plus.circle.fill")
                        #endif
                    }
                    .tag(AppTab.createSettlement)

                AnalyticsView(
                    sessions: sessions,
                    onAddTap: { showAddSession = true }
                )
                .tabItem {
                    Label("统计", systemImage: "chart.bar.xaxis")
                }
                .tag(AppTab.analytics)

                ProfileView(sessions: sessions, settlements: settlements)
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
                startNewMultiplayerGame()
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
    }

    private func startNewMultiplayerGame() {
        // Discard any previous untouched draft before opening a new one
        if let existingDraftID = draftSettlementID,
           let oldDraft = settlements.first(where: { $0.id == existingDraftID })
               ?? (pendingSettlement?.id == existingDraftID ? pendingSettlement : nil) {
            SettlementCreationHelper.deleteSettlement(
                oldDraft,
                context: modelContext,
                isDecoyMode: appLock.isDecoyMode
            )
            draftSettlementID = nil
        }

        let created = SettlementCreationHelper.createQuickSettlement(
            preferences: preferences,
            context: modelContext,
            isDecoyMode: appLock.isDecoyMode
        )
        pendingSettlement = created
        draftSettlementID = created.id
        recordsSegment = .settlement
        recordsNavigationPath = [.settlement(created.id)]
        selectedTab = .records
        lastNonActionTab = .records
    }

    #if os(iOS)
    private var centerCreateButton: some View {
        Button {
            PokerTheme.hapticImpact()
            startNewMultiplayerGame()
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
        .accessibilityLabel("新建多人对局")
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
