import SwiftUI
import SwiftData
#if canImport(UIKit)
import UIKit
#elseif canImport(AppKit)
import AppKit
#endif

private enum InlinePlayerField: Hashable {
    case name(UUID)
    case buyIn(UUID)
    case cashOut(UUID)
}

struct SettlementDetailView: View {
    let settlement: GameSettlement
    let sessions: [PokerSession]
    let suggestedLocations: [String]
    let suggestedBlinds: [String]
    let lastGamePlayerCandidates: [SelectablePlayerCandidate]
    let otherHistoricalPlayerCandidates: [SelectablePlayerCandidate]
    let onSaveAndPersist: (GameSettlement) -> Void
    let onMarkEdited: (GameSettlement) -> Void
    let onDeleteSettlement: (GameSettlement) -> Void

    @Environment(\.modelContext) private var modelContext
    @Environment(AppPreferences.self) private var preferences
    @Environment(\.colorScheme) private var colorScheme

    @FocusState private var focusedField: InlinePlayerField?
    @State private var showEditTableSheet: Bool = false
    @State private var showBalancePreview: Bool = false
    @State private var showDeleteTableAlert: Bool = false
    @State private var copiedFeedback: Bool = false
    @State private var syncFeedback: String? = nil
    @State private var pendingSaveTask: Task<Void, Never>? = nil
    @State private var hasPendingChanges: Bool = false

    var body: some View {
        let records = settlement.playerRecords
        let summary = SettlementEngine.summary(for: records)
        let transfers = summary.isSettled ? SettlementEngine.computeTransfers(for: records) : []

        ScrollView {
            VStack(spacing: 16) {
                playersCard()
                reconciliationHeroCard(summary: summary)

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
        .scrollDismissesKeyboard(.interactively)
        .onDisappear {
            flushSaveIfNeeded()
        }
        .background(PokerTheme.groupedBackground)
        .navigationTitle("多人对局")
        #if os(iOS)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar(.visible, for: .navigationBar)
        .toolbarBackground(.visible, for: .navigationBar)
        #endif
        .toolbar {
            ToolbarItem(placement: .principal) {
                Text("多人对局")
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

            #if os(iOS)
            ToolbarItemGroup(placement: .keyboard) {
                Spacer()
                Button("完成") {
                    focusedField = nil
                }
                .fontWeight(.semibold)
            }
            #endif
        }
        .sheet(isPresented: $showEditTableSheet) {
            NewSettlementSheet(
                existingSettlement: settlement,
                suggestedLocations: suggestedLocations,
                suggestedBlinds: suggestedBlinds,
                lastGamePlayers: [],
                otherHistoricalPlayers: []
            ) { date, location, blinds, defaultBuyIn, durationHours, _ in
                onMarkEdited(settlement)
                settlement.date = date
                settlement.location = location
                settlement.blinds = blinds
                settlement.defaultBuyIn = defaultBuyIn
                settlement.durationHours = durationHours
                hasPendingChanges = true
                flushSaveIfNeeded()
            }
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

    // MARK: - 1. Players Inline Table Card (Top)

    private func playersCard() -> some View {
        let sorted = settlement.sortedPlayers

        return VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .center) {
                Text("全员积分")
                    .font(.headline)

                Spacer()

                Text("\(sorted.count) 人")
                    .font(.caption.weight(.medium))
                    .monospacedDigit()
                    .foregroundStyle(.secondary)
            }

            if sorted.isEmpty {
                Text("点击下方「新增玩家」添加第一行，直接输入名称、买入与带出。")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, alignment: .center)
                    .padding(.vertical, 18)
            } else {
                // Column Headers
                HStack(spacing: 6) {
                    Text("名称")
                        .frame(maxWidth: .infinity, alignment: .leading)
                    Text("买入")
                        .frame(width: 72, alignment: .trailing)
                    Text("带出")
                        .frame(width: 72, alignment: .trailing)
                    Text("净分")
                        .frame(width: 58, alignment: .trailing)
                    Color.clear
                        .frame(width: 24, height: 1)
                }
                .font(.caption2.weight(.semibold))
                .foregroundStyle(.secondary)
                .padding(.top, 2)

                VStack(spacing: 0) {
                    ForEach(Array(sorted.enumerated()), id: \.element.id) { index, player in
                        VStack(spacing: 0) {
                            InlineSettlementPlayerRow(
                                player: player,
                                profitColorScheme: preferences.profitColorScheme,
                                focusedField: $focusedField,
                                onChangeName: { newName in
                                    updatePlayerName(player, to: newName)
                                },
                                onChangeBuyIn: { newBuyIn in
                                    updatePlayerBuyIn(player, to: newBuyIn)
                                },
                                onChangeCashOut: { newCashOut in
                                    updatePlayerCashOut(player, to: newCashOut)
                                },
                                onDelete: {
                                    deletePlayer(player)
                                }
                            )
                            .padding(.vertical, 6)

                            if index < sorted.count - 1 {
                                Divider()
                                    .opacity(0.5)
                            }
                        }
                        .transition(.asymmetric(
                            insertion: .opacity.combined(with: .move(edge: .top)),
                            removal: .opacity
                        ))
                    }
                }
            }

            Button {
                appendNewPlayerRow()
            } label: {
                HStack(spacing: 6) {
                    Image(systemName: "plus.circle.fill")
                        .font(.subheadline.weight(.semibold))
                    Text("新增玩家")
                        .font(.subheadline.weight(.semibold))
                }
                .foregroundStyle(Color.accentColor)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 10)
                .background(
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .fill(Color.accentColor.opacity(0.11))
                )
            }
            .buttonStyle(.plain)
            .padding(.top, 4)
        }
        .pokerCard(padding: 16)
    }

    // MARK: - 2. Reconciliation Hero Card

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
                    title: "总买入",
                    value: PokerFormatters.plainCurrency(summary.totalBuyIn),
                    color: .primary
                )

