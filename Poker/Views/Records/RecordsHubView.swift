import SwiftUI
import SwiftData

enum RecordsRoute: Hashable {
    case session(UUID)
    case settlement(UUID)
    case settlementDate(UUID)
}

enum RecordsSegment: String, CaseIterable, Identifiable {
    case personal = "个人战绩"
    case settlement = "多人对局"

    var id: String { rawValue }
}

struct RecordsHubView: View {
    let sessions: [PokerSession]
    let settlements: [GameSettlement]
    @Binding var segment: RecordsSegment
    @Binding var navigationPath: [RecordsRoute]
    @Binding var pendingSettlement: GameSettlement?
    @Binding var draftSettlementID: UUID?
    let onAddSessionTap: () -> Void
    let onEditSession: (PokerSession) -> Void
    let onRequestNewSettlement: () -> Void

    @Environment(\.modelContext) private var modelContext
    @Environment(AppLockManager.self) private var appLock

    @State private var historySortOption: HistorySortOption = .dateDescending

    private var visibleSettlements: [GameSettlement] {
        guard let draftID = draftSettlementID else { return settlements }
        return settlements.filter { $0.id != draftID }
    }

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
                VStack(spacing: 12) {
                    Picker("战绩分类", selection: Binding(
                        get: { segment },
                        set: { newValue in
                            withAnimation(.snappy(duration: 0.24)) {
                                segment = newValue
                            }
                        }
                    )) {
                        ForEach(RecordsSegment.allCases) { item in
                            Text(item.rawValue).tag(item)
                        }
                    }
                    .pickerStyle(.segmented)
                    .onChange(of: segment) { _, _ in
                        PokerTheme.hapticSelection()
                    }

                    Button {
                        PokerTheme.hapticImpact()
                        if segment == .personal {
                            onAddSessionTap()
                        } else {
                            onRequestNewSettlement()
                        }
                    } label: {
                        HStack(spacing: 6) {
                            Image(systemName: "plus.circle.fill")
                                .font(.subheadline.weight(.semibold))
                            Text(segment == .personal ? "新增历史战绩" : "新增多人对局")
                                .font(.subheadline.weight(.semibold))
                        }
                        .foregroundStyle(Color.accentColor)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 10)
                        .background(
                            RoundedRectangle(cornerRadius: 12, style: .continuous)
                                .fill(Color.accentColor.opacity(0.12))
                        )
                    }
                    .buttonStyle(.plain)
                }
                .padding(.horizontal, 16)
                .padding(.top, 12)
                .padding(.bottom, 4)
                .background(PokerTheme.groupedBackground)
                .simultaneousGesture(
                    DragGesture(minimumDistance: 28, coordinateSpace: .local)
                        .onEnded { value in
                            let dx = value.translation.width
                            let dy = value.translation.height
                            guard abs(dx) > abs(dy) * 1.4, abs(dx) > 36 else { return }
                            if dx < 0 && segment == .personal {
                                withAnimation(.snappy(duration: 0.24)) {
                                    segment = .settlement
                                }
                            } else if dx > 0 && segment == .settlement {
                                withAnimation(.snappy(duration: 0.24)) {
                                    segment = .personal
                                }
                            }
                        }
                )

                #if os(iOS)
                TabView(selection: $segment) {
                    HistoryView(
                        sessions: sessions,
                        onAddTap: onAddSessionTap,
                        onEditSession: onEditSession,
                        onSelectSession: { session in
                            navigationPath.append(.session(session.id))
                        },
                        sortOption: $historySortOption,
                        embeddedInHub: true
                    )
                    .tag(RecordsSegment.personal)

                    SettlementListContentView(
                        settlements: visibleSettlements,
                        onSelectSettlement: { settlement in
                            navigationPath.append(.settlement(settlement.id))
                        },
                        onRequestNewSettlement: onRequestNewSettlement,
                        onDuplicateSettlement: duplicateSettlement,
                        onDeleteSettlement: deleteSettlement
                    )
                    .tag(RecordsSegment.settlement)
                }
                .tabViewStyle(.page(indexDisplayMode: .never))
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                #else
                ZStack {
                    HistoryView(
                        sessions: sessions,
                        onAddTap: onAddSessionTap,
                        onEditSession: onEditSession,
                        onSelectSession: { session in
                            navigationPath.append(.session(session.id))
                        },
                        sortOption: $historySortOption,
                        embeddedInHub: true
                    )
                    .opacity(segment == .personal ? 1 : 0)
                    .allowsHitTesting(segment == .personal)
                    .accessibilityHidden(segment != .personal)

                    SettlementListContentView(
                        settlements: visibleSettlements,
                        onSelectSettlement: { settlement in
                            navigationPath.append(.settlement(settlement.id))
                        },
                        onRequestNewSettlement: onRequestNewSettlement,
                        onDuplicateSettlement: duplicateSettlement,
                        onDeleteSettlement: deleteSettlement
                    )
                    .opacity(segment == .settlement ? 1 : 0)
                    .allowsHitTesting(segment == .settlement)
                    .accessibilityHidden(segment != .settlement)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                #endif
            }
            .background(PokerTheme.groupedBackground)
            .pokerPageNavigationBar(title: "战绩") {
                EmptyView()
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
                            locationLastPerHand: SettlementCreationHelper.latestPerHandByLocation(
                                from: settlements,
                                excluding: target.id
                            ),
                            suggestedBlinds: suggestedBlinds,
                            lastGamePlayerCandidates: lastGamePlayerCandidates,
                            otherHistoricalPlayerCandidates: otherHistoricalPlayerCandidates,
                            onSaveAndPersist: { settlement in
                                if draftSettlementID == settlement.id {
                                    draftSettlementID = nil
                                }
                                SettlementCreationHelper.saveAndPersist(
                                    settlement,
                                    context: modelContext,
                                    isDecoyMode: appLock.isDecoyMode
                                )
                            },
                            onMarkEdited: { settlement in
                                if draftSettlementID == settlement.id {
                                    draftSettlementID = nil
                                }
                            },
                            onDeleteSettlement: { settlement in
                                deleteSettlement(settlement)
                            }
                        )
                    } else {
                        EmptyStateView(
                            title: "该对局已删除",
                            subtitle: "请返回多人对局列表查看其他对局。"
                        )
                        .padding(16)
                        .background(PokerTheme.groupedBackground)
                    }
                case .settlementDate(let id):
                    if let target = resolveSettlement(id: id) {
                        SettlementDatePickerPage(initialDate: target.date) { newDate in
                            guard !Calendar.current.isDate(target.date, inSameDayAs: newDate) else { return }
                            if draftSettlementID == target.id {
                                draftSettlementID = nil
                            }
                            target.date = newDate
                            SettlementCreationHelper.saveAndPersist(
                                target,
                                context: modelContext,
                                isDecoyMode: appLock.isDecoyMode
                            )
                        }
                    } else {
                        EmptyView()
                    }
                }
            }
            .onChange(of: navigationPath) { _, newPath in
                guard let draftID = draftSettlementID else { return }
                if !newPath.contains(.settlement(draftID)) {
                    discardUntouchedDraft(id: draftID)
                }
            }
        }
    }

    private func discardUntouchedDraft(id: UUID) {
        draftSettlementID = nil
        if let target = resolveSettlement(id: id) {
            if pendingSettlement?.id == id {
                pendingSettlement = nil
            }
            SettlementCreationHelper.deleteSettlement(
                target,
                context: modelContext,
                isDecoyMode: appLock.isDecoyMode
            )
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
        let perHand = source.defaultBuyIn > 0 ? source.defaultBuyIn : 200
        let created = SettlementCreationHelper.createSettlement(
            date: Date(),
            location: source.location,
            blinds: source.blinds,
            defaultBuyIn: perHand,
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
        if draftSettlementID == deletedID {
            draftSettlementID = nil
        }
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
