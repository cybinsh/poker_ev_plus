import SwiftUI
import SwiftData

struct SessionEditorView: View {
    let existingSession: PokerSession?
    let suggestedLocations: [String]
    let suggestedBlinds: [String]

    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var modelContext
    @Environment(AppPreferences.self) private var preferences
    @Environment(\.colorScheme) private var colorScheme

    @State private var entryMode: EntryMode = .directNet
    @State private var isProfitSign: Bool = true
    @State private var directAmountText: String = ""
    @State private var buyInText: String = ""
    @State private var cashOutText: String = ""

    @State private var date: Date = Date()
    @State private var durationText: String = "4"
    @State private var location: String = ""
    @State private var blinds: String = "2/4"
    @State private var notes: String = ""

    @State private var showRebuyAlert: Bool = false
    @State private var rebuyAmountText: String = ""
    @State private var showDeleteConfirmation: Bool = false
    @State private var didInitialize: Bool = false

    private let durationPresets: [Double] = [2, 3, 4, 5, 6]

    private var isEditing: Bool {
        existingSession != nil
    }

    private var parsedDuration: Double? {
        guard let value = parseNumeric(durationText), value > 0 else { return nil }
        return value
    }

    private var parsedDirectNet: Double? {
        guard let raw = parseNumeric(directAmountText), raw >= 0 else { return nil }
        if raw == 0 { return 0 }
        return isProfitSign ? raw : -raw
    }

    private var parsedBuyIn: Double? {
        guard let raw = parseNumeric(buyInText), raw >= 0 else { return nil }
        return raw
    }

    private var parsedCashOut: Double? {
        guard let raw = parseNumeric(cashOutText), raw >= 0 else { return nil }
        return raw
    }

    private var computedNetProfit: Double? {
        switch entryMode {
        case .directNet:
            return parsedDirectNet
        case .buyInCashOut:
            guard let buyIn = parsedBuyIn, let cashOut = parsedCashOut else { return nil }
            return cashOut - buyIn
        }
    }

    private var computedHourlyRate: Double? {
        guard let net = computedNetProfit, let hours = parsedDuration, hours > 0 else { return nil }
        return net / hours
    }

    private var canSave: Bool {
        computedNetProfit != nil && parsedDuration != nil
    }

