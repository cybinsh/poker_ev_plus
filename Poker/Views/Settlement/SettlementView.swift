import SwiftUI
import SwiftData
#if canImport(UIKit)
import UIKit
#elseif canImport(AppKit)
import AppKit
#endif

struct SettlementView: View {
    let sessions: [PokerSession]
    let settlements: [GameSettlement]

    @Environment(\.modelContext) private var modelContext
    @Environment(AppPreferences.self) private var preferences
    @Environment(\.colorScheme) private var colorScheme

    @State private var selectedSettlementID: UUID? = nil
    @State private var showHistorySheet: Bool = false
    @State private var showNewTableSheet: Bool = false
    @State private var showEditTableSheet: Bool = false
    @State private var showAddPlayerSheet: Bool = false
    @State private var editingPlayer: SettlementPlayer? = nil
    @State private var showBalancePreview: Bool = false
    @State private var quickPlayerName: String = ""
    @State private var copiedFeedback: Bool = false
    @State private var syncFeedback: String? = nil

    private var activeSettlement: GameSettlement? {
        if let id = selectedSettlementID,
           let match = settlements.first(where: { $0.id == id }) {
            return match
        }
        return settlements.first
    }

    private var suggestedLocations: [String] {
        PokerAnalyticsEngine.suggestedLocations(from: sessions.map(\.record))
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

    /// Suggested quick-pick players not yet seated in the active table (most recent table first).
    private var suggestedPlayerNamesForActiveTable: [String] {
        let currentNames = Set(activeSettlement?.players.map(\.name) ?? [])
        var ordered: [String] = []
        for candidate in lastGamePlayerCandidates where !currentNames.contains(candidate.name) {
            ordered.append(candidate.name)
        }
        for candidate in otherHistoricalPlayerCandidates where !currentNames.contains(candidate.name) {
            ordered.append(candidate.name)
        }
        return ordered
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                LazyVStack(spacing: 16) {
                    if let settlement = activeSettlement {
                        activeSettlementContent(settlement)
                    } else {
                        EmptyStateView(
                            title: "开始今天的全员结算",
                            subtitle: "记录每位牌友的买入与带走，自动核对是否平账；账目不平时支持一键按比例配平并生成最少转账方案。",
                            buttonTitle: "新建牌局账单",
                            action: { showNewTableSheet = true }
                        )
                    }
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 12)
            }
            .background(PokerTheme.groupedBackground)
            .navigationTitle("结算")
            .toolbar {
                ToolbarItem(placement: toolbarLeadingPlacement) {
                    Button {
                        showHistorySheet = true
                    } label: {
                        HStack(spacing: 4) {
                            Image(systemName: "clock.arrow.circlepath")
                            if settlements.count > 1 {
                                Text("\(settlements.count)")
                                    .font(.caption.weight(.semibold))
                                    .monospacedDigit()
                            }
                        }
                    }
                    .accessibilityLabel("历史牌局账单")
                }

                ToolbarItem(placement: toolbarTrailingPlacement) {
                    Button {
                        PokerTheme.hapticImpact()
                        showNewTableSheet = true
                    } label: {
                        Image(systemName: "plus.circle.fill")
                            .font(.title3)
                    }
                    .accessibilityLabel("新建牌局")
                }
            }
            .sheet(isPresented: $showHistorySheet) {
                SettlementHistorySheet(
                    settlements: settlements,
                    activeSettlementID: activeSettlement?.id,
                    onSelect: { selectedSettlementID = $0.id },
                    onDuplicate: { duplicateSettlement($0) },
                    onDelete: { deleteSettlement($0) },
                    onCreateNew: { showNewTableSheet = true }
                )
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
            .sheet(isPresented: $showEditTableSheet) {
                if let settlement = activeSettlement {
                    NewSettlementSheet(
                        existingSettlement: settlement,
                        suggestedLocations: suggestedLocations,
                        suggestedBlinds: suggestedBlinds,
                        lastGamePlayers: [],
                        otherHistoricalPlayers: []
                    ) { date, location, blinds, defaultBuyIn, durationHours, _ in
                        settlement.date = date
                        settlement.location = location
                        settlement.blinds = blinds
                        settlement.defaultBuyIn = defaultBuyIn
                        settlement.durationHours = durationHours
                        saveAndPersist(settlement)
                    }
                }
            }
            .sheet(isPresented: $showAddPlayerSheet) {
                if let settlement = activeSettlement {
                    SettlementPlayerEditorSheet(
                        player: nil,
                        defaultBuyIn: settlement.defaultBuyIn,
                        suggestedNames: suggestedPlayerNamesForActiveTable,
                        onSave: { name, buyIn, cashOut, isMe in
                            addPlayer(to: settlement, name: name, buyIn: buyIn, cashOut: cashOut, isMe: isMe)
                        },
                        onDelete: nil
                    )
                }
            }
            .sheet(item: $editingPlayer) { player in
                if let settlement = activeSettlement {
                    SettlementPlayerEditorSheet(
                        player: player,
                        defaultBuyIn: settlement.defaultBuyIn,
                        suggestedNames: suggestedPlayerNamesForActiveTable,
                        onSave: { name, buyIn, cashOut, isMe in
                            updatePlayer(player, in: settlement, name: name, buyIn: buyIn, cashOut: cashOut, isMe: isMe)
                        },
                        onDelete: {
                            deletePlayer(player, from: settlement)
                        }
                    )
                }
            }
            .sheet(isPresented: $showBalancePreview) {
                if let settlement = activeSettlement {
                    let result = SettlementEngine.proposeProportionalBalance(for: settlement.playerRecords)
                    BalancePreviewSheet(proposalResult: result) { proposal in
                        applyProposal(proposal, to: settlement)
                    }
                }
            }
        }
    }

