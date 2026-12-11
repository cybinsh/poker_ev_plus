import SwiftUI

struct NewSettlementSheet: View {
    let existingSettlement: GameSettlement?
    let suggestedLocations: [String]
    let suggestedBlinds: [String]
    let onSave: (_ date: Date, _ location: String, _ blinds: String, _ defaultBuyIn: Double, _ durationHours: Double, _ includeMe: Bool) -> Void

    @Environment(\.dismiss) private var dismiss
    @Environment(AppPreferences.self) private var preferences

    @State private var date: Date = Date()
    @State private var location: String = ""
    @State private var blinds: String = "2/4"
    @State private var defaultBuyInText: String = "500"
    @State private var durationText: String = "4"
    @State private var includeMe: Bool = true
    @State private var didInitialize: Bool = false

    private let buyInPresets: [Double] = [200, 400, 500, 1000, 2000]

    private var parsedDefaultBuyIn: Double {
        let cleaned = defaultBuyInText.trimmingCharacters(in: .whitespacesAndNewlines).replacingOccurrences(of: ",", with: "")
        return max(Double(cleaned) ?? 500, 1)
    }

    private var parsedDuration: Double {
        let cleaned = durationText.trimmingCharacters(in: .whitespacesAndNewlines)
        return max(Double(cleaned) ?? 4, 0.5)
    }

    var body: some View {
        NavigationStack {
            Form {
                Section("牌局信息") {
                    DatePicker("日期", selection: $date, displayedComponents: .date)

                    VStack(alignment: .leading, spacing: 8) {
                        HStack {
                            Text("地点")
                            Spacer()
                            TextField("如：醒醒家", text: $location)
                                .multilineTextAlignment(.trailing)
                        }

                        if !suggestedLocations.isEmpty {
                            ScrollView(.horizontal, showsIndicators: false) {
                                HStack(spacing: 8) {
                                    ForEach(suggestedLocations, id: \.self) { loc in
                                        chip(title: loc, selected: location == loc) {
                                            location = loc
                                        }
                                    }
                                }
                            }
                        }
                    }
                    .padding(.vertical, 2)

                    VStack(alignment: .leading, spacing: 8) {
                        HStack {
                            Text("盲注")
                            Spacer()
                            TextField("2/4", text: $blinds)
                                .monospacedDigit()
                                .multilineTextAlignment(.trailing)
                        }

                        ScrollView(.horizontal, showsIndicators: false) {
                            HStack(spacing: 8) {
                                ForEach(suggestedBlinds, id: \.self) { item in
                                    chip(title: item, selected: blinds == item) {
                                        blinds = item
                                    }
                                }
                            }
                        }
                    }
                    .padding(.vertical, 2)

                    HStack {
                        Text("预计时长（小时）")
                        Spacer()
                        TextField("4", text: $durationText)
                            .monospacedDigit()
                            .multilineTextAlignment(.trailing)
                            #if os(iOS)
                            .keyboardType(.decimalPad)
                            #endif
                            .frame(width: 80)
                    }
                }

                Section {
                    VStack(alignment: .leading, spacing: 8) {
                        HStack {
                            Text("默认 1 手买入")
                            Spacer()
                            TextField("500", text: $defaultBuyInText)
                                .font(.system(.body, design: .rounded, weight: .semibold))
                                .monospacedDigit()
                                .multilineTextAlignment(.trailing)
                                #if os(iOS)
                                .keyboardType(.decimalPad)
                                #endif
                                .frame(width: 100)
                        }

                        ScrollView(.horizontal, showsIndicators: false) {
                            HStack(spacing: 8) {
                                ForEach(buyInPresets, id: \.self) { preset in
                                    chip(
                                        title: PokerFormatters.plainCurrency(preset),
                                        selected: abs(parsedDefaultBuyIn - preset) < 0.01
                                    ) {
                                        defaultBuyInText = "\(Int(preset))"
                                    }
                                }
                            }
                        }
                    }
                    .padding(.vertical, 2)

                    if existingSettlement == nil {
                        Toggle("自动把「我」加入本桌", isOn: $includeMe)
                    }
                } header: {
                    Text("快捷加买设置")
                } footer: {
                    Text("牌局进行中点击玩家行的「+1手」会自动累加此金额。")
                }
            }
            .navigationTitle(existingSettlement == nil ? "新建牌局结算" : "编辑牌局信息")
            #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
            #endif
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("取消") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button(existingSettlement == nil ? "开桌" : "保存") {
                        let loc = location.trimmingCharacters(in: .whitespacesAndNewlines)
                        let finalLoc = loc.isEmpty ? "其他" : loc
                        let bl = blinds.trimmingCharacters(in: .whitespacesAndNewlines)
                        let finalBlinds = bl.isEmpty ? preferences.defaultBlinds : bl
                        onSave(date, finalLoc, finalBlinds, parsedDefaultBuyIn, parsedDuration, includeMe)
                        PokerTheme.hapticImpact()
                        dismiss()
                    }
                    .fontWeight(.semibold)
                }
            }
            .onAppear {
                guard !didInitialize else { return }
                didInitialize = true
                if let existing = existingSettlement {
                    date = existing.date
                    location = existing.location
                    blinds = existing.blinds
                    defaultBuyInText = "\(Int(existing.defaultBuyIn.rounded()))"
                    durationText = abs(existing.durationHours.rounded() - existing.durationHours) < 0.01
                        ? "\(Int(existing.durationHours.rounded()))"
                        : String(format: "%.1f", existing.durationHours)
                } else {
                    date = Date()
                    location = suggestedLocations.first ?? "醒醒家"
                    blinds = preferences.defaultBlinds
                    durationText = abs(preferences.defaultDurationHours.rounded() - preferences.defaultDurationHours) < 0.01
                        ? "\(Int(preferences.defaultDurationHours.rounded()))"
                        : String(format: "%.1f", preferences.defaultDurationHours)
                    defaultBuyInText = "500"
                }
            }
        }
    }

    private func chip(title: String, selected: Bool, action: @escaping () -> Void) -> some View {
        Button {
            PokerTheme.hapticSelection()
            action()
        } label: {
            Text(title)
                .font(.caption.weight(selected ? .semibold : .regular))
                .foregroundStyle(selected ? .white : .primary)
                .padding(.horizontal, 10)
                .padding(.vertical, 6)
                .background(
                    Capsule(style: .continuous)
                        .fill(selected ? Color.accentColor : PokerTheme.tertiaryBackground)
                )
        }
        .buttonStyle(.plain)
    }
}
