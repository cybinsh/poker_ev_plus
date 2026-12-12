import SwiftUI
import SwiftData

struct SettlementListContentView: View {
    let settlements: [GameSettlement]
    let onRequestNewSettlement: () -> Void
    let onDuplicateSettlement: (GameSettlement) -> Void
    let onDeleteSettlement: (GameSettlement) -> Void

    @State private var settlementToDelete: GameSettlement? = nil

    var body: some View {
        Group {
            if settlements.isEmpty {
                emptyHistoryView
            } else {
                historyListView
            }
        }
        .alert(
            "确认删除这场多人对局？",
            isPresented: Binding(
                get: { settlementToDelete != nil },
                set: { if !$0 { settlementToDelete = nil } }
            ),
            presenting: settlementToDelete
        ) { target in
            Button("删除", role: .destructive) {
                onDeleteSettlement(target)
                settlementToDelete = nil
            }
            Button("取消", role: .cancel) {
                settlementToDelete = nil
            }
        } message: { target in
            Text("\(target.displayTitle) 的结算记录和本地存档文件将被删除，无法撤销。")
        }
    }

    // MARK: - Root Views

    private var emptyHistoryView: some View {
        ScrollView {
            EmptyStateView(
                title: "还没有多人对局记录",
                subtitle: "新建一场多人对局，记录每位玩家的买入与带出，总分不平时一键按比例配平并生成最简结算方案。",
                buttonTitle: "新建多人对局",
                action: {
                    PokerTheme.hapticImpact()
                    onRequestNewSettlement()
                }
            )
            .padding(.horizontal, 16)
            .padding(.top, 8)
            .padding(.bottom, 20)
        }
        .background(PokerTheme.groupedBackground)
    }

    private var historyListView: some View {
        List {
            Section {
                ForEach(settlements) { settlement in
                    settlementHistoryRow(settlement)
                }
            } header: {
                HStack {
                    Text("历史多人对局 · 共 \(settlements.count) 局")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(.secondary)
                    Spacer()
                }
                .textCase(nil)
            }
        }
        #if os(iOS)
        .listStyle(.insetGrouped)
        .listSectionSpacing(12)
        .contentMargins(.top, 0, for: .scrollContent)
        #else
        .listStyle(.inset)
        #endif
    }

    private func settlementHistoryRow(_ settlement: GameSettlement) -> some View {
        let summary = SettlementEngine.summary(for: settlement.playerRecords)
        let playerNamesPreview = settlement.sortedPlayers.map(\.name).joined(separator: "、")

        return VStack(alignment: .leading, spacing: 10) {
            NavigationLink(value: RecordsRoute.settlement(settlement.id)) {
                HStack(spacing: 12) {
                    VStack(alignment: .leading, spacing: 4) {
                        HStack(spacing: 6) {
                            Text(settlement.displayTitle)
                                .font(.subheadline.weight(.semibold))
                                .foregroundStyle(.primary)

                            if !settlement.blinds.isEmpty {
                                Text(settlement.blinds)
                                    .font(.caption2.weight(.medium))
                                    .monospacedDigit()
                                    .foregroundStyle(.secondary)
                                    .padding(.horizontal, 6)
                                    .padding(.vertical, 2)
                                    .background(
                                        Capsule(style: .continuous)
                                            .fill(PokerTheme.tertiaryBackground)
                                    )
                            }

                            if settlement.hasChipScaling {
                                Text(settlement.chipScaleLabel)
                                    .font(.caption2.weight(.semibold))
                                    .monospacedDigit()
                                    .foregroundStyle(Color.accentColor)
                                    .padding(.horizontal, 6)
                                    .padding(.vertical, 2)
                                    .background(
                                        Capsule(style: .continuous)
                                            .fill(Color.accentColor.opacity(0.12))
                                    )
                            }
                        }

                        Text("\(summary.playerCount) 人 · 总初始分 \(PokerFormatters.plainCurrency(summary.totalBuyIn))")
                            .font(.caption)
                            .monospacedDigit()
                            .foregroundStyle(.secondary)

                        if !playerNamesPreview.isEmpty {
                            Text(playerNamesPreview)
                                .font(.caption2)
                                .foregroundStyle(.secondary)
                                .lineLimit(1)
                        }
                    }

                    Spacer()

                    statusPill(summary: summary)
                }
                .padding(.vertical, 2)
            }

            if !settlement.players.isEmpty {
                HStack {
                    Spacer()
                    Button {
                        PokerTheme.hapticImpact()
                        onDuplicateSettlement(settlement)
                    } label: {
                        Label("复制全部 \(settlement.players.count) 人开新局", systemImage: "doc.on.doc")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(Color.accentColor)
                            .padding(.horizontal, 10)
                            .padding(.vertical, 5)
                            .background(
                                Capsule(style: .continuous)
                                    .fill(Color.accentColor.opacity(0.12))
                            )
                    }
                    .buttonStyle(.borderless)
                }
            }
        }
        .padding(.vertical, 4)
        .swipeActions(edge: .trailing, allowsFullSwipe: false) {
            Button(role: .destructive) {
                settlementToDelete = settlement
            } label: {
                Label("删除", systemImage: "trash")
            }

            if !settlement.players.isEmpty {
                Button {
                    PokerTheme.hapticImpact()
                    onDuplicateSettlement(settlement)
                } label: {
                    Label("复制人员", systemImage: "doc.on.doc")
                }
                .tint(.blue)
            }
        }
    }

