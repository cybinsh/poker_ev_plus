import SwiftUI
import SwiftData

enum RecordsRoute: Hashable {
    case session(UUID)
    case settlement(UUID)
}

enum RecordsSegment: String, CaseIterable, Identifiable {
    case personal = "个人战绩"
    case settlement = "银行结算"

    var id: String { rawValue }
}

struct RecordsHubView: View {
    let sessions: [PokerSession]
    let settlements: [GameSettlement]
    @Binding var segment: RecordsSegment
    @Binding var navigationPath: [RecordsRoute]
    @Binding var pendingSettlement: GameSettlement?
    let onAddSessionTap: () -> Void
    let onEditSession: (PokerSession) -> Void
    let onRequestNewSettlement: () -> Void

    @Environment(\.modelContext) private var modelContext
    @Environment(AppLockManager.self) private var appLock

    @State private var historySortOption: HistorySortOption = .dateDescending

    private var suggestedLocations: [String] {
        SettlementCreationHelper.suggestedLocations(from: settlements)
    }

    private var suggestedBlinds: [String] {
        SettlementCreationHelper.suggestedBlinds(from: sessions)
    }

    private var lastGamePlayerCandidates: [SelectablePlayerCandidate] {
        SettlementCreationHelper.lastGamePlayerCandidates(from: settlements)
    }

    private var otherHistoricalPlayerCandidates: [SelectablePlayerCandidate] {
        SettlementCreationHelper.otherHistoricalPlayerCandidates(from: settlements)
    }

    var body: some View {
        NavigationStack(path: $navigationPath) {
            VStack(spacing: 0) {
                Picker("战绩分类", selection: $segment) {
                    ForEach(RecordsSegment.allCases) { item in
                        Text(item.rawValue).tag(item)
                    }
                }
                .pickerStyle(.segmented)
                .padding(.horizontal, 16)
                .padding(.vertical, 8)
                .background(PokerTheme.groupedBackground)
                .onChange(of: segment) { _, _ in
                    PokerTheme.hapticSelection()
                }

                Group {
                    switch segment {
                    case .personal:
                        HistoryView(
                            sessions: sessions,
                            onAddTap: onAddSessionTap,
                            onEditSession: onEditSession,
                            sortOption: $historySortOption,
                            embeddedInHub: true
                        )
                    case .settlement:
                        SettlementListContentView(
                            settlements: settlements,
                            onRequestNewSettlement: onRequestNewSettlement,
                            onDuplicateSettlement: duplicateSettlement,
                            onDeleteSettlement: deleteSettlement
                        )
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
            .background(PokerTheme.groupedBackground)
            .pokerPageNavigationBar(title: "大富翁 · 战绩") {
                if segment == .personal {
                    Menu {
                        Picker("排序方式", selection: $historySortOption) {
                            ForEach(HistorySortOption.allCases) { option in
                                Text(option.rawValue).tag(option)
                            }
                        }
                    } label: {
                        Image(systemName: "arrow.up.arrow.down.circle")
                    }
                    .accessibilityLabel("排序")

                    Button {
                        PokerTheme.hapticImpact()
                        onAddSessionTap()
                    } label: {
                        Image(systemName: "plus.circle.fill")
                            .font(.title3)
                    }
                    .accessibilityLabel("新增战绩")
                } else {
                    Button {
                        PokerTheme.hapticImpact()
                        onRequestNewSettlement()
                    } label: {
                        Image(systemName: "plus.circle.fill")
                            .font(.title3)
                    }
                    .accessibilityLabel("新建大富翁结算")
                }
            }
            .navigationDestination(for: RecordsRoute.self) { route in
                switch route {
                case .session(let id):
                    if let target = sessions.first(where: { $0.id == id }) {
                        SessionDetailView(
                            session: target,
                            allRecords: sessions.map(\.record),
                            onEdit: { onEditSession(target) }
                        )
                    } else {
                        EmptyStateView(
                            title: "该战绩已删除",
                            subtitle: "请返回个人战绩列表查看其他记录。"
                        )
                        .padding(16)
                        .background(PokerTheme.groupedBackground)
                    }
                case .settlement(let id):
                    if let target = resolveSettlement(id: id) {
                        SettlementDetailView(
                            settlement: target,
                            sessions: sessions,
                            suggestedLocations: suggestedLocations,
                            suggestedBlinds: suggestedBlinds,
                            lastGamePlayerCandidates: lastGamePlayerCandidates,
                            otherHistoricalPlayerCandidates: otherHistoricalPlayerCandidates,
                            onSaveAndPersist: { settlement in
                                SettlementCreationHelper.saveAndPersist(
                                    settlement,
                                    context: modelContext,
                                    isDecoyMode: appLock.isDecoyMode
                                )
                            },
                            onDeleteSettlement: { settlement in
                                deleteSettlement(settlement)
                            }
                        )
                    } else {
                        EmptyStateView(
                            title: "该对局已删除",
                            subtitle: "请返回银行结算列表查看其他对局。"
                        )
                        .padding(16)
                        .background(PokerTheme.groupedBackground)
                    }
                }
            }
        }
    }

    private func resolveSettlement(id: UUID) -> GameSettlement? {
        if let found = settlements.first(where: { $0.id == id }) {
            return found
        }
        if let pending = pendingSettlement, pending.id == id {
            return pending
        }
        return nil
    }

    private func duplicateSettlement(_ source: GameSettlement) {
        let candidates = source.sortedPlayers.map {
            SelectablePlayerCandidate(name: $0.name, isMe: $0.isMe)
        }
        let created = SettlementCreationHelper.createSettlement(
            date: Date(),
            location: source.location,
            blinds: source.blinds,
            defaultBuyIn: source.defaultBuyIn,
            durationHours: source.durationHours,
            initialPlayers: candidates,
            context: modelContext,
            isDecoyMode: appLock.isDecoyMode
        )
        pendingSettlement = created
        navigationPath = [.settlement(created.id)]
    }

    private func deleteSettlement(_ settlement: GameSettlement) {
        let deletedID = settlement.id
        navigationPath.removeAll { $0 == .settlement(deletedID) }
        if pendingSettlement?.id == deletedID {
            pendingSettlement = nil
        }
        SettlementCreationHelper.deleteSettlement(
            settlement,
            context: modelContext,
            isDecoyMode: appLock.isDecoyMode
        )
    }
}