    private var toolbarLeadingPlacement: ToolbarItemPlacement {
        #if os(iOS)
        .topBarLeading
        #else
        .navigation
        #endif
    }

    private var toolbarTrailingPlacement: ToolbarItemPlacement {
        #if os(iOS)
        .topBarTrailing
        #else
        .automatic
        #endif
    }

    @ViewBuilder
    private func activeSettlementContent(_ settlement: GameSettlement) -> some View {
        let records = settlement.playerRecords
        let summary = SettlementEngine.summary(for: records)
        let transfers = summary.isSettled ? SettlementEngine.computeTransfers(for: records) : []

        reconciliationHeroCard(settlement: settlement, summary: summary)
        playersCard(settlement: settlement)

        if summary.isSettled && !transfers.isEmpty {
            transfersCard(settlement: settlement, records: records, summary: summary, transfers: transfers)
        }

        if let mePlayer = settlement.sortedPlayers.first(where: \.isMe) {
            syncMySessionCard(settlement: settlement, mePlayer: mePlayer, summary: summary)
        }
    }

    // MARK: - Reconciliation Hero Card

    private func reconciliationHeroCard(settlement: GameSettlement, summary: SettlementSummary) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .center) {
                Button {
                    showEditTableSheet = true
                } label: {
                    HStack(spacing: 6) {
                        Text("\(PokerFormatters.fullDate(settlement.date)) · \(settlement.location)")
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
                        Image(systemName: "pencil")
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                    }
                }
                .buttonStyle(.plain)

                Spacer()

                Text("\(summary.playerCount) 人")
                    .font(.caption.weight(.medium))
                    .monospacedDigit()
                    .foregroundStyle(.secondary)
            }

            HStack(spacing: 0) {
                summaryColumn(
                    title: "总买入",
                    value: PokerFormatters.plainCurrency(summary.totalBuyIn),
                    color: .primary
                )

                Divider().frame(height: 32)

                summaryColumn(
                    title: "总带走",
                    value: PokerFormatters.plainCurrency(summary.totalCashOut),
                    color: .primary
                )

                Divider().frame(height: 32)

                summaryColumn(
                    title: discrepancyColumnTitle(summary),
                    value: discrepancyColumnValue(summary),
                    color: discrepancyColumnColor(summary)
                )
            }

            Divider()

            statusActionArea(settlement: settlement, summary: summary)
        }
        .pokerCard(padding: 18)
    }

    private func summaryColumn(title: String, value: String, color: Color) -> some View {
        VStack(spacing: 4) {
            Text(title)
                .font(.caption)
                .foregroundStyle(.secondary)
            Text(value)
                .font(.system(.title3, design: .rounded, weight: .bold))
                .monospacedDigit()
                .foregroundStyle(color)
                .lineLimit(1)
                .minimumScaleFactor(0.75)
        }
        .frame(maxWidth: .infinity)
    }

    private func discrepancyColumnTitle(_ summary: SettlementSummary) -> String {
        if summary.isSettled && summary.hasAdjustments {
            return "配平后差额"
        }
        switch summary.discrepancyState {
        case .balanced: return "差额"
        case .shortage: return "钱少了"
        case .surplus: return "钱多了"
        }
    }

    private func discrepancyColumnValue(_ summary: SettlementSummary) -> String {
        if summary.isSettled {
            return "0"
        }
        switch summary.discrepancyState {
        case .balanced:
            return "0"
        case .shortage(let amount):
            return "-\(PokerFormatters.plainCurrency(amount))"
        case .surplus(let amount):
            return "+\(PokerFormatters.plainCurrency(amount))"
        }
    }

    private func discrepancyColumnColor(_ summary: SettlementSummary) -> Color {
        if summary.playerCount == 0 { return .secondary }
        if summary.isSettled { return .green }
        switch summary.discrepancyState {
        case .balanced: return .green
        case .shortage: return .orange
        case .surplus: return .blue
        }
    }

    @ViewBuilder
    private func statusActionArea(settlement: GameSettlement, summary: SettlementSummary) -> some View {
        if summary.playerCount == 0 {
            HStack(spacing: 8) {
                Image(systemName: "person.badge.plus")
                    .foregroundStyle(.secondary)
                Text("在下方添加本场牌友并记录买入与带走")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
        } else if summary.isSettled {
            HStack(spacing: 10) {
                Image(systemName: "checkmark.seal.fill")
                    .foregroundStyle(.green)

                VStack(alignment: .leading, spacing: 2) {
                    Text(summary.hasAdjustments ? "已按比例配平，全桌账目对齐" : "账目完全对齐")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(.primary)

                    if summary.hasAdjustments {
                        switch summary.discrepancyState {
                        case .shortage(let amount):
                            Text("原钱少了 \(PokerFormatters.plainCurrency(amount))，已由水上玩家按盈利比例平摊")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        case .surplus(let amount):
                            Text("原钱多了 \(PokerFormatters.plainCurrency(amount))，已按亏损比例分给水下玩家")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        case .balanced:
                            EmptyView()
                        }
                    }
                }

                Spacer()

                if summary.hasAdjustments {
                    Button("撤销配平") {
                        PokerTheme.hapticSelection()
                        settlement.clearAdjustments()
                        saveAndPersist(settlement)
                    }
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.orange)
                }
            }
        } else {
            VStack(alignment: .leading, spacing: 10) {
                switch summary.discrepancyState {
                case .shortage(let amount):
                    HStack(spacing: 8) {
                        Image(systemName: "exclamationmark.triangle.fill")
                            .foregroundStyle(.orange)
                        Text("总带走比总买入多了 \(PokerFormatters.plainCurrency(amount))（现金池钱少了），可由水上玩家按赢钱比例平摊。")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }

                    Button {
                        PokerTheme.hapticImpact()
                        showBalancePreview = true
                    } label: {
                        Label("一键按比例配平（水上分摊）", systemImage: "scale.3d")
                            .font(.subheadline.weight(.semibold))
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 10)
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(.orange)

                case .surplus(let amount):
                    HStack(spacing: 8) {
                        Image(systemName: "info.circle.fill")
                            .foregroundStyle(.blue)
                        Text("总买入比总带走多了 \(PokerFormatters.plainCurrency(amount))（现金池钱多了），可按输钱比例分给水下玩家。")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }

                    Button {
                        PokerTheme.hapticImpact()
                        showBalancePreview = true
                    } label: {
                        Label("一键按比例配平（分给水下）", systemImage: "scale.3d")
                            .font(.subheadline.weight(.semibold))
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 10)
                    }
                    .buttonStyle(.borderedProminent)

                case .balanced:
                    EmptyView()
                }
            }
        }
    }

    // MARK: - Players Card

    private func playersCard(settlement: GameSettlement) -> some View {
        let sorted = settlement.sortedPlayers

        return VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("全员账目")
                    .font(.headline)
                Spacer()
                Button {
                    showAddPlayerSheet = true
                } label: {
                    Label("详细添加", systemImage: "person.badge.plus")
                        .font(.caption.weight(.semibold))
                }
            }

            HStack(spacing: 8) {
                TextField("输入玩家名（默认买/走 \(PokerFormatters.plainCurrency(settlement.defaultBuyIn))）", text: $quickPlayerName)
                    .font(.subheadline)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 9)
                    .background(
                        RoundedRectangle(cornerRadius: 10, style: .continuous)
                            .fill(PokerTheme.tertiaryBackground)
                    )
                    .onSubmit {
                        quickAddPlayer(to: settlement)
                    }

                Button("添加") {
                    quickAddPlayer(to: settlement)
                }
                .font(.subheadline.weight(.semibold))
                .buttonStyle(.borderedProminent)
                .disabled(quickPlayerName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            }

            if !suggestedPlayerNamesForActiveTable.isEmpty {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        ForEach(suggestedPlayerNamesForActiveTable.prefix(10), id: \.self) { candidate in
                            Button {
                                let matchedIsMe = (lastGamePlayerCandidates + otherHistoricalPlayerCandidates)
                                    .first(where: { $0.name == candidate })?.isMe ?? false
                                let assignMe = matchedIsMe && !settlement.players.contains(where: \.isMe)
                                addPlayer(
                                    to: settlement,
                                    name: candidate,
                                    buyIn: settlement.defaultBuyIn,
                                    cashOut: settlement.defaultBuyIn,
                                    isMe: assignMe
                                )
                                PokerTheme.hapticImpact()
                            } label: {
                                Label(candidate, systemImage: "plus")
                                    .font(.caption.weight(.medium))
                                    .foregroundStyle(.primary)
                                    .padding(.horizontal, 10)
                                    .padding(.vertical, 5)
                                    .background(
                                        Capsule(style: .continuous)
                                            .fill(PokerTheme.tertiaryBackground)
                                    )
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
            }

            if sorted.isEmpty {
                Text("还没有添加玩家，输入姓名或点击上方「详细添加」开始记账。")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, alignment: .center)
                    .padding(.vertical, 20)
            } else {
                VStack(spacing: 0) {
                    ForEach(Array(sorted.enumerated()), id: \.element.id) { index, player in
                        playerRow(player: player, settlement: settlement)
                            .padding(.vertical, 10)

                        if index < sorted.count - 1 {
                            Divider()
                                .padding(.leading, 14)
                        }
                    }
                }
            }
        }
        .pokerCard()
    }

    private func playerRow(player: SettlementPlayer, settlement: GameSettlement) -> some View {
        let record = player.record
        let color = PokerTheme.profitColor(
            for: record.finalNet,
            scheme: preferences.profitColorScheme,
            colorScheme: colorScheme
        )

        return HStack(spacing: 10) {
            Button {
                editingPlayer = player
            } label: {
                HStack(spacing: 10) {
                    RoundedRectangle(cornerRadius: 2, style: .continuous)
                        .fill(color)
                        .frame(width: 3.5, height: 38)

                    VStack(alignment: .leading, spacing: 4) {
                        HStack(spacing: 6) {
                            Text(player.name)
                                .font(.body.weight(.semibold))
                                .foregroundStyle(.primary)
                                .lineLimit(1)

                            if player.isMe {
                                Text("我")
                                    .font(.caption2.weight(.bold))
                                    .foregroundStyle(.white)
                                    .padding(.horizontal, 6)
                                    .padding(.vertical, 2)
                                    .background(
                                        Capsule(style: .continuous)
                                            .fill(Color.accentColor)
                                    )
                            }
                        }

                        Text("买 \(PokerFormatters.plainCurrency(player.buyIn)) · 走 \(PokerFormatters.plainCurrency(player.cashOut))")
                            .font(.caption)
                            .monospacedDigit()
                            .foregroundStyle(.secondary)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)

            Button {
                PokerTheme.hapticImpact()
                player.buyIn += settlement.defaultBuyIn
                settlement.clearAdjustments()
                saveAndPersist(settlement)
            } label: {
                Text("+1手")
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(Color.accentColor)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 5)
                    .background(
                        Capsule(style: .continuous)
                            .fill(Color.accentColor.opacity(0.12))
                    )
            }
            .buttonStyle(.plain)

            Button {
                editingPlayer = player
            } label: {
                VStack(alignment: .trailing, spacing: 2) {
                    Text(PokerFormatters.signedCurrency(record.finalNet))
                        .font(.system(.headline, design: .rounded, weight: .bold))
                        .monospacedDigit()
                        .foregroundStyle(color)

                    if record.hasAdjustment {
                        Text("原\(PokerFormatters.signedCurrency(record.rawNet)) 配\(PokerFormatters.signedCurrency(record.adjustment))")
                            .font(.system(size: 10, design: .rounded))
                            .monospacedDigit()
                            .foregroundStyle(.secondary)
                    }
                }
                .frame(minWidth: 74, alignment: .trailing)
            }
            .buttonStyle(.plain)
        }
    }

    // MARK: - Transfers & Share Card

    private func transfersCard(
        settlement: GameSettlement,
        records: [SettlementPlayerRecord],
        summary: SettlementSummary,
        transfers: [TransferInstruction]
    ) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text("最少转账方案")
                        .font(.headline)
                    Text("共 \(transfers.count) 笔转账即可清账")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }

                Spacer()

                Button {
                    let text = SettlementEngine.formatShareText(
                        date: settlement.date,
                        location: settlement.location,
                        blinds: settlement.blinds,
                        players: records,
                        summary: summary,
                        transfers: transfers
                    )
                    copyToClipboard(text)
                    PokerTheme.hapticImpact()
                    copiedFeedback = true
                    Task {
                        try? await Task.sleep(for: .seconds(2))
                        copiedFeedback = false
                    }
                } label: {
                    Label(copiedFeedback ? "已复制" : "复制发群", systemImage: copiedFeedback ? "checkmark" : "doc.on.doc")
                        .font(.caption.weight(.semibold))
                        .padding(.horizontal, 10)
                        .padding(.vertical, 6)
                        .background(
                            Capsule(style: .continuous)
                                .fill(Color.accentColor.opacity(0.14))
                        )
                }
                .buttonStyle(.plain)
            }

            VStack(spacing: 0) {
                ForEach(Array(transfers.enumerated()), id: \.element.id) { index, transfer in
                    HStack(spacing: 8) {
                        Text(transfer.fromName)
                            .font(.subheadline.weight(.semibold))
                        Image(systemName: "arrow.right")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(.secondary)
                        Text(transfer.toName)
                            .font(.subheadline.weight(.semibold))
                        Spacer()
                        Text(PokerFormatters.plainCurrency(transfer.amount))
                            .font(.system(.headline, design: .rounded, weight: .bold))
                            .monospacedDigit()
                            .foregroundStyle(.primary)
                    }
                    .padding(.vertical, 9)

                    if index < transfers.count - 1 {
                        Divider().opacity(0.5)
                    }
                }
            }
        }
        .pokerCard()
    }

    // MARK: - Sync My Session Card

    private func syncMySessionCard(
        settlement: GameSettlement,
        mePlayer: SettlementPlayer,
        summary: SettlementSummary
    ) -> some View {
        let record = mePlayer.record
        let alreadySynced = settlement.syncedSessionID != nil
            && sessions.contains(where: { $0.id == settlement.syncedSessionID })
        let color = PokerTheme.profitColor(
            for: record.finalNet,
            scheme: preferences.profitColorScheme,
            colorScheme: colorScheme
        )

        return VStack(alignment: .leading, spacing: 10) {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text("同步到我的个人战绩")
                        .font(.headline)
                    Text("「\(mePlayer.name)」买 \(PokerFormatters.plainCurrency(mePlayer.buyIn)) · 走 \(PokerFormatters.plainCurrency(mePlayer.cashOut)) · 最终 \(PokerFormatters.signedCurrency(record.finalNet))")
                        .font(.caption)
                        .monospacedDigit()
                        .foregroundStyle(.secondary)
                }

                Spacer()

                Text(PokerFormatters.signedCurrency(record.finalNet))
                    .font(.system(.title3, design: .rounded, weight: .bold))
                    .monospacedDigit()
                    .foregroundStyle(color)
            }

            Button {
                syncMeToPersonalLedger(settlement: settlement, mePlayer: mePlayer, summary: summary)
            } label: {
                Label(
                    alreadySynced ? "更新已同步的个人战绩" : "一键写入个人「战绩」",
                    systemImage: alreadySynced ? "arrow.triangle.2.circlepath" : "square.and.arrow.down"
                )
                .font(.subheadline.weight(.semibold))
                .frame(maxWidth: .infinity)
                .padding(.vertical, 10)
            }
            .buttonStyle(.bordered)

            if let syncFeedback {
                Text(syncFeedback)
                    .font(.caption)
                    .foregroundStyle(.green)
            }
        }
        .pokerCard()
    }

    // MARK: - Mutations & Disk Persistence

    private func saveAndPersist(_ settlement: GameSettlement) {
        try? modelContext.save()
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
        selectedSettlementID = newTable.id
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
        if selectedSettlementID == deletedID {
            selectedSettlementID = nil
        }
        modelContext.delete(settlement)
        try? modelContext.save()
        SettlementDiskStore.delete(id: deletedID)
    }

    private func quickAddPlayer(to settlement: GameSettlement) {
        let trimmed = quickPlayerName.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        addPlayer(
            to: settlement,
            name: trimmed,
            buyIn: settlement.defaultBuyIn,
            cashOut: settlement.defaultBuyIn,
            isMe: trimmed == "我" && !settlement.players.contains(where: \.isMe)
        )
        quickPlayerName = ""
        PokerTheme.hapticImpact()
    }

    private func addPlayer(
        to settlement: GameSettlement,
        name: String,
        buyIn: Double,
        cashOut: Double,
        isMe: Bool
    ) {
        if isMe {
            for existing in settlement.players {
                existing.isMe = false
            }
        }
        let nextOrder = (settlement.players.map(\.orderIndex).max() ?? -1) + 1
        let player = SettlementPlayer(
            name: name,
            buyIn: buyIn,
            cashOut: cashOut,
            adjustment: 0,
            isMe: isMe,
            orderIndex: nextOrder
        )
        player.settlement = settlement
        settlement.players.append(player)
        settlement.clearAdjustments()
        modelContext.insert(player)
        saveAndPersist(settlement)
    }

    private func updatePlayer(
        _ player: SettlementPlayer,
        in settlement: GameSettlement,
        name: String,
        buyIn: Double,
        cashOut: Double,
        isMe: Bool
    ) {
        let numbersChanged = abs(player.buyIn - buyIn) > 0.0001 || abs(player.cashOut - cashOut) > 0.0001
        if isMe {
            for existing in settlement.players where existing.id != player.id {
                existing.isMe = false
            }
        }
        player.name = name
        player.buyIn = buyIn
        player.cashOut = cashOut
        player.isMe = isMe
        if numbersChanged {
            settlement.clearAdjustments()
        }
        saveAndPersist(settlement)
    }

    private func deletePlayer(_ player: SettlementPlayer, from settlement: GameSettlement) {
        settlement.players.removeAll { $0.id == player.id }
        settlement.clearAdjustments()
        modelContext.delete(player)
        saveAndPersist(settlement)
    }

    private func applyProposal(_ proposal: BalanceProposal, to settlement: GameSettlement) {
        let map = proposal.adjustmentByPlayerID
        for player in settlement.players {
            player.adjustment = map[player.id] ?? 0
        }
        saveAndPersist(settlement)
    }

    private func syncMeToPersonalLedger(
        settlement: GameSettlement,
        mePlayer: SettlementPlayer,
        summary: SettlementSummary
    ) {
        let record = mePlayer.record
        let note: String = {
            if record.hasAdjustment {
                return "全员结算同步（\(summary.playerCount)人局，原始\(PokerFormatters.signedCurrency(record.rawNet))，配平\(PokerFormatters.signedCurrency(record.adjustment))）"
            }
            return "全员结算同步（\(summary.playerCount)人局）"
        }()

        if let syncedID = settlement.syncedSessionID,
           let existing = sessions.first(where: { $0.id == syncedID }) {
            existing.date = settlement.date
            existing.location = settlement.location
            existing.blinds = settlement.blinds
            existing.durationHours = settlement.durationHours
            existing.buyIn = mePlayer.buyIn
            existing.cashOut = mePlayer.cashOut + mePlayer.adjustment
            existing.netProfit = record.finalNet
            existing.notes = note
            syncFeedback = "已更新个人战绩记录 ✓"
        } else {
            let newSession = PokerSession(
                date: settlement.date,
                createdAt: Date(),
                blinds: settlement.blinds,
                durationHours: settlement.durationHours,
                netProfit: record.finalNet,
                buyIn: mePlayer.buyIn,
                cashOut: mePlayer.cashOut + mePlayer.adjustment,
                location: settlement.location,
                notes: note
            )
            modelContext.insert(newSession)
            settlement.syncedSessionID = newSession.id
            syncFeedback = "已成功同步到个人「战绩」✓"
        }

        saveAndPersist(settlement)
        PokerTheme.hapticImpact()
        Task {
            try? await Task.sleep(for: .seconds(3))
            syncFeedback = nil
        }
    }

    private func copyToClipboard(_ text: String) {
        #if canImport(UIKit)
        UIPasteboard.general.string = text
        #elseif canImport(AppKit)
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(text, forType: .string)
        #endif
    }
}
