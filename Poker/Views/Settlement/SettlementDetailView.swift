import SwiftUI
import SwiftData
#if canImport(UIKit)
import UIKit
#elseif canImport(AppKit)
import AppKit
#endif

private enum InlinePlayerField: Hashable {
    case name(UUID)
    case buyInHands(UUID)
    case cashOut(UUID)
    case customPerHand
    case customScaleDivisor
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
    @State private var swipedRowID: UUID? = nil
    @State private var showCustomPerHandEditor: Bool = false
    @State private var customPerHandText: String = ""
    @State private var showCustomScaleEditor: Bool = false
    @State private var customScaleText: String = ""
    @State private var showEditTableSheet: Bool = false
    @State private var showBalancePreview: Bool = false
    @State private var showDeleteTableAlert: Bool = false
    @State private var copiedFeedback: Bool = false
    @State private var syncFeedback: String? = nil
    @State private var pendingSaveTask: Task<Void, Never>? = nil
    @State private var hasPendingChanges: Bool = false

    private var effectivePerHand: Double {
        settlement.defaultBuyIn > 0 ? settlement.defaultBuyIn : 400
    }

    private var effectiveScaleDivisor: Double {
        settlement.effectiveScaleDivisor
    }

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
        .onChange(of: focusedField) { _, newValue in
            if newValue != nil && swipedRowID != nil {
                withAnimation(.snappy(duration: 0.2)) {
                    swipedRowID = nil
                }
            }
        }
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
                    if focusedField == .customPerHand {
                        commitCustomPerHand()
                    } else if focusedField == .customScaleDivisor {
                        commitCustomScaleDivisor()
                    } else {
                        focusedField = nil
                    }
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
                settlement.durationHours = durationHours
                if abs(settlement.defaultBuyIn - defaultBuyIn) > 0.0001 {
                    updatePerHandBuyIn(to: defaultBuyIn, flushImmediately: true)
                } else {
                    hasPendingChanges = true
                    flushSaveIfNeeded()
                }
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
        let perHand = effectivePerHand
        let divisor = effectiveScaleDivisor

