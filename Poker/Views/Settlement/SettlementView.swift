import SwiftUI
import SwiftData

struct SettlementView: View {
    let sessions: [PokerSession]
    let settlements: [GameSettlement]

    @Environment(\.modelContext) private var modelContext
    @Environment(AppLockManager.self) private var appLock

    @State private var navigationPath: [UUID] = []
    @State private var pendingSettlement: GameSettlement? = nil
    @State private var showNewTableSheet: Bool = false
    @State private var settlementToDelete: GameSettlement? = nil

    /// Only suggest non-empty locations that already exist in historical settlements.
    private var suggestedLocations: [String] {
        var seen: Set<String> = []
        var result: [String] = []
        for table in settlements {
            let trimmed = table.location.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !trimmed.isEmpty, !seen.contains(trimmed) else { continue }
            seen.insert(trimmed)
            result.append(trimmed)
        }
        return result
    }

    private var suggestedBlinds: [String] {
        PokerAnalyticsEngine.suggestedBlinds(from: sessions.map(\.record))
    }

    /// Players from the most recent saved settlement (deduplicated, preserving order).
    private var lastGamePlayerCandidates: [SelectablePlayerCandidate] {
        guard let latest = settlements.first else { return [] }
        var seen: Set<String> = []
        var result: [SelectablePlayerCandidate] = []
        for player in latest.sortedPlayers {
            let trimmed = player.name.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !trimmed.isEmpty, !seen.contains(trimmed) else { continue }
            seen.insert(trimmed)
            result.append(SelectablePlayerCandidate(name: trimmed, isMe: player.isMe))
        }
        return result
    }

    /// Additional historical players from earlier settlements, sorted by frequency.
    private var otherHistoricalPlayerCandidates: [SelectablePlayerCandidate] {
        let lastNames = Set(lastGamePlayerCandidates.map(\.name))
        var counts: [String: Int] = [:]
        var isMeMap: [String: Bool] = [:]

        for table in settlements.dropFirst() {
            for player in table.sortedPlayers {
                let trimmed = player.name.trimmingCharacters(in: .whitespacesAndNewlines)
                guard !trimmed.isEmpty, !lastNames.contains(trimmed) else { continue }
                counts[trimmed, default: 0] += 1
                if player.isMe { isMeMap[trimmed] = true }
            }
        }

        return counts.sorted {
            if $0.value != $1.value { return $0.value > $1.value }
            return $0.key < $1.key
        }.map { name, _ in
            SelectablePlayerCandidate(name: name, isMe: isMeMap[name] ?? false)
        }
    }

    var body: some View {
        NavigationStack(path: $navigationPath) {
            Group {
                if settlements.isEmpty {
                    emptyHistoryView
                } else {
                    historyListView
                }
            }
            .pokerPageNavigationBar(title: "大富翁 · 结算") {
                Button {
                    PokerTheme.hapticImpact()
                    showNewTableSheet = true
                } label: {
                    Image(systemName: "plus.circle.fill")
                        .font(.title3)
                }
                .accessibilityLabel("新建大富翁结算")
            }
            .navigationDestination(for: UUID.self) { id in
                if let target = resolveSettlement(id: id) {
                    SettlementDetailView(
                        settlement: target,
                        sessions: sessions,
                        suggestedLocations: suggestedLocations,
                        suggestedBlinds: suggestedBlinds,
                        lastGamePlayerCandidates: lastGamePlayerCandidates,
                        otherHistoricalPlayerCandidates: otherHistoricalPlayerCandidates,
                        onSaveAndPersist: { saveAndPersist($0) },
                        onDeleteSettlement: { deleteSettlement($0) }
                    )
                } else {
                    EmptyStateView(
                        title: "该对局已删除",
                        subtitle: "请返回历史结算列表查看其他对局。"
                    )
                    .padding(16)
                    .background(PokerTheme.groupedBackground)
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
            .alert(
                "确认删除这场大富翁结算？",
                isPresented: Binding(
                    get: { settlementToDelete != nil },
                    set: { if !$0 { settlementToDelete = nil } }
                ),
                presenting: settlementToDelete
            ) { target in
                Button("删除", role: .destructive) {
                    deleteSettlement(target)
                    settlementToDelete = nil
                }
                Button("取消", role: .cancel) {
                    settlementToDelete = nil
                }
            } message: { target in
                Text("\(target.displayTitle) 的大富翁结算记录和本地存档文件将被删除，无法撤销。")
            }
        }
    }

    // MARK: - Root Views

    private var emptyHistoryView: some View {
        ScrollView {
            EmptyStateView(
                title: "还没有大富翁结算记录",
                subtitle: "新建一场大富翁多人银行结算，记录每位玩家的起始资产与终盘资产，银行盘点不平时一键按比例配平并生成最简划转方案。",
                buttonTitle: "新建大富翁结算",
                action: {
                    PokerTheme.hapticImpact()
                    showNewTableSheet = true
                }
            )
            .padding(.horizontal, 16)
            .padding(.vertical, 20)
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
                    Text("历史大富翁结算 · 共 \(settlements.count) 局")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(.secondary)
                    Spacer()
                }
                .textCase(nil)
            }
        }
        #if os(iOS)
        .listStyle(.insetGrouped)
        #else
        .listStyle(.inset)
        #endif
    }