                Divider().frame(height: 32)

                summaryColumn(
                    title: "总带出",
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
                Text("在上方添加玩家并填写买入与带出")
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
                        Text("总带出比总买入多出 \(PokerFormatters.plainCurrency(amount))（分差缺口），可由正收益玩家按比例平摊。")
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
                        Text("总买入比总带出多出 \(PokerFormatters.plainCurrency(amount))（分差盈余），可按比例分给负收益玩家。")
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

    // MARK: - 3. Transfers & Share Card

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
                        Text(transfer.fromName.isEmpty ? "未命名玩家" : transfer.fromName)
                            .font(.subheadline.weight(.semibold))
                        Image(systemName: "arrow.right")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(.secondary)
                        Text(transfer.toName.isEmpty ? "未命名玩家" : transfer.toName)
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

    // MARK: - 4. Sync My Session Card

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
                    Text("「\(mePlayer.name.isEmpty ? "我" : mePlayer.name)」买 \(PokerFormatters.plainCurrency(mePlayer.buyIn)) · 带 \(PokerFormatters.plainCurrency(mePlayer.cashOut)) · 最终 \(PokerFormatters.signedCurrency(record.finalNet))")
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

    private func scheduleSave() {
        onMarkEdited(settlement)
        hasPendingChanges = true
        pendingSaveTask?.cancel()
        pendingSaveTask = Task {
            try? await Task.sleep(for: .milliseconds(350))
            guard !Task.isCancelled else { return }
            flushSaveIfNeeded()
        }
    }

    private func flushSaveIfNeeded() {
        pendingSaveTask?.cancel()
        pendingSaveTask = nil
        guard hasPendingChanges else { return }
        hasPendingChanges = false
        onSaveAndPersist(settlement)
    }

    private func appendNewPlayerRow() {
        let wasKeyboardOpen = focusedField != nil
        let nextOrder = (settlement.players.map(\.orderIndex).max() ?? -1) + 1
        let newPlayer = SettlementPlayer(
            name: "",
            buyIn: settlement.defaultBuyIn,
            cashOut: settlement.defaultBuyIn,
            adjustment: 0,
            isMe: false,
            orderIndex: nextOrder
        )
        newPlayer.settlement = settlement

        withAnimation(.snappy(duration: 0.24, extraBounce: 0.0)) {
            settlement.players.append(newPlayer)
            settlement.clearAdjustments()
        }
        modelContext.insert(newPlayer)
        PokerTheme.hapticImpact()
        scheduleSave()

        let newID = newPlayer.id
        if wasKeyboardOpen {
            focusedField = .name(newID)
        } else {
            Task {
                try? await Task.sleep(for: .milliseconds(220))
                focusedField = .name(newID)
            }
        }
    }

    private func updatePlayerName(_ player: SettlementPlayer, to newName: String) {
        guard player.name != newName else { return }
        player.name = newName
        scheduleSave()
    }

    private func updatePlayerBuyIn(_ player: SettlementPlayer, to newBuyIn: Double) {
        let sanitized = max(newBuyIn, 0)
        guard abs(player.buyIn - sanitized) > 0.0001 else { return }
        player.buyIn = sanitized
        settlement.clearAdjustments()
        scheduleSave()
    }

    private func updatePlayerCashOut(_ player: SettlementPlayer, to newCashOut: Double) {
        let sanitized = max(newCashOut, 0)
        guard abs(player.cashOut - sanitized) > 0.0001 else { return }
        player.cashOut = sanitized
        settlement.clearAdjustments()
        scheduleSave()
    }

    private func deletePlayer(_ player: SettlementPlayer) {
        if case .name(let id) = focusedField, id == player.id { focusedField = nil }
        if case .buyIn(let id) = focusedField, id == player.id { focusedField = nil }
        if case .cashOut(let id) = focusedField, id == player.id { focusedField = nil }
        withAnimation(.snappy(duration: 0.22, extraBounce: 0.0)) {
            settlement.players.removeAll { $0.id == player.id }
            settlement.clearAdjustments()
        }
        player.settlement = nil
        modelContext.delete(player)
        PokerTheme.hapticSelection()
        scheduleSave()
    }

    private func applyProposal(_ proposal: BalanceProposal) {
        onMarkEdited(settlement)
        let map = proposal.adjustmentByPlayerID
        for player in settlement.players {
            player.adjustment = map[player.id] ?? 0
        }
        hasPendingChanges = true
        flushSaveIfNeeded()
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

        onMarkEdited(settlement)
        hasPendingChanges = true
        flushSaveIfNeeded()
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

// MARK: - Inline Editable Player Row

private struct InlineSettlementPlayerRow: View {
    let player: SettlementPlayer
    let profitColorScheme: ProfitColorScheme
    var focusedField: FocusState<InlinePlayerField?>.Binding
    let onChangeName: (String) -> Void
    let onChangeBuyIn: (Double) -> Void
    let onChangeCashOut: (Double) -> Void
    let onDelete: () -> Void

    @Environment(\.colorScheme) private var colorScheme

    @State private var nameText: String = ""
    @State private var buyInText: String = ""
    @State private var cashOutText: String = ""
    @State private var didInitialize: Bool = false

    private var netColor: Color {
        PokerTheme.profitColor(
            for: player.record.finalNet,
            scheme: profitColorScheme,
            colorScheme: colorScheme
        )
    }

    var body: some View {
        let record = player.record

        HStack(spacing: 6) {
            TextField("玩家名", text: $nameText)
                .font(.subheadline.weight(.medium))
                .focused(focusedField, equals: .name(player.id))
                .submitLabel(.done)
                .padding(.horizontal, 8)
                .padding(.vertical, 7)
                .frame(maxWidth: .infinity)
                .background(fieldBackground(isFocused: focusedField.wrappedValue == .name(player.id)))
                .onChange(of: nameText) { _, newValue in
                    guard didInitialize else { return }
                    onChangeName(newValue)
                }

            TextField("0", text: $buyInText)
                .font(.system(.subheadline, design: .rounded, weight: .medium))
                .monospacedDigit()
                .multilineTextAlignment(.trailing)
                #if os(iOS)
                .keyboardType(.decimalPad)
                #endif
                .focused(focusedField, equals: .buyIn(player.id))
                .padding(.horizontal, 7)
                .padding(.vertical, 7)
                .frame(width: 72)
                .background(fieldBackground(isFocused: focusedField.wrappedValue == .buyIn(player.id)))
                .onChange(of: buyInText) { _, newValue in
                    guard didInitialize else { return }
                    onChangeBuyIn(Self.parseAmount(newValue))
                }

            TextField("0", text: $cashOutText)
                .font(.system(.subheadline, design: .rounded, weight: .medium))
                .monospacedDigit()
                .multilineTextAlignment(.trailing)
                #if os(iOS)
                .keyboardType(.decimalPad)
                #endif
                .focused(focusedField, equals: .cashOut(player.id))
                .padding(.horizontal, 7)
                .padding(.vertical, 7)
                .frame(width: 72)
                .background(fieldBackground(isFocused: focusedField.wrappedValue == .cashOut(player.id)))
                .onChange(of: cashOutText) { _, newValue in
                    guard didInitialize else { return }
                    onChangeCashOut(Self.parseAmount(newValue))
                }

            VStack(alignment: .trailing, spacing: 1) {
                Text(PokerFormatters.signedCurrency(record.finalNet))
                    .font(.system(.subheadline, design: .rounded, weight: .bold))
                    .monospacedDigit()
                    .foregroundStyle(netColor)
                    .lineLimit(1)
                    .minimumScaleFactor(0.75)

                if record.hasAdjustment {
                    Text("配\(PokerFormatters.signedCurrency(record.adjustment))")
                        .font(.system(size: 9, design: .rounded))
                        .monospacedDigit()
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
            }
            .frame(width: 58, alignment: .trailing)

            Button {
                onDelete()
            } label: {
                Image(systemName: "minus.circle.fill")
                    .font(.system(size: 16))
                    .foregroundStyle(.secondary.opacity(0.65))
                    .frame(width: 24, height: 28)
            }
            .buttonStyle(.plain)
            .accessibilityLabel("删除玩家")
        }
        .onAppear {
            guard !didInitialize else { return }
            nameText = player.name
            buyInText = Self.formatEditableAmount(player.buyIn)
            cashOutText = Self.formatEditableAmount(player.cashOut)
            didInitialize = true
        }
        .onChange(of: player.name) { _, newValue in
            if focusedField.wrappedValue != .name(player.id), nameText != newValue {
                nameText = newValue
            }
        }
        .onChange(of: player.buyIn) { _, newValue in
            if focusedField.wrappedValue != .buyIn(player.id) {
                buyInText = Self.formatEditableAmount(newValue)
            }
        }
        .onChange(of: player.cashOut) { _, newValue in
            if focusedField.wrappedValue != .cashOut(player.id) {
                cashOutText = Self.formatEditableAmount(newValue)
            }
        }
        .onChange(of: focusedField.wrappedValue) { oldFocus, newFocus in
            if oldFocus == .buyIn(player.id) && newFocus != .buyIn(player.id) {
                buyInText = Self.formatEditableAmount(player.buyIn)
            }
            if oldFocus == .cashOut(player.id) && newFocus != .cashOut(player.id) {
                cashOutText = Self.formatEditableAmount(player.cashOut)
            }
        }
    }

    private func fieldBackground(isFocused: Bool) -> some View {
        RoundedRectangle(cornerRadius: 8, style: .continuous)
            .fill(PokerTheme.tertiaryBackground)
            .overlay(
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .strokeBorder(isFocused ? Color.accentColor.opacity(0.75) : Color.clear, lineWidth: 1)
            )
    }

    private static func parseAmount(_ text: String) -> Double {
        let cleaned = text
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .replacingOccurrences(of: ",", with: "")
        guard let value = Double(cleaned), value.isFinite else { return 0 }
        return max(value, 0)
    }

    private static func formatEditableAmount(_ value: Double) -> String {
        if abs(value.rounded() - value) < 0.001 {
            return "\(Int(value.rounded()))"
        }
        return String(format: "%.1f", value)
    }
}