    var body: some View {
        NavigationStack {
            Form {
                profitEntrySection
                sessionInfoSection
                notesSection

                if isEditing {
                    Section {
                        Button(role: .destructive) {
                            showDeleteConfirmation = true
                        } label: {
                            HStack {
                                Spacer()
                                Label("删除此条战绩", systemImage: "trash")
                                    .font(.body.weight(.medium))
                                Spacer()
                            }
                        }
                    }
                }
            }
            .navigationTitle(isEditing ? "编辑大富翁战绩" : "新增大富翁战绩")
            #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
            #endif
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("取消") {
                        dismiss()
                    }
                }

                ToolbarItem(placement: .confirmationAction) {
                    Button("保存") {
                        saveSession()
                    }
                    .fontWeight(.semibold)
                    .disabled(!canSave)
                }
            }
            .onAppear {
                guard !didInitialize else { return }
                didInitialize = true
                configureInitialValues()
            }
            .onChange(of: entryMode) { oldMode, newMode in
                PokerTheme.hapticSelection()
                if oldMode == .buyInCashOut && newMode == .directNet,
                   let buyIn = parsedBuyIn,
                   let cashOut = parsedCashOut {
                    let net = cashOut - buyIn
                    isProfitSign = net >= 0
                    directAmountText = formatEditableNumber(abs(net))
                }
            }
            .alert("追加银行补给", isPresented: $showRebuyAlert) {
                TextField("输入本次补给资产", text: $rebuyAmountText)
                    #if os(iOS)
                    .keyboardType(.decimalPad)
                    #endif
                Button("取消", role: .cancel) {
                    rebuyAmountText = ""
                }
                Button("累加") {
                    if let add = parseNumeric(rebuyAmountText), add > 0 {
                        let current = parsedBuyIn ?? 0
                        buyInText = formatEditableNumber(current + add)
                        PokerTheme.hapticImpact()
                    }
                    rebuyAmountText = ""
                }
            } message: {
                Text("将自动累加到当前起始资产（当前：\(PokerFormatters.plainCurrency(parsedBuyIn ?? 0))）")
            }
            .alert("确认删除这条战绩？", isPresented: $showDeleteConfirmation) {
                Button("删除", role: .destructive) {
                    if let session = existingSession {
                        modelContext.delete(session)
                        try? modelContext.save()
                    }
                    dismiss()
                }
                Button("取消", role: .cancel) {}
            } message: {
                Text("删除后将自动重新计算所有累计曲线与统计数据，且无法撤销。")
            }
        }
    }

    private var profitEntrySection: some View {
        Section {
            Picker("录入方式", selection: $entryMode) {
                ForEach(EntryMode.allCases) { mode in
                    Text(mode.title).tag(mode)
                }
            }
            .pickerStyle(.segmented)
            .listRowInsets(EdgeInsets(top: 10, leading: 16, bottom: 10, trailing: 16))

            if entryMode == .directNet {
                directNetInputs
            } else {
                buyInCashOutInputs
            }

            if let net = computedNetProfit {
                livePreviewRow(net: net, hourly: computedHourlyRate)
            }
        } header: {
            Text("本场资产变动")
        }
    }

    private var directNetInputs: some View {
        let signColor = isProfitSign
            ? PokerTheme.positiveColor(scheme: preferences.profitColorScheme, colorScheme: colorScheme)
            : PokerTheme.negativeColor(scheme: preferences.profitColorScheme, colorScheme: colorScheme)

        return HStack(spacing: 12) {
            Button {
                PokerTheme.hapticSelection()
                isProfitSign.toggle()
            } label: {
                HStack(spacing: 4) {
                    Image(systemName: isProfitSign ? "plus" : "minus")
                        .font(.subheadline.weight(.bold))
                    Text(isProfitSign ? "正收益" : "负收益")
                        .font(.subheadline.weight(.semibold))
                }
                .foregroundStyle(.white)
                .padding(.horizontal, 14)
                .padding(.vertical, 9)
                .background(
                    Capsule(style: .continuous)
                        .fill(signColor)
                )
            }
            .buttonStyle(.plain)

            TextField("输入净资产变动（0 代表平局）", text: $directAmountText)
                .font(.system(.title2, design: .rounded, weight: .bold))
                .monospacedDigit()
                .multilineTextAlignment(.trailing)
                #if os(iOS)
                .keyboardType(.decimalPad)
                #endif
        }
        .padding(.vertical, 4)
    }

    private var buyInCashOutInputs: some View {
        Group {
            HStack(spacing: 10) {
                Text("起始资产")
                    .font(.body)
                Spacer()
                TextField("0", text: $buyInText)
                    .font(.system(.title3, design: .rounded, weight: .semibold))
                    .monospacedDigit()
                    .multilineTextAlignment(.trailing)
                    #if os(iOS)
                    .keyboardType(.decimalPad)
                    #endif
                    .frame(maxWidth: 130)

                Button {
                    rebuyAmountText = ""
                    showRebuyAlert = true
                } label: {
                    Text("+ 补给")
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

            HStack(spacing: 10) {
                Text("终盘资产")
                    .font(.body)
                Spacer()
                TextField("0", text: $cashOutText)
                    .font(.system(.title3, design: .rounded, weight: .semibold))
                    .monospacedDigit()
                    .multilineTextAlignment(.trailing)
                    #if os(iOS)
                    .keyboardType(.decimalPad)
                    #endif
                    .frame(maxWidth: 160)
            }
        }
    }

    private func livePreviewRow(net: Double, hourly: Double?) -> some View {
        let color = PokerTheme.profitColor(
            for: net,
            scheme: preferences.profitColorScheme,
            colorScheme: colorScheme
        )

        return HStack {
            VStack(alignment: .leading, spacing: 2) {
                Text("本场净资产")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                if let hourly {
                    Text("预计时均 \(PokerFormatters.signedHourly(hourly))")
                        .font(.caption2)
                        .monospacedDigit()
                        .foregroundStyle(.secondary)
                }
            }

            Spacer()

            Text(PokerFormatters.signedCurrency(net))
                .font(.system(.title2, design: .rounded, weight: .bold))
                .monospacedDigit()
                .foregroundStyle(color)
        }
        .padding(.vertical, 4)
    }

    private var sessionInfoSection: some View {
        Section("大富翁对局信息") {
            DatePicker("日期", selection: $date, displayedComponents: .date)

            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    Text("时长（小时）")
                    Spacer()
                    TextField("4", text: $durationText)
                        .font(.system(.body, design: .rounded, weight: .semibold))
                        .monospacedDigit()
                        .multilineTextAlignment(.trailing)
                        #if os(iOS)
                        .keyboardType(.decimalPad)
                        #endif
                        .frame(width: 90)
                }

                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        ForEach(durationPresets, id: \.self) { hours in
                            let isSelected = parsedDuration == hours
                            presetPill(
                                title: PokerFormatters.hours(hours),
                                isSelected: isSelected
                            ) {
                                durationText = formatEditableNumber(hours)
                            }
                        }
                    }
                }
            }
            .padding(.vertical, 2)

            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    Text("地点")
                    Spacer()
                    TextField("如：桌游馆、朋友家", text: $location)
                        .multilineTextAlignment(.trailing)
                }

                if !suggestedLocations.isEmpty {
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 8) {
                            ForEach(suggestedLocations, id: \.self) { loc in
                                presetPill(
                                    title: loc,
                                    isSelected: location.trimmingCharacters(in: .whitespacesAndNewlines) == loc
                                ) {
                                    location = loc
                                }
                            }
                        }
                    }
                }
            }
            .padding(.vertical, 2)

            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    Text("棋盘倍率")
                    Spacer()
                    TextField("如：2/4", text: $blinds)
                        .monospacedDigit()
                        .multilineTextAlignment(.trailing)
                }

                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        ForEach(suggestedBlinds, id: \.self) { blind in
                            presetPill(
                                title: blind,
                                isSelected: blinds.trimmingCharacters(in: .whitespacesAndNewlines) == blind
                            ) {
                                blinds = blind
                            }
                        }
                    }
                }
            }
            .padding(.vertical, 2)
        }
    }

    private var notesSection: some View {
        Section("备注（选填）") {
            TextField("记录关键地段交易、垄断策略或大富翁复盘心得…", text: $notes, axis: .vertical)
                .lineLimit(3...6)
        }
    }

    private func presetPill(title: String, isSelected: Bool, action: @escaping () -> Void) -> some View {
        Button {
            PokerTheme.hapticSelection()
            action()
        } label: {
            Text(title)
                .font(.caption.weight(isSelected ? .semibold : .regular))
                .foregroundStyle(isSelected ? Color.white : Color.primary)
                .padding(.horizontal, 10)
                .padding(.vertical, 6)
                .background(
                    Capsule(style: .continuous)
                        .fill(isSelected ? Color.accentColor : PokerTheme.tertiaryBackground)
                )
        }
        .buttonStyle(.plain)
    }

    private func configureInitialValues() {
        if let session = existingSession {
            date = session.date
            durationText = formatEditableNumber(session.durationHours)
            location = session.location
            blinds = session.blinds
            notes = session.notes

            if let buyIn = session.buyIn, let cashOut = session.cashOut {
                entryMode = .buyInCashOut
                buyInText = formatEditableNumber(buyIn)
                cashOutText = formatEditableNumber(cashOut)
            } else {
                entryMode = .directNet
                isProfitSign = session.netProfit >= 0
                directAmountText = formatEditableNumber(abs(session.netProfit))
            }
        } else {
            entryMode = preferences.defaultEntryMode
            durationText = formatEditableNumber(preferences.defaultDurationHours)
            blinds = preferences.defaultBlinds
            location = suggestedLocations.first ?? ""
            date = Date()
        }
    }

    private func saveSession() {
        guard let netProfit = computedNetProfit, let durationHours = parsedDuration else { return }

        let cleanedLocation = location.trimmingCharacters(in: .whitespacesAndNewlines)
        let finalLocation = cleanedLocation.isEmpty ? "其他" : cleanedLocation

        let cleanedBlinds = blinds.trimmingCharacters(in: .whitespacesAndNewlines)
        let finalBlinds = cleanedBlinds.isEmpty ? preferences.defaultBlinds : cleanedBlinds

        let cleanedNotes = notes.trimmingCharacters(in: .whitespacesAndNewlines)
        let savedBuyIn = entryMode == .buyInCashOut ? parsedBuyIn : nil
        let savedCashOut = entryMode == .buyInCashOut ? parsedCashOut : nil

        if let session = existingSession {
            session.date = date
            session.blinds = finalBlinds
            session.durationHours = durationHours
            session.netProfit = netProfit
            session.buyIn = savedBuyIn
            session.cashOut = savedCashOut
            session.location = finalLocation
            session.notes = cleanedNotes
        } else {
            let newSession = PokerSession(
                date: date,
                createdAt: Date(),
                blinds: finalBlinds,
                durationHours: durationHours,
                netProfit: netProfit,
                buyIn: savedBuyIn,
                cashOut: savedCashOut,
                location: finalLocation,
                notes: cleanedNotes
            )
            modelContext.insert(newSession)
            preferences.defaultBlinds = finalBlinds
        }

        try? modelContext.save()
        PokerTheme.hapticImpact()
        dismiss()
    }

    private func parseNumeric(_ text: String) -> Double? {
        let cleaned = text
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .replacingOccurrences(of: ",", with: "")
            .replacingOccurrences(of: "¥", with: "")
            .replacingOccurrences(of: "+", with: "")
        guard !cleaned.isEmpty else { return nil }
        return Double(cleaned)
    }

    private func formatEditableNumber(_ value: Double) -> String {
        if abs(value.rounded() - value) < 0.001 {
            return "\(Int(value.rounded()))"
        }
        return String(format: "%.1f", value)
    }
}
