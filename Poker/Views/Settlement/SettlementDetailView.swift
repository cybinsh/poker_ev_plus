import SwiftUI
import SwiftData
#if canImport(UIKit)
import UIKit
#elseif canImport(AppKit)
import AppKit
#endif

struct SettlementDetailView: View {
    let settlement: GameSettlement
    let sessions: [PokerSession]
    let suggestedLocations: [String]
    let suggestedBlinds: [String]
    let lastGamePlayerCandidates: [SelectablePlayerCandidate]
    let otherHistoricalPlayerCandidates: [SelectablePlayerCandidate]
    let onSaveAndPersist: (GameSettlement) -> Void
    let onDeleteSettlement: (GameSettlement) -> Void

    @Environment(\.modelContext) private var modelContext
    @Environment(AppPreferences.self) private var preferences
    @Environment(\.colorScheme) private var colorScheme

    @State private var showEditTableSheet: Bool = false
    @State private var showAddPlayerSheet: Bool = false
    @State private var editingPlayer: SettlementPlayer? = nil
    @State private var showBalancePreview: Bool = false
    @State private var showDeleteTableAlert: Bool = false
    @State private var quickPlayerName: String = ""
    @State private var copiedFeedback: Bool = false
    @State private var syncFeedback: String? = nil

    private var suggestedPlayerNamesForTable: [String] {
        let currentNames = Set(settlement.players.map(\.name))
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
        let records = settlement.playerRecords
        let summary = SettlementEngine.summary(for: records)
        let transfers = summary.isSettled ? SettlementEngine.computeTransfers(for: records) : []

        ScrollView {
            LazyVStack(spacing: 16) {
                reconciliationHeroCard(summary: summary)
                playersCard()

                if summary.isSettled && !transfers.isEmpty {
                    transfersCard(records: records, summary: summary, transfers: transfers)
                }

                if let mePlayer = settlement.sortedPlayers.first(where: \.isMe) {
                    syncMySessionCard(mePlayer: mePlayer, summary: summary)
                }
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 12)
        }
        .background(PokerTheme.groupedBackground)
        .navigationTitle("多人结算")
        #if os(iOS)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar(.visible, for: .navigationBar)
        .toolbarBackground(.visible, for: .navigationBar)
        #endif
        .toolbar {
            ToolbarItem(placement: .principal) {
                Text("多人结算")
                    .font(.headline.weight(.semibold))
                    .foregroundStyle(.primary)
                    .lineLimit(1)
            }

            ToolbarItemGroup(placement: toolbarTrailingPlacement) {
                Button {
                    showEditTableSheet = true
                } label: {
                    Image(systemName: "slider.horizontal.3")
                }
                .accessibilityLabel("编辑对局信息")

                Button(role: .destructive) {
                    showDeleteTableAlert = true
                } label: {
                    Image(systemName: "trash")
                }
                .accessibilityLabel("删除本局结算")
            }
        }
        .sheet(isPresented: $showEditTableSheet) {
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
                onSaveAndPersist(settlement)
            }
        }
        .sheet(isPresented: $showAddPlayerSheet) {
            SettlementPlayerEditorSheet(
                player: nil,
                defaultBuyIn: settlement.defaultBuyIn,
                suggestedNames: suggestedPlayerNamesForTable,
                onSave: { name, buyIn, cashOut, isMe in
                    addPlayer(name: name, buyIn: buyIn, cashOut: cashOut, isMe: isMe)
                },
                onDelete: nil
            )
        }
        .sheet(item: $editingPlayer) { player in
            SettlementPlayerEditorSheet(
                player: player,
                defaultBuyIn: settlement.defaultBuyIn,
                suggestedNames: suggestedPlayerNamesForTable,
                onSave: { name, buyIn, cashOut, isMe in
                    updatePlayer(player, name: name, buyIn: buyIn, cashOut: cashOut, isMe: isMe)
                },
                onDelete: {
                    deletePlayer(player)
                }
            )
        }
        .sheet(isPresented: $showBalancePreview) {
            let result = SettlementEngine.proposeProportionalBalance(for: settlement.playerRecords)
            BalancePreviewSheet(proposalResult: result) { proposal in
                applyProposal(proposal)
            }
        }
        .alert("确认删除这场对局结算？", isPresented: $showDeleteTableAlert) {
            Button("删除", role: .destructive) {
                onDeleteSettlement(settlement)
            }
            Button("取消", role: .cancel) {}
        } message: {
            Text("\(settlement.displayTitle) 的结算记录和本地存档文件将被删除，无法撤销。")
        }
    }

    private var toolbarTrailingPlacement: ToolbarItemPlacement {
        #if os(iOS)
        .topBarTrailing
        #else
        .automatic
        #endif
    }

    // MARK: - Reconciliation Hero Card

    private func reconciliationHeroCard(summary: SettlementSummary) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .center) {
                Button {
                    showEditTableSheet = true
                } label: {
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
                    title: "总初始分",
                    value: PokerFormatters.plainCurrency(summary.totalBuyIn),
                    color: .primary
                )

                Divider().frame(height: 32)

                summaryColumn(
                    title: "总结算分",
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

            statusActionArea(summary: summary)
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
        case .shortage: return "分差缺口"
        case .surplus: return "分差盈余"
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
    private func statusActionArea(summary: SettlementSummary) -> some View {
        if summary.playerCount == 0 {
            HStack(spacing: 8) {
                Image(systemName: "person.badge.plus")
                    .foregroundStyle(.secondary)
                Text("在下方添加本场玩家并记录初始分与结算分")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
        } else if summary.isSettled {
            HStack(spacing: 10) {
                Image(systemName: "checkmark.seal.fill")
                    .foregroundStyle(.green)

                VStack(alignment: .leading, spacing: 2) {
                    Text(summary.hasAdjustments ? "已按比例配平，全员总分已平" : "总分已平，无需配平")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(.primary)

                    if summary.hasAdjustments {
                        switch summary.discrepancyState {
                        case .shortage(let amount):
                            Text("原分差缺口 \(PokerFormatters.plainCurrency(amount))，已由正收益玩家按比例平摊")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        case .surplus(let amount):
                            Text("原分差盈余 \(PokerFormatters.plainCurrency(amount))，已按比例分给负收益玩家")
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
                        onSaveAndPersist(settlement)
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
                        Text("总结算分比总初始分多出 \(PokerFormatters.plainCurrency(amount))（分差缺口），可由正收益玩家按比例平摊。")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }

                    Button {
                        PokerTheme.hapticImpact()
                        showBalancePreview = true
                    } label: {
                        Label("一键按比例配平（正收益分摊）", systemImage: "scale.3d")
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
                        Text("总初始分比总结算分多出 \(PokerFormatters.plainCurrency(amount))（分差盈余），可按比例分给负收益玩家。")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }

                    Button {
                        PokerTheme.hapticImpact()
                        showBalancePreview = true
                    } label: {
                        Label("一键按比例配平（分给负收益）", systemImage: "scale.3d")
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

    private func playersCard() -> some View {
        let sorted = settlement.sortedPlayers

        return VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("全员积分")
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
                TextField("输入玩家名（默认起/终 \(PokerFormatters.plainCurrency(settlement.defaultBuyIn))）", text: $quickPlayerName)
                    .font(.subheadline)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 9)
                    .background(
                        RoundedRectangle(cornerRadius: 10, style: .continuous)
                            .fill(PokerTheme.tertiaryBackground)
                    )
                    .onSubmit {
                        quickAddPlayer()
                    }

                Button("添加") {
                    quickAddPlayer()
                }
                .font(.subheadline.weight(.semibold))
                .buttonStyle(.borderedProminent)
                .disabled(quickPlayerName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            }

            if !suggestedPlayerNamesForTable.isEmpty {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        ForEach(suggestedPlayerNamesForTable.prefix(10), id: \.self) { candidate in
                            Button {
                                let matchedIsMe = (lastGamePlayerCandidates + otherHistoricalPlayerCandidates)
                                    .first(where: { $0.name == candidate })?.isMe ?? false
                                let assignMe = matchedIsMe && !settlement.players.contains(where: \.isMe)
                                addPlayer(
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
                Text("还没有添加玩家，输入姓名或点击上方「详细添加」开始计分。")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, alignment: .center)
                    .padding(.vertical, 20)
            } else {
                VStack(spacing: 0) {
                    ForEach(Array(sorted.enumerated()), id: \.element.id) { index, player in
                        playerRow(player: player)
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

    private func playerRow(player: SettlementPlayer) -> some View {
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

                        Text("初 \(PokerFormatters.plainCurrency(player.buyIn)) · 结 \(PokerFormatters.plainCurrency(player.cashOut))")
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
                onSaveAndPersist(settlement)
            } label: {
                Text("+1份")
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
        records: [SettlementPlayerRecord],
        summary: SettlementSummary,
        transfers: [TransferInstruction]
    ) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text("最简结算方案")
                        .font(.headline)
                    Text("共 \(transfers.count) 笔玩家间划转即可完成本局结算")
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
                    Text("「\(mePlayer.name)」起 \(PokerFormatters.plainCurrency(mePlayer.buyIn)) · 终 \(PokerFormatters.plainCurrency(mePlayer.cashOut)) · 最终 \(PokerFormatters.signedCurrency(record.finalNet))")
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
                syncMeToPersonalLedger(mePlayer: mePlayer, summary: summary)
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

    // MARK: - Mutations

    private func quickAddPlayer() {
        let trimmed = quickPlayerName.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        addPlayer(
            name: trimmed,
            buyIn: settlement.defaultBuyIn,
            cashOut: settlement.defaultBuyIn,
            isMe: trimmed == "我" && !settlement.players.contains(where: \.isMe)
        )
        quickPlayerName = ""
        PokerTheme.hapticImpact()
    }

    private func addPlayer(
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
        onSaveAndPersist(settlement)
    }

    private func updatePlayer(
        _ player: SettlementPlayer,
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
        onSaveAndPersist(settlement)
    }

    private func deletePlayer(_ player: SettlementPlayer) {
        settlement.players.removeAll { $0.id == player.id }
        settlement.clearAdjustments()
        modelContext.delete(player)
        onSaveAndPersist(settlement)
    }

    private func applyProposal(_ proposal: BalanceProposal) {
        let map = proposal.adjustmentByPlayerID
        for player in settlement.players {
            player.adjustment = map[player.id] ?? 0
        }
        onSaveAndPersist(settlement)
    }

    private func syncMeToPersonalLedger(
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

        let syncedLocation = settlement.location.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            ? "其他"
            : settlement.location

        if let syncedID = settlement.syncedSessionID,
           let existing = sessions.first(where: { $0.id == syncedID }) {
            existing.date = settlement.date
            existing.location = syncedLocation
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
                location: syncedLocation,
                notes: note
            )
            modelContext.insert(newSession)
            settlement.syncedSessionID = newSession.id
            syncFeedback = "已成功同步到个人「战绩」✓"
        }

        onSaveAndPersist(settlement)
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