    private func statusPill(summary: SettlementSummary) -> some View {
        let text: String
        let color: Color

        if summary.playerCount == 0 {
            text = "待录入"
            color = .secondary
        } else if summary.isSettled {
            text = summary.hasAdjustments ? "已配平" : "已对齐"
            color = .green
        } else {
            switch summary.discrepancyState {
            case .shortage(let amount):
                text = "少 \(PokerFormatters.plainCurrency(amount))"
                color = .orange
            case .surplus(let amount):
                text = "多 \(PokerFormatters.plainCurrency(amount))"
                color = .blue
            case .balanced:
                text = "已对齐"
                color = .green
            }
        }

        return Text(text)
            .font(.caption2.weight(.semibold))
            .monospacedDigit()
            .foregroundStyle(color)
            .padding(.horizontal, 8)
            .padding(.vertical, 4)
            .background(
                Capsule(style: .continuous)
                    .fill(color.opacity(0.14))
            )
    }
}

struct SettlementView: View {
    let sessions: [PokerSession]
    let settlements: [GameSettlement]

    @Environment(\.modelContext) private var modelContext
    @Environment(AppPreferences.self) private var preferences
    @Environment(AppLockManager.self) private var appLock

    @State private var navigationPath: [RecordsRoute] = []
    @State private var pendingSettlement: GameSettlement? = nil
    @State private var draftSettlementID: UUID? = nil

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
            SettlementListContentView(
                settlements: visibleSettlements,
                onRequestNewSettlement: { startQuickSettlement() },
                onDuplicateSettlement: duplicateSettlement,
                onDeleteSettlement: deleteSettlement
            )
            .pokerPageNavigationBar(title: "多人对局") {
                Button {
                    PokerTheme.hapticImpact()
                    startQuickSettlement()
                } label: {
                    Image(systemName: "plus.circle.fill")
                        .font(.title3)
                }
                .accessibilityLabel("新建多人对局")
            }
            .navigationDestination(for: RecordsRoute.self) { route in
                switch route {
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
                            subtitle: "请返回历史结算列表查看其他对局。"
                        )
                        .padding(16)
                        .background(PokerTheme.groupedBackground)
                    }
                case .session:
                    EmptyView()
                }
            }
            .onChange(of: navigationPath) { _, newPath in
                guard let draftID = draftSettlementID else { return }
                if !newPath.contains(.settlement(draftID)) {
                    draftSettlementID = nil
                    if let target = resolveSettlement(id: draftID) {
                        if pendingSettlement?.id == draftID {
                            pendingSettlement = nil
                        }
                        SettlementCreationHelper.deleteSettlement(
                            target,
                            context: modelContext,
                            isDecoyMode: appLock.isDecoyMode
                        )
                    }
                }
            }
        }
    }

    private func startQuickSettlement() {
        let created = SettlementCreationHelper.createQuickSettlement(
            preferences: preferences,
            context: modelContext,
            isDecoyMode: appLock.isDecoyMode
        )
        pendingSettlement = created
        draftSettlementID = created.id
        navigationPath = [.settlement(created.id)]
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

    private func createSettlement(
        date: Date,
        location: String,
        blinds: String,
        defaultBuyIn: Double,
        chipScaleDivisor: Double = 1.0,
        durationHours: Double,
        initialPlayers: [SelectablePlayerCandidate]
    ) {
        let created = SettlementCreationHelper.createSettlement(
            date: date,
            location: location,
            blinds: blinds,
            defaultBuyIn: defaultBuyIn,
            chipScaleDivisor: chipScaleDivisor,
            durationHours: durationHours,
            initialPlayers: initialPlayers,
            context: modelContext,
            isDecoyMode: appLock.isDecoyMode
        )
        pendingSettlement = created
        navigationPath = [.settlement(created.id)]
    }

    private func duplicateSettlement(_ source: GameSettlement) {
        let candidates = source.sortedPlayers.map {
            SelectablePlayerCandidate(name: $0.name, isMe: $0.isMe)
        }
        createSettlement(
            date: Date(),
            location: source.location,
            blinds: source.blinds,
            defaultBuyIn: source.defaultBuyIn,
            chipScaleDivisor: source.effectiveScaleDivisor,
            durationHours: source.durationHours,
            initialPlayers: candidates
        )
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