        return VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .center) {
                Text("全员积分")
                    .font(.headline)

                Spacer()

                Text("\(sorted.count) 人 · 左滑删除")
                    .font(.caption.weight(.medium))
                    .monospacedDigit()
                    .foregroundStyle(.secondary)
            }

            tableRulesSelectorBar(perHand: perHand, divisor: divisor)

            if sorted.isEmpty {
                Text("点击下方「新增玩家」添加第一行，直接输入名称、买入手数与带出。")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, alignment: .center)
                    .padding(.vertical, 18)
            } else {
                // Column Headers (no trailing delete column)
                HStack(spacing: 6) {
                    Text("名称")
                        .frame(maxWidth: .infinity, alignment: .leading)
                    Text("买入(手)")
                        .frame(width: 96, alignment: .center)
                    Text("带出")
                        .frame(width: 68, alignment: .trailing)
                    Text("净分")
                        .frame(width: 58, alignment: .trailing)
                }
                .font(.caption2.weight(.semibold))
                .foregroundStyle(.secondary)
                .padding(.top, 2)

                VStack(spacing: 0) {
                    ForEach(Array(sorted.enumerated()), id: \.element.id) { index, player in
                        VStack(spacing: 0) {
                            SwipeToDeleteRow(
                                rowID: player.id,
                                openRowID: $swipedRowID,
                                onDelete: {
                                    deletePlayer(player)
                                }
                            ) {
                                InlineSettlementPlayerRow(
                                    player: player,
                                    perHandBuyIn: perHand,
                                    scaleDivisor: divisor,
                                    profitColorScheme: preferences.profitColorScheme,
                                    focusedField: $focusedField,
                                    onChangeName: { newName in
                                        updatePlayerName(player, to: newName)
                                    },
                                    onChangeBuyIn: { newBuyIn in
                                        updatePlayerBuyIn(player, to: newBuyIn)
                                    },
                                    onQuickAddHand: {
                                        addOneHand(for: player)
                                    },
                                    onChangeCashOut: { newCashOut in
                                        updatePlayerCashOut(player, to: newCashOut)
                                    }
                                )
                                .padding(.vertical, 6)
                            }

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
        .pokerCard(padding: 14)
    }

    // MARK: - Top Selector: 每手 & 放大器

    private func tableRulesSelectorBar(perHand: Double, divisor: Double) -> some View {
        let isPerHand200 = abs(perHand - 200) < 0.001
        let isPerHand400 = abs(perHand - 400) < 0.001
        let isCustomPerHand = !isPerHand200 && !isPerHand400

        let isScale1 = abs(divisor - 1) < 0.001
        let isScale10 = abs(divisor - 10) < 0.001
        let isCustomScale = !isScale1 && !isScale10

        return VStack(spacing: 8) {
            // Row 1: 每手 200 / 400 / 自定义
            HStack(spacing: 6) {
                Text("每手")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.secondary)
                    .frame(width: 40, alignment: .leading)

                selectorChip(title: "200", selected: isPerHand200 && !showCustomPerHandEditor) {
                    showCustomPerHandEditor = false
                    if focusedField == .customPerHand { focusedField = nil }
                    updatePerHandBuyIn(to: 200)
                }

                selectorChip(title: "400", selected: isPerHand400 && !showCustomPerHandEditor) {
                    showCustomPerHandEditor = false
                    if focusedField == .customPerHand { focusedField = nil }
                    updatePerHandBuyIn(to: 400)
                }

                selectorChip(
                    title: isCustomPerHand ? "自定义 \(PokerFormatters.plainCurrency(perHand))" : "自定义",
                    selected: isCustomPerHand || showCustomPerHandEditor
                ) {
                    withAnimation(.snappy(duration: 0.2)) {
                        showCustomScaleEditor = false
                        showCustomPerHandEditor.toggle()
                    }
                    if showCustomPerHandEditor {
                        customPerHandText = Self.formatEditableNumber(perHand)
                        focusedField = .customPerHand
                    } else if focusedField == .customPerHand {
                        focusedField = nil
                    }
                }

                Spacer(minLength: 0)
            }

            if showCustomPerHandEditor {
                HStack(spacing: 8) {
                    Text("每手筹码")
                        .font(.caption)
                        .foregroundStyle(.secondary)

                    TextField("例如 500", text: $customPerHandText)
                        .font(.system(.subheadline, design: .rounded, weight: .semibold))
                        .monospacedDigit()
                        #if os(iOS)
                        .keyboardType(.decimalPad)
                        #endif
                        .focused($focusedField, equals: .customPerHand)
                        .submitLabel(.done)
                        .onSubmit { commitCustomPerHand() }
                        .padding(.horizontal, 10)
                        .padding(.vertical, 6)
                        .background(
                            RoundedRectangle(cornerRadius: 8, style: .continuous)
                                .fill(PokerTheme.cardBackground)
                                .overlay(
                                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                                        .strokeBorder(Color.accentColor.opacity(0.65), lineWidth: 1)
                                )
                        )

                    Button("确定") {
                        commitCustomPerHand()
                    }
                    .font(.caption.weight(.semibold))
                    .buttonStyle(.borderedProminent)
                    .controlSize(.small)
                }
                .transition(.opacity.combined(with: .move(edge: .top)))
            }

            Divider()
                .opacity(0.45)

            // Row 2: 放大器 1 / 1/10 / 1/自定义
            HStack(spacing: 6) {
                Text("放大器")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.secondary)
                    .frame(width: 40, alignment: .leading)

                selectorChip(title: "1", selected: isScale1 && !showCustomScaleEditor) {
                    showCustomScaleEditor = false
                    if focusedField == .customScaleDivisor { focusedField = nil }
                    updateChipScaleDivisor(to: 1)
                }

                selectorChip(title: "1/10", selected: isScale10 && !showCustomScaleEditor) {
                    showCustomScaleEditor = false
                    if focusedField == .customScaleDivisor { focusedField = nil }
                    updateChipScaleDivisor(to: 10)
                }

                selectorChip(
                    title: isCustomScale ? "1/\(PokerFormatters.plainCurrency(divisor))" : "1/自定义",
                    selected: isCustomScale || showCustomScaleEditor
                ) {
                    withAnimation(.snappy(duration: 0.2)) {
                        showCustomPerHandEditor = false
                        showCustomScaleEditor.toggle()
                    }
                    if showCustomScaleEditor {
                        customScaleText = Self.formatEditableNumber(isCustomScale ? divisor : 10)
                        focusedField = .customScaleDivisor
                    } else if focusedField == .customScaleDivisor {
                        focusedField = nil
                    }
                }

                Spacer(minLength: 0)
            }

            if showCustomScaleEditor {
                HStack(spacing: 8) {
                    Text("换算比例  1 /")
                        .font(.caption.weight(.medium))
                        .foregroundStyle(.secondary)

                    TextField("例如 5 或 20", text: $customScaleText)
                        .font(.system(.subheadline, design: .rounded, weight: .semibold))
                        .monospacedDigit()
                        #if os(iOS)
                        .keyboardType(.decimalPad)
                        #endif
                        .focused($focusedField, equals: .customScaleDivisor)
                        .submitLabel(.done)
                        .onSubmit { commitCustomScaleDivisor() }
                        .padding(.horizontal, 10)
                        .padding(.vertical, 6)
                        .background(
                            RoundedRectangle(cornerRadius: 8, style: .continuous)
                                .fill(PokerTheme.cardBackground)
                                .overlay(
                                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                                        .strokeBorder(Color.accentColor.opacity(0.65), lineWidth: 1)
                                )
                        )

                    Button("确定") {
                        commitCustomScaleDivisor()
                    }
                    .font(.caption.weight(.semibold))
                    .buttonStyle(.borderedProminent)
                    .controlSize(.small)
                }
                .transition(.opacity.combined(with: .move(edge: .top)))
            }
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 9)
        .background(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .fill(PokerTheme.tertiaryBackground.opacity(0.75))
        )
    }

    private func selectorChip(
        title: String,
        selected: Bool,
        action: @escaping () -> Void
    ) -> some View {
        Button {
            PokerTheme.hapticSelection()
            action()
        } label: {
            Text(title)
                .font(.caption.weight(selected ? .semibold : .medium))
                .monospacedDigit()
                .foregroundStyle(selected ? .white : .primary)
                .lineLimit(1)
                .padding(.horizontal, 10)
                .padding(.vertical, 5)
                .background(
                    Capsule(style: .continuous)
                        .fill(selected ? Color.accentColor : PokerTheme.cardBackground)
                )
        }
        .buttonStyle(.plain)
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
                        if settlement.hasChipScaling {
                            Text("换算 \(settlement.chipScaleLabel)")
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
                    title: settlement.hasChipScaling ? "总买入(折算)" : "总买入",
                    value: PokerFormatters.plainCurrency(summary.totalBuyIn),
                    color: .primary
                )

                Divider().frame(height: 32)

                summaryColumn(
                    title: settlement.hasChipScaling ? "总带出(折算)" : "总带出",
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
                Text("在上方添加玩家并填写买入手数与带出")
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
                        onMarkEdited(settlement)
                        settlement.clearAdjustments()
                        hasPendingChanges = true
                        flushSaveIfNeeded()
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
                        chipScaleDivisor: effectiveScaleDivisor,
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
        let record = mePlayer.scaledRecord(divisor: effectiveScaleDivisor)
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
                    Text("「\(mePlayer.name.isEmpty ? "我" : mePlayer.name)」买 \(PokerFormatters.plainCurrency(record.buyIn)) · 带 \(PokerFormatters.plainCurrency(record.cashOut)) · 最终 \(PokerFormatters.signedCurrency(record.finalNet))")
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

    private func updatePerHandBuyIn(to newPerHand: Double, flushImmediately: Bool = false) {
        let sanitized = max(newPerHand, 1)
        let oldPerHand = effectivePerHand
        guard abs(oldPerHand - sanitized) > 0.0001 else { return }

        let isUntouchedSingleDefault = settlement.players.count == 1
            && abs(settlement.players[0].buyIn - oldPerHand) < 0.001
            && abs(settlement.players[0].cashOut - oldPerHand) < 0.001

        for player in settlement.players {
            let hands = oldPerHand > 0 ? (player.buyIn / oldPerHand) : 1
            player.buyIn = hands * sanitized
            if isUntouchedSingleDefault {
                player.cashOut = sanitized
            }
        }

        settlement.defaultBuyIn = sanitized
        settlement.clearAdjustments()
        if flushImmediately {
            onMarkEdited(settlement)
            hasPendingChanges = true
            flushSaveIfNeeded()
        } else {
            scheduleSave()
        }
    }

    private func updateChipScaleDivisor(to newDivisor: Double) {
        let sanitized = max(newDivisor, 0.01)
        guard abs(effectiveScaleDivisor - sanitized) > 0.0001 else { return }
        settlement.chipScaleDivisor = sanitized
        settlement.clearAdjustments()
        scheduleSave()
    }

    private func commitCustomPerHand() {
        let cleaned = customPerHandText
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .replacingOccurrences(of: ",", with: "")
        if let value = Double(cleaned), value.isFinite, value > 0 {
            updatePerHandBuyIn(to: value)
            PokerTheme.hapticImpact()
        }
        withAnimation(.snappy(duration: 0.2)) {
            showCustomPerHandEditor = false
        }
        if focusedField == .customPerHand { focusedField = nil }
    }

    private func commitCustomScaleDivisor() {
        let cleaned = customScaleText
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .replacingOccurrences(of: ",", with: "")
        if let value = Double(cleaned), value.isFinite, value > 0 {
            updateChipScaleDivisor(to: value)
            PokerTheme.hapticImpact()
        }
        withAnimation(.snappy(duration: 0.2)) {
            showCustomScaleEditor = false
        }
        if focusedField == .customScaleDivisor { focusedField = nil }
    }

    private func appendNewPlayerRow() {
        if swipedRowID != nil {
            withAnimation(.snappy(duration: 0.2)) {
                swipedRowID = nil
            }
        }
        let wasKeyboardOpen = focusedField != nil
        let nextOrder = (settlement.players.map(\.orderIndex).max() ?? -1) + 1
        let perHand = effectivePerHand
        let newPlayer = SettlementPlayer(
            name: "",
            buyIn: perHand,
            cashOut: perHand,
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

    private func addOneHand(for player: SettlementPlayer) {
        let nextBuyIn = player.buyIn + effectivePerHand
        player.buyIn = nextBuyIn
        settlement.clearAdjustments()
        PokerTheme.hapticImpact()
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
        if swipedRowID == player.id { swipedRowID = nil }
        if case .name(let id) = focusedField, id == player.id { focusedField = nil }
        if case .buyInHands(let id) = focusedField, id == player.id { focusedField = nil }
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
        let divisor = effectiveScaleDivisor
        let map = proposal.adjustmentByPlayerID
        for player in settlement.players {
            let scaledAdjustment = map[player.id] ?? 0
            player.adjustment = scaledAdjustment * divisor
        }
        hasPendingChanges = true
        flushSaveIfNeeded()
    }

    private func syncMeToPersonalLedger(
        mePlayer: SettlementPlayer,
        summary: SettlementSummary
    ) {
        let record = mePlayer.scaledRecord(divisor: effectiveScaleDivisor)
        let scaleNote = settlement.hasChipScaling ? "，换算\(settlement.chipScaleLabel)" : ""
        let note: String = {
            if record.hasAdjustment {
                return "全员结算同步（\(summary.playerCount)人局\(scaleNote)，原始\(PokerFormatters.signedCurrency(record.rawNet))，配平\(PokerFormatters.signedCurrency(record.adjustment))）"
            }
            return "全员结算同步（\(summary.playerCount)人局\(scaleNote)）"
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
            existing.buyIn = record.buyIn
            existing.cashOut = record.cashOut + record.adjustment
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
                buyIn: record.buyIn,
                cashOut: record.cashOut + record.adjustment,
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

    private static func formatEditableNumber(_ value: Double) -> String {
        if abs(value.rounded() - value) < 0.001 {
            return "\(Int(value.rounded()))"
        }
        return String(format: "%.1f", value)
    }
}

// MARK: - Smooth Swipe-Left To Delete Wrapper (ScrollView-safe)

private struct SwipeToDeleteRow<Content: View>: View {
    let rowID: UUID
    @Binding var openRowID: UUID?
    let onDelete: () -> Void
    @ViewBuilder let content: () -> Content

    private enum DragAxis {
        case undecided
        case horizontal
        case vertical
    }

    private let actionWidth: CGFloat = 74
    private let fullSwipeThreshold: CGFloat = 170

    @State private var offsetX: CGFloat = 0
    @State private var dragStartOffset: CGFloat = 0
    @State private var dragAxis: DragAxis = .undecided
    @State private var isDragging: Bool = false

    private var isOpen: Bool {
        openRowID == rowID
    }

    var body: some View {
        ZStack(alignment: .trailing) {
            if offsetX < -1 {
                Button(role: .destructive) {
                    onDelete()
                } label: {
                    VStack(spacing: 2) {
                        Image(systemName: "trash.fill")
                            .font(.caption.weight(.semibold))
                        Text("删除")
                            .font(.caption2.weight(.semibold))
                    }
                    .foregroundStyle(.white)
                    .frame(width: max(actionWidth, -offsetX))
                    .frame(maxHeight: .infinity)
                    .background(Color.red)
                }
                .buttonStyle(.plain)
                .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
            }

            content()
                .background(PokerTheme.cardBackground)
                .offset(x: offsetX)
                .contentShape(Rectangle())
                .onTapGesture {
                    if isOpen {
                        withAnimation(.snappy(duration: 0.22)) {
                            offsetX = 0
                            openRowID = nil
                        }
                    }
                }
                .simultaneousGesture(
                    DragGesture(minimumDistance: 14, coordinateSpace: .local)
                        .onChanged { value in
                            if !isDragging {
                                isDragging = true
                                dragStartOffset = offsetX
                                dragAxis = .undecided
                            }

                            if dragAxis == .undecided {
                                let dx = abs(value.translation.width)
                                let dy = abs(value.translation.height)
                                if dx > dy * 1.35 && dx > 10 {
                                    dragAxis = .horizontal
                                    if openRowID != nil && openRowID != rowID {
                                        withAnimation(.snappy(duration: 0.2)) {
                                            openRowID = nil
                                        }
                                    }
                                } else if dy >= dx && dy > 10 {
                                    dragAxis = .vertical
                                } else {
                                    return
                                }
                            }

                            guard dragAxis == .horizontal else { return }

                            let raw = dragStartOffset + value.translation.width
                            if raw > 0 {
                                offsetX = 0
                            } else if raw < -actionWidth {
                                let extra = (-raw - actionWidth) * 0.45
                                offsetX = -(actionWidth + extra)
                            } else {
                                offsetX = raw
                            }
                        }
                        .onEnded { value in
                            let wasHorizontal = (dragAxis == .horizontal)
                            isDragging = false
                            dragAxis = .undecided
                            guard wasHorizontal else { return }

                            let projected = dragStartOffset + value.predictedEndTranslation.width
                            if -offsetX > fullSwipeThreshold || -projected > fullSwipeThreshold + 40 {
                                withAnimation(.snappy(duration: 0.2)) {
                                    offsetX = -actionWidth
                                }
                                onDelete()
                            } else if -offsetX > actionWidth * 0.45 || -projected > actionWidth * 0.75 {
                                withAnimation(.snappy(duration: 0.22)) {
                                    offsetX = -actionWidth
                                    openRowID = rowID
                                }
                            } else {
                                withAnimation(.snappy(duration: 0.22)) {
                                    offsetX = 0
                                    if openRowID == rowID {
                                        openRowID = nil
                                    }
                                }
                            }
                        }
                )
        }
        .clipped()
        .onChange(of: openRowID) { _, newID in
            if newID != rowID && offsetX != 0 && !isDragging {
                withAnimation(.snappy(duration: 0.22)) {
                    offsetX = 0
                }
            }
        }
        .contextMenu {
            Button(role: .destructive) {
                onDelete()
            } label: {
                Label("删除玩家", systemImage: "trash")
            }
        }
        .accessibilityAction(named: "删除玩家") {
            onDelete()
        }
    }
}

// MARK: - Inline Editable Player Row

private struct InlineSettlementPlayerRow: View {
    let player: SettlementPlayer
    let perHandBuyIn: Double
    let scaleDivisor: Double
    let profitColorScheme: ProfitColorScheme
    var focusedField: FocusState<InlinePlayerField?>.Binding
    let onChangeName: (String) -> Void
    let onChangeBuyIn: (Double) -> Void
    let onQuickAddHand: () -> Void
    let onChangeCashOut: (Double) -> Void

    @Environment(\.colorScheme) private var colorScheme

    @State private var nameText: String = ""
    @State private var handsText: String = ""
    @State private var cashOutText: String = ""
    @State private var didInitialize: Bool = false

    private var currentHands: Double {
        perHandBuyIn > 0 ? (player.buyIn / perHandBuyIn) : 0
    }

    private var scaledRecord: SettlementPlayerRecord {
        player.scaledRecord(divisor: scaleDivisor)
    }

    private var netColor: Color {
        PokerTheme.profitColor(
            for: scaledRecord.finalNet,
            scheme: profitColorScheme,
            colorScheme: colorScheme
        )
    }

    var body: some View {
        let record = scaledRecord
        let isHandsFocused = focusedField.wrappedValue == .buyInHands(player.id)

        HStack(alignment: .center, spacing: 6) {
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

            // 买入（手数 + 快速 +1 手）
            VStack(spacing: 2) {
                HStack(spacing: 2) {
                    HStack(spacing: 1) {
                        TextField("0", text: $handsText)
                            .font(.system(.subheadline, design: .rounded, weight: .semibold))
                            .monospacedDigit()
                            .multilineTextAlignment(.trailing)
                            #if os(iOS)
                            .keyboardType(.decimalPad)
                            #endif
                            .focused(focusedField, equals: .buyInHands(player.id))
                            .frame(maxWidth: .infinity)
                            .onChange(of: handsText) { _, newValue in
                                guard didInitialize else { return }
                                let hands = Self.parseAmount(newValue)
                                onChangeBuyIn(hands * perHandBuyIn)
                            }

                        Text("手")
                            .font(.caption2.weight(.medium))
                            .foregroundStyle(.secondary)
                    }
                    .padding(.leading, 6)
                    .padding(.trailing, 3)
                    .padding(.vertical, 6)
                    .background(fieldBackground(isFocused: isHandsFocused))

                    Button {
                        onQuickAddHand()
                    } label: {
                        Image(systemName: "plus")
                            .font(.caption.weight(.bold))
                            .foregroundStyle(Color.accentColor)
                            .frame(width: 28, height: 30)
                            .background(
                                RoundedRectangle(cornerRadius: 8, style: .continuous)
                                    .fill(Color.accentColor.opacity(0.14))
                            )
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("快速加一手")
                }

                Text(PokerFormatters.plainCurrency(player.buyIn))
                    .font(.system(size: 9, design: .rounded))
                    .monospacedDigit()
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
            .frame(width: 96)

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
                .frame(width: 68)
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
        }
        .onAppear {
            guard !didInitialize else { return }
            nameText = player.name
            handsText = Self.formatEditableHands(currentHands)
            cashOutText = Self.formatEditableAmount(player.cashOut)
            didInitialize = true
        }
        .onChange(of: player.name) { _, newValue in
            if focusedField.wrappedValue != .name(player.id), nameText != newValue {
                nameText = newValue
            }
        }
        .onChange(of: player.buyIn) { _, _ in
            if focusedField.wrappedValue != .buyInHands(player.id) {
                handsText = Self.formatEditableHands(currentHands)
            }
        }
        .onChange(of: perHandBuyIn) { _, _ in
            if focusedField.wrappedValue != .buyInHands(player.id) {
                handsText = Self.formatEditableHands(currentHands)
            }
        }
        .onChange(of: player.cashOut) { _, newValue in
            if focusedField.wrappedValue != .cashOut(player.id) {
                cashOutText = Self.formatEditableAmount(newValue)
            }
        }
        .onChange(of: focusedField.wrappedValue) { oldFocus, newFocus in
            if oldFocus == .buyInHands(player.id) && newFocus != .buyInHands(player.id) {
                handsText = Self.formatEditableHands(currentHands)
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

    private static func formatEditableHands(_ value: Double) -> String {
        if abs(value.rounded() - value) < 0.001 {
            return "\(Int(value.rounded()))"
        }
        let roundedTwo = (value * 100).rounded() / 100
        if abs((roundedTwo * 10).rounded() - roundedTwo * 10) < 0.001 {
            return String(format: "%.1f", roundedTwo)
        }
        return String(format: "%.2f", roundedTwo)
    }

    private static func formatEditableAmount(_ value: Double) -> String {
        if abs(value.rounded() - value) < 0.001 {
            return "\(Int(value.rounded()))"
        }
        return String(format: "%.1f", value)
    }
}
