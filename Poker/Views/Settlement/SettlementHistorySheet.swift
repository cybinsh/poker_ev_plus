import SwiftUI

struct SettlementHistorySheet: View {
    let settlements: [GameSettlement]
    let activeSettlementID: UUID?
    let onSelect: (GameSettlement) -> Void
    let onDuplicate: (GameSettlement) -> Void
    let onDelete: (GameSettlement) -> Void
    let onCreateNew: () -> Void

    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            List {
                if settlements.isEmpty {
                    EmptyStateView(
                        title: "暂无历史牌局账单",
                        subtitle: "新建一场牌局即可记录全员买入与带走。",
                        buttonTitle: "新建牌局",
                        action: {
                            dismiss()
                            onCreateNew()
                        }
                    )
                    .listRowBackground(Color.clear)
                    .listRowSeparator(.hidden)
                } else {
                    ForEach(settlements) { settlement in
                        let summary = SettlementEngine.summary(for: settlement.playerRecords)
                        let isSelected = settlement.id == activeSettlementID
                        let playerNamesPreview = settlement.sortedPlayers.map(\.name).joined(separator: "、")

                        VStack(alignment: .leading, spacing: 8) {
                            Button {
                                PokerTheme.hapticSelection()
                                onSelect(settlement)
                                dismiss()
                            } label: {
                                HStack(spacing: 12) {
                                    VStack(alignment: .leading, spacing: 4) {
                                        HStack(spacing: 6) {
                                            Text("\(PokerFormatters.fullDate(settlement.date)) · \(settlement.location)")
                                                .font(.subheadline.weight(.semibold))
                                                .foregroundStyle(.primary)

                                            if isSelected {
                                                Text("当前")
                                                    .font(.caption2.weight(.semibold))
                                                    .foregroundStyle(.white)
                                                    .padding(.horizontal, 6)
                                                    .padding(.vertical, 2)
                                                    .background(
                                                        Capsule(style: .continuous)
                                                            .fill(Color.accentColor)
                                                    )
                                            }
                                        }

                                        Text("\(summary.playerCount) 人 · 盲注 \(settlement.blinds) · 总买入 \(PokerFormatters.plainCurrency(summary.totalBuyIn))")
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
                                .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)

                            if !settlement.players.isEmpty {
                                HStack {
                                    Spacer()
                                    Button {
                                        PokerTheme.hapticImpact()
                                        onDuplicate(settlement)
                                        dismiss()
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
                                    .buttonStyle(.plain)
                                }
                            }
                        }
                        .padding(.vertical, 4)
                        .swipeActions(edge: .trailing, allowsFullSwipe: false) {
                            Button(role: .destructive) {
                                onDelete(settlement)
                            } label: {
                                Label("删除", systemImage: "trash")
                            }

                            if !settlement.players.isEmpty {
                                Button {
                                    PokerTheme.hapticImpact()
                                    onDuplicate(settlement)
                                    dismiss()
                                } label: {
                                    Label("复制人员", systemImage: "doc.on.doc")
                                }
                                .tint(.blue)
                            }
                        }
                    }
                }
            }
            .navigationTitle("历史牌局账单")
            #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
            #endif
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("关闭") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button {
                        dismiss()
                        onCreateNew()
                    } label: {
                        Label("新建", systemImage: "plus")
                    }
                }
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
