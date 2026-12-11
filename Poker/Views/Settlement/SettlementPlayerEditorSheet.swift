import SwiftUI

struct SettlementPlayerEditorSheet: View {
    let player: SettlementPlayer?
    let defaultBuyIn: Double
    let suggestedNames: [String]
    let onSave: (_ name: String, _ buyIn: Double, _ cashOut: Double, _ isMe: Bool) -> Void
    let onDelete: (() -> Void)?

    @Environment(\.dismiss) private var dismiss
    @Environment(AppPreferences.self) private var preferences
    @Environment(\.colorScheme) private var colorScheme

    @State private var name: String = ""
    @State private var buyInText: String = ""
    @State private var cashOutText: String = ""
    @State private var isMe: Bool = false
    @State private var didInitialize: Bool = false
    @State private var showDeleteConfirm: Bool = false

    private var parsedBuyIn: Double {
        parseNumeric(buyInText) ?? 0
    }

    private var parsedCashOut: Double {
        parseNumeric(cashOutText) ?? 0
    }

    private var previewNet: Double {
        parsedCashOut - parsedBuyIn
    }

    private var canSave: Bool {
        !name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            && (parseNumeric(buyInText) ?? 0) >= 0
            && (parseNumeric(cashOutText) ?? 0) >= 0
    }

    var body: some View {
        NavigationStack {
            Form {
                Section("玩家") {
                    TextField("输入玩家姓名 / 昵称", text: $name)

                    if !suggestedNames.isEmpty {
                        ScrollView(.horizontal, showsIndicators: false) {
                            HStack(spacing: 8) {
                                ForEach(suggestedNames, id: \.self) { candidate in
                                    Button {
                                        PokerTheme.hapticSelection()
                                        name = candidate
                                    } label: {
                                        Text(candidate)
                                            .font(.caption.weight(name == candidate ? .semibold : .regular))
                                            .foregroundStyle(name == candidate ? .white : .primary)
                                            .padding(.horizontal, 10)
                                            .padding(.vertical, 6)
                                            .background(
                                                Capsule(style: .continuous)
                                                    .fill(name == candidate ? Color.accentColor : PokerTheme.tertiaryBackground)
                                            )
                                    }
                                    .buttonStyle(.plain)
                                }
                            }
                        }
                    }

                    Toggle("标记为「我」（可同步至个人战绩）", isOn: $isMe)
                }

                Section("起始与终盘资产") {
                    HStack(spacing: 10) {
                        Text("起始资产")
                        Spacer()
                        TextField("0", text: $buyInText)
                            .font(.system(.title3, design: .rounded, weight: .semibold))
                            .monospacedDigit()
                            .multilineTextAlignment(.trailing)
                            #if os(iOS)
                            .keyboardType(.decimalPad)
                            #endif
                            .frame(maxWidth: 110)

                        Button {
                            PokerTheme.hapticImpact()
                            buyInText = formatEditable(parsedBuyIn + defaultBuyIn)
                        } label: {
                            Text("+\(PokerFormatters.plainCurrency(defaultBuyIn))")
                                .font(.caption.weight(.semibold))
                                .monospacedDigit()
                                .padding(.horizontal, 9)
                                .padding(.vertical, 6)
                                .background(
                                    Capsule(style: .continuous)
                                        .fill(Color.accentColor.opacity(0.14))
                                )
                        }
                        .buttonStyle(.plain)
                    }

                    HStack(spacing: 10) {
                        Text("终盘资产")
                        Spacer()
                        TextField("0", text: $cashOutText)
                            .font(.system(.title3, design: .rounded, weight: .semibold))
                            .monospacedDigit()
                            .multilineTextAlignment(.trailing)
                            #if os(iOS)
                            .keyboardType(.decimalPad)
                            #endif
                            .frame(maxWidth: 110)

                        Button {
                            PokerTheme.hapticSelection()
                            cashOutText = "0"
                        } label: {
                            Text("清零")
                                .font(.caption.weight(.medium))
                                .foregroundStyle(.secondary)
                                .padding(.horizontal, 9)
                                .padding(.vertical, 6)
                                .background(
                                    Capsule(style: .continuous)
                                        .fill(PokerTheme.tertiaryBackground)
                                )
                        }
                        .buttonStyle(.plain)
                    }

                    HStack {
                        Text("原始净资产")
                            .foregroundStyle(.secondary)
                        Spacer()
                        Text(PokerFormatters.signedCurrency(previewNet))
                            .font(.system(.title3, design: .rounded, weight: .bold))
                            .monospacedDigit()
                            .foregroundStyle(PokerTheme.profitColor(
                                for: previewNet,
                                scheme: preferences.profitColorScheme,
                                colorScheme: colorScheme
                            ))
                    }
                }

                if player != nil, onDelete != nil {
                    Section {
                        Button(role: .destructive) {
                            showDeleteConfirm = true
                        } label: {
                            HStack {
                                Spacer()
                                Label("移除该玩家", systemImage: "trash")
                                Spacer()
                            }
                        }
                    }
                }
            }
            .navigationTitle(player == nil ? "添加大富翁玩家" : "编辑玩家资产")
            #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
            #endif
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("取消") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("保存") {
                        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
                        onSave(trimmed, parsedBuyIn, parsedCashOut, isMe)
                        PokerTheme.hapticImpact()
                        dismiss()
                    }
                    .fontWeight(.semibold)
                    .disabled(!canSave)
                }
            }
            .onAppear {
                guard !didInitialize else { return }
                didInitialize = true
                if let player {
                    name = player.name
                    buyInText = formatEditable(player.buyIn)
                    cashOutText = formatEditable(player.cashOut)
                    isMe = player.isMe
                } else {
                    buyInText = formatEditable(defaultBuyIn)
                    cashOutText = formatEditable(defaultBuyIn)
                    isMe = false
                }
            }
            .alert("确认移除该玩家？", isPresented: $showDeleteConfirm) {
                Button("移除", role: .destructive) {
                    onDelete?()
                    dismiss()
                }
                Button("取消", role: .cancel) {}
            }
        }
    }

    private func parseNumeric(_ text: String) -> Double? {
        let cleaned = text
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .replacingOccurrences(of: ",", with: "")
            .replacingOccurrences(of: "¥", with: "")
        guard !cleaned.isEmpty else { return 0 }
        return Double(cleaned)
    }

    private func formatEditable(_ value: Double) -> String {
        if abs(value.rounded() - value) < 0.001 {
            return "\(Int(value.rounded()))"
        }
        return String(format: "%.1f", value)
    }
}
