import SwiftUI

struct BalancePreviewSheet: View {
    let proposalResult: Result<BalanceProposal, BalanceProposalError>
    let onConfirm: (BalanceProposal) -> Void

    @Environment(\.dismiss) private var dismiss
    @Environment(AppPreferences.self) private var preferences
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        NavigationStack {
            Group {
                switch proposalResult {
                case .success(let proposal):
                    proposalContent(proposal)
                case .failure(let error):
                    errorContent(error)
                }
            }
            .background(PokerTheme.groupedBackground)
            .navigationTitle("银行差额配平确认")
            #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
            #endif
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("取消") {
                        dismiss()
                    }
                }
            }
        }
    }

    private func proposalContent(_ proposal: BalanceProposal) -> some View {
        let isShortage: Bool
        let titleText: String
        let detailText: String

        switch proposal.state {
        case .shortage(let amount):
            isShortage = true
            titleText = "银行缺口 \(PokerFormatters.plainCurrency(amount))"
            detailText = "由以下 \(proposal.allocations.count) 位正收益玩家按比例平摊（最大余数法取整到 1 单位），不会修改原始起始与终盘资产记录。"
        case .surplus(let amount):
            isShortage = false
            titleText = "银行盈余 \(PokerFormatters.plainCurrency(amount))"
            detailText = "按负收益比例分配给以下 \(proposal.allocations.count) 位负收益玩家（最大余数法取整到 1 单位），不会修改原始起始与终盘资产记录。"
        case .balanced:
            isShortage = false
            titleText = "银行台账已对齐"
            detailText = ""
        }

        return ScrollView {
            VStack(spacing: 16) {
                VStack(alignment: .leading, spacing: 8) {
                    HStack(spacing: 8) {
                        Image(systemName: isShortage ? "exclamationmark.triangle.fill" : "plus.circle.fill")
                            .foregroundStyle(isShortage ? .orange : .blue)
                        Text(titleText)
                            .font(.headline)
                    }

                    Text(detailText)
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .pokerCard()

                VStack(alignment: .leading, spacing: 10) {
                    Text("分摊明细（请核对）")
                        .font(.headline)

                    HStack(spacing: 4) {
                        Text("玩家")
                            .frame(maxWidth: .infinity, alignment: .leading)
                        Text("原始")
                            .frame(width: 64, alignment: .trailing)
                        Text("占比")
                            .frame(width: 48, alignment: .trailing)
                        Text("调整")
                            .frame(width: 58, alignment: .trailing)
                        Text("最终")
                            .frame(width: 66, alignment: .trailing)
                    }
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(.secondary)

                    Divider()

                    ForEach(Array(proposal.allocations.enumerated()), id: \.element.id) { index, item in
                        HStack(spacing: 4) {
                            Text(item.name)
                                .font(.subheadline.weight(.semibold))
                                .lineLimit(1)
                                .frame(maxWidth: .infinity, alignment: .leading)

                            Text(PokerFormatters.signedCurrency(item.rawNet))
                                .font(.system(.caption, design: .rounded))
                                .monospacedDigit()
                                .foregroundStyle(.secondary)
                                .frame(width: 64, alignment: .trailing)

                            Text(PokerFormatters.winRate(item.shareRatio))
                                .font(.caption)
                                .monospacedDigit()
                                .foregroundStyle(.secondary)
                                .frame(width: 48, alignment: .trailing)

                            Text(PokerFormatters.signedCurrency(item.adjustment))
                                .font(.system(.caption, design: .rounded, weight: .semibold))
                                .monospacedDigit()
                                .foregroundStyle(PokerTheme.profitColor(
                                    for: item.adjustment,
                                    scheme: preferences.profitColorScheme,
                                    colorScheme: colorScheme
                                ))
                                .frame(width: 58, alignment: .trailing)

                            Text(PokerFormatters.signedCurrency(item.finalNet))
                                .font(.system(.subheadline, design: .rounded, weight: .bold))
                                .monospacedDigit()
                                .foregroundStyle(PokerTheme.profitColor(
                                    for: item.finalNet,
                                    scheme: preferences.profitColorScheme,
                                    colorScheme: colorScheme
                                ))
                                .frame(width: 66, alignment: .trailing)
                        }
                        .padding(.vertical, 6)

                        if index < proposal.allocations.count - 1 {
                            Divider().opacity(0.5)
                        }
                    }
                }
                .pokerCard()

                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("银行零和校验")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(.secondary)
                        Text("原始差额 \(PokerFormatters.signedCurrency(proposal.totalRawNetBefore)) → 配平后总和 \(PokerFormatters.signedCurrency(proposal.totalFinalNetAfter))")
                            .font(.system(.subheadline, design: .rounded, weight: .semibold))
                            .monospacedDigit()
                    }
                    Spacer()
                    Image(systemName: "checkmark.seal.fill")
                        .font(.title2)
                        .foregroundStyle(.green)
                }
                .pokerCard()

                Button {
                    PokerTheme.hapticImpact()
                    onConfirm(proposal)
                    dismiss()
                } label: {
                    Text("确认应用配平")
                        .font(.headline)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 14)
                }
                .buttonStyle(.borderedProminent)
            }
            .padding(16)
        }
    }

    private func errorContent(_ error: BalanceProposalError) -> some View {
        VStack(spacing: 16) {
            Image(systemName: "exclamationmark.circle.fill")
                .font(.system(size: 44))
                .foregroundStyle(.orange)

            Text("无法按比例配平")
                .font(.headline)

            Text(error.localizedDescription)
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)

            Button("返回核对积分") {
                dismiss()
            }
            .buttonStyle(.borderedProminent)
            .padding(.top, 6)
        }
        .padding(28)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}