    private func settlementHistoryRow(_ settlement: GameSettlement) -> some View {
        let summary = SettlementEngine.summary(for: settlement.playerRecords)
        let playerNamesPreview = settlement.sortedPlayers.map(\.name).joined(separator: "、")

        return VStack(alignment: .leading, spacing: 10) {
            NavigationLink(value: settlement.id) {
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

                        Text("\(summary.playerCount) 人 · 银行发放 \(PokerFormatters.plainCurrency(summary.totalBuyIn))")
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
                        duplicateSettlement(settlement)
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
                    duplicateSettlement(settlement)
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

    // MARK: - Helpers & Persistence

    private func resolveSettlement(id: UUID) -> GameSettlement? {
        if let found = settlements.first(where: { $0.id == id }) {
            return found
        }
        if let pending = pendingSettlement, pending.id == id {
            return pending
        }
        return nil
    }

    private func saveAndPersist(_ settlement: GameSettlement) {
        try? modelContext.save()
        guard !appLock.isDecoyMode else { return }
        let snapshot = SettlementDiskStore.buildSnapshot(
            id: settlement.id,
            date: settlement.date,
            location: settlement.location,
            blinds: settlement.blinds,
            defaultBuyIn: settlement.defaultBuyIn,
            durationHours: settlement.durationHours,
            syncedSessionID: settlement.syncedSessionID,
            players: settlement.playerRecords
        )
        _ = try? SettlementDiskStore.save(snapshot: snapshot)
    }

    private func createSettlement(
        date: Date,
        location: String,
        blinds: String,
        defaultBuyIn: Double,
        durationHours: Double,
        initialPlayers: [SelectablePlayerCandidate]
    ) {
        let newTable = GameSettlement(
            date: date,
            createdAt: Date(),
            location: location,
            blinds: blinds,
            defaultBuyIn: defaultBuyIn,
            durationHours: durationHours
        )
        modelContext.insert(newTable)

        var hasAssignedMe = false
        for (index, candidate) in initialPlayers.enumerated() {
            let markAsMe = candidate.isMe && !hasAssignedMe
            if markAsMe { hasAssignedMe = true }

            let player = SettlementPlayer(
                name: candidate.name,
                buyIn: defaultBuyIn,
                cashOut: defaultBuyIn,
                adjustment: 0,
                isMe: markAsMe,
                orderIndex: index
            )
            player.settlement = newTable
            newTable.players.append(player)
            modelContext.insert(player)
        }

        saveAndPersist(newTable)
        pendingSettlement = newTable
        navigationPath = [newTable.id]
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
        navigationPath.removeAll { $0 == deletedID }
        if pendingSettlement?.id == deletedID {
            pendingSettlement = nil
        }
        modelContext.delete(settlement)
        try? modelContext.save()
        if !appLock.isDecoyMode {
            SettlementDiskStore.delete(id: deletedID)
        }
    }
}
