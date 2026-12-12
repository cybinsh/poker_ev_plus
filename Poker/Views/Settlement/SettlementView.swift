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
            "确认删除这场多人结算？",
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
                title: "还没有多人结算记录",
                subtitle: "新建一场多人结算，记录每位玩家的初始分与结算分，总分不平时一键按比例配平并生成最简结算方案。",
                buttonTitle: "新建多人结算",
                action: {
                    PokerTheme.hapticImpact()
                    onRequestNewSettlement()
                }
            )
            .padding(.horizontal, 16)
            .padding(.top, 10)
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
                    Text("历史多人结算 · 共 \(settlements.count) 局")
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
        .contentMargins(.top, 4, for: .scrollContent)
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
    @Environment(AppLockManager.self) private var appLock

    @State private var navigationPath: [RecordsRoute] = []
    @State private var pendingSettlement: GameSettlement? = nil
    @State private var showNewTableSheet: Bool = false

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
                settlements: settlements,
                onRequestNewSettlement: { showNewTableSheet = true },
                onDuplicateSettlement: duplicateSettlement,
                onDeleteSettlement: deleteSettlement
            )
            .pokerPageNavigationBar(title: "结算") {
                Button {
                    PokerTheme.hapticImpact()
                    showNewTableSheet = true
                } label: {
                    Image(systemName: "plus.circle.fill")
                        .font(.title3)
                }
                .accessibilityLabel("新建多人结算")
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
                            subtitle: "请返回历史结算列表查看其他对局。"
                        )
                        .padding(16)
                        .background(PokerTheme.groupedBackground)
                    }
                case .session:
                    EmptyView()
                }
            }
            .sheet(isPresented: $showNewTableSheet) {
                NewSettlementSheet(
                    existingSettlement: nil,
                    suggestedLocations: suggestedLocations,
                    suggestedBlinds: suggestedBlinds,
                    lastGamePlayers: lastGamePlayerCandidates,
                    otherHistoricalPlayers: otherHistoricalPlayerCandidates
                ) { date, location, blinds, defaultBuyIn, durationHours, initialPlayers in
                    createSettlement(
                        date: date,
                        location: location,
                        blinds: blinds,
                        defaultBuyIn: defaultBuyIn,
                        durationHours: durationHours,
                        initialPlayers: initialPlayers
                    )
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

    private func createSettlement(
        date: Date,
        location: String,
        blinds: String,
        defaultBuyIn: Double,
        durationHours: Double,
        initialPlayers: [SelectablePlayerCandidate]
    ) {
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
