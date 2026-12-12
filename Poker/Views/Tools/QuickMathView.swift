import SwiftUI
import Charts

private struct OutsCurvePoint: Identifiable {
    let outs: Int
    let series: String
    let probability: Double
    var id: String { "\(series)-\(outs)" }
}

private struct PotCurvePoint: Identifiable {
    let multiplier: Double
    let requiredEquity: Double
    var id: Double { multiplier }
}

struct QuickMathView: View {
    @State private var selectedCategory: QuickMathCategory = .flopHits
    @State private var selectedOuts: Int = 9
    @State private var potAmountText: String = "200"
    @State private var betAmountText: String = "100"

    private let quickOutsPresets: [(label: String, outs: Int)] = [
        ("4 卡顺", 4),
        ("8 两头顺", 8),
        ("9 买花", 9),
        ("12 花+卡顺", 12),
        ("15 超级听牌", 15)
    ]

    private var parsedPot: Double {
        max(Double(potAmountText.trimmingCharacters(in: .whitespacesAndNewlines)) ?? 200, 1)
    }

    private var parsedBet: Double {
        max(Double(betAmountText.trimmingCharacters(in: .whitespacesAndNewlines)) ?? 100, 1)
    }

    private var outsCurveData: [OutsCurvePoint] {
        var points: [OutsCurvePoint] = []
        for o in 1...18 {
            let calc = PokerQuickMathEngine.calculateOuts(o)
            points.append(OutsCurvePoint(outs: o, series: "翻牌→河牌", probability: calc.flopToRiver * 100))
            points.append(OutsCurvePoint(outs: o, series: "转牌→河牌", probability: calc.turnToRiver * 100))
        }
        return points
    }

    private var potCurveData: [PotCurvePoint] {
        stride(from: 0.2, through: 2.0, by: 0.1).map { mult in
            let res = PokerQuickMathEngine.calculatePotOdds(potBeforeBet: 100, betAmount: 100 * mult)
            return PotCurvePoint(multiplier: mult, requiredEquity: res.requiredEquity * 100)
        }
    }

    var body: some View {
        VStack(spacing: 0) {
            Picker("速算分类", selection: $selectedCategory) {
                ForEach(QuickMathCategory.allCases) { category in
                    Text(category.rawValue).tag(category)
                }
            }
            .pickerStyle(.segmented)
            .padding(.horizontal, 16)
            .padding(.top, 12)
            .padding(.bottom, 10)
            .background(PokerTheme.groupedBackground)
            .onChange(of: selectedCategory) { _, _ in
                PokerTheme.hapticSelection()
            }

            ScrollView {
                LazyVStack(spacing: 14) {
                    switch selectedCategory {
                    case .flopHits:
                        flopHitsContent
                    case .draws:
                        drawsContent
                    case .matchups:
                        matchupsContent
                    case .potOdds:
                        potOddsContent
                    }
                }
                .padding(.horizontal, 16)
                .padding(.top, 2)
                .padding(.bottom, 24)
            }
            .scrollDismissesKeyboard(.interactively)
        }
        .background(PokerTheme.groupedBackground)
        .navigationTitle("德州速算")
        #if os(iOS)
        .navigationBarTitleDisplayMode(.inline)
        #endif
    }

    // MARK: - Tab 1: 成牌概率

    @ViewBuilder
    private var flopHitsContent: some View {
        flopHitsBarChartCard

        probabilitySectionCard(
            title: "口袋对",
            items: PokerQuickMathEngine.pocketPairFlopItems
        )

        probabilitySectionCard(
            title: "非对子 / 同花 / 发牌",
            items: PokerQuickMathEngine.nonPairAndPreflopItems
        )
    }

    private var flopHitsBarChartCard: some View {
        let chartItems: [(label: String, pct: Double, accent: Bool)] = [
            ("翻牌中Set", PokerQuickMathEngine.hitAtLeastOne(targetCards: 2, drawCount: 3, deckSize: 50) * 100, true),
            ("河牌中Set", PokerQuickMathEngine.hitAtLeastOne(targetCards: 2, drawCount: 5, deckSize: 50) * 100, true),
            ("KK见A", PokerQuickMathEngine.hitAtLeastOne(targetCards: 4, drawCount: 3, deckSize: 50) * 100, false),
            ("AK中对", PokerQuickMathEngine.hitAtLeastOne(targetCards: 6, drawCount: 3, deckSize: 50) * 100, false),
            ("QQ见AK", PokerQuickMathEngine.hitAtLeastOne(targetCards: 8, drawCount: 3, deckSize: 50) * 100, false),
            ("JJ见AKQ", PokerQuickMathEngine.hitAtLeastOne(targetCards: 12, drawCount: 3, deckSize: 50) * 100, false)
        ]

        return VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("翻牌概率一览")
                    .font(.headline)
                Spacer()
                Text("精确组合")
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(.secondary)
            }

            Chart(chartItems, id: \.label) { item in
                BarMark(
                    x: .value("概率", item.pct),
                    y: .value("场景", item.label)
                )
                .foregroundStyle(
                    item.accent
                        ? Color.accentColor
                        : Color.teal.opacity(0.75)
                )
                .cornerRadius(5)
                .annotation(position: .trailing, alignment: .leading, spacing: 6) {
                    Text(String(format: "%.1f%%", item.pct))
                        .font(.system(size: 11, weight: .bold, design: .rounded))
                        .monospacedDigit()
                        .foregroundStyle(item.accent ? Color.accentColor : .secondary)
                }
            }
            .chartXScale(domain: 0...72)
            .chartXAxis(.hidden)
            .chartYAxis {
                AxisMarks { value in
                    AxisValueLabel {
                        if let label = value.as(String.self) {
                            Text(label)
                                .font(.caption.weight(.medium))
                                .foregroundStyle(.primary)
                        }
                    }
                }
            }
            .frame(height: 176)
        }
        .pokerCard(padding: 16)
    }

    private func probabilitySectionCard(
        title: String,
        items: [ProbabilityReferenceItem]
    ) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(title)
                .font(.headline)

            VStack(spacing: 0) {
                ForEach(Array(items.enumerated()), id: \.element.id) { index, item in
                    VStack(spacing: 6) {
                        HStack(alignment: .center, spacing: 8) {
                            Text(item.title)
                                .font(.subheadline.weight(item.highlight ? .bold : .medium))
                                .foregroundStyle(.primary)
                                .lineLimit(1)

                            Spacer(minLength: 6)

                            Text(item.ratioText)
                                .font(.system(.caption2, design: .rounded, weight: .medium))
                                .monospacedDigit()
                                .foregroundStyle(.secondary)

                            Text(formatPercent(item.probability))
                                .font(.system(.subheadline, design: .rounded, weight: .bold))
                                .monospacedDigit()
                                .foregroundStyle(item.highlight ? Color.accentColor : .primary)
                                .frame(width: 54, alignment: .trailing)
                        }

                        GeometryReader { geo in
                            ZStack(alignment: .leading) {
                                Capsule(style: .continuous)
                                    .fill(PokerTheme.tertiaryBackground)
                                Capsule(style: .continuous)
                                    .fill(item.highlight ? Color.accentColor : Color.teal.opacity(0.65))
                                    .frame(width: max(4, geo.size.width * min(item.probability, 1.0)))
                            }
                        }
                        .frame(height: 4)
                    }
                    .padding(.vertical, 9)

                    if index < items.count - 1 {
                        Divider().opacity(0.45)
                    }
                }
            }
        }
        .pokerCard(padding: 16)
    }

    // MARK: - Tab 2: 听牌补牌

    @ViewBuilder
    private var drawsContent: some View {
        let calc = PokerQuickMathEngine.calculateOuts(selectedOuts)

        VStack(alignment: .leading, spacing: 14) {
            HStack {
                Text("Outs 速算")
                    .font(.headline)
                Spacer()
                Text("\(selectedOuts) Outs")
                    .font(.system(.headline, design: .rounded, weight: .bold))
                    .monospacedDigit()
                    .foregroundStyle(Color.accentColor)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 4)
                    .background(
                        Capsule(style: .continuous)
                            .fill(Color.accentColor.opacity(0.12))
                    )
            }

            // Dual Ring Gauges
            HStack(spacing: 12) {
                ringGaugeCard(
                    title: "翻牌 → 河牌",
                    probability: calc.flopToRiver,
                    subline: "4x 估 \(formatPercent(calc.ruleOf4Estimate)) · \(String(format: "%.1f:1", calc.flopToRiverOddsAgainst))",
                    color: Color.accentColor
                )

                ringGaugeCard(
                    title: "转牌 → 河牌",
                    probability: calc.turnToRiver,
                    subline: "2x 估 \(formatPercent(calc.ruleOf2Estimate)) · \(String(format: "%.1f:1", calc.turnToRiverOddsAgainst))",
                    color: .orange
                )
            }

            Slider(
                value: Binding(
                    get: { Double(selectedOuts) },
                    set: { selectedOuts = Int($0.rounded()) }
                ),
                in: 1...18,
                step: 1
            )
            .tint(Color.accentColor)

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(quickOutsPresets, id: \.outs) { preset in
                        let isSelected = selectedOuts == preset.outs
                        Button {
                            PokerTheme.hapticSelection()
                            selectedOuts = preset.outs
                        } label: {
                            Text(preset.label)
                                .font(.caption.weight(isSelected ? .semibold : .medium))
                                .foregroundStyle(isSelected ? .white : .primary)
                                .padding(.horizontal, 10)
                                .padding(.vertical, 6)
                                .background(
                                    Capsule(style: .continuous)
                                        .fill(isSelected ? Color.accentColor : PokerTheme.tertiaryBackground)
                                )
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
        }
        .pokerCard(padding: 16)

        // Outs Probability Curve Chart
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("Outs 命中曲线")
                    .font(.headline)
                Spacer()
                HStack(spacing: 10) {
                    legendDot(title: "2张", color: Color.accentColor)
                    legendDot(title: "1张", color: .orange)
                }
            }

            Chart {
                ForEach(outsCurveData) { point in
                    LineMark(
                        x: .value("Outs", point.outs),
                        y: .value("概率", point.probability),
                        series: .value("阶段", point.series)
                    )
                    .foregroundStyle(point.series == "翻牌→河牌" ? Color.accentColor : Color.orange)
                    .interpolationMethod(.catmullRom)
                    .lineStyle(StrokeStyle(lineWidth: 2.2))
                }

                RuleMark(x: .value("当前", selectedOuts))
                    .foregroundStyle(.secondary.opacity(0.35))
                    .lineStyle(StrokeStyle(lineWidth: 1, dash: [4, 3]))

                PointMark(
                    x: .value("Outs", selectedOuts),
                    y: .value("概率", calc.flopToRiver * 100)
                )
                .foregroundStyle(Color.accentColor)
                .symbolSize(48)

                PointMark(
                    x: .value("Outs", selectedOuts),
                    y: .value("概率", calc.turnToRiver * 100)
                )
                .foregroundStyle(Color.orange)
                .symbolSize(42)
            }
            .chartXScale(domain: 1...18)
            .chartYScale(domain: 0...70)
            .chartXAxis {
                AxisMarks(values: [1, 4, 8, 9, 12, 15, 18]) { value in
                    AxisGridLine().foregroundStyle(.secondary.opacity(0.12))
                    AxisValueLabel {
                        if let v = value.as(Int.self) {
                            Text("\(v)")
                                .font(.caption2)
                                .monospacedDigit()
                        }
                    }
                }
            }
            .chartYAxis {
                AxisMarks(position: .leading, values: [0, 20, 40, 60]) { value in
                    AxisGridLine().foregroundStyle(.secondary.opacity(0.14))
                    AxisValueLabel {
                        if let v = value.as(Int.self) {
                            Text("\(v)%")
                                .font(.caption2)
                                .monospacedDigit()
                        }
                    }
                }
            }
            .frame(height: 156)
        }
        .pokerCard(padding: 16)

        // Compact Draw Table
        VStack(alignment: .leading, spacing: 10) {
            Text("常见听牌")
                .font(.headline)

            HStack(spacing: 6) {
                Text("听牌")
                    .frame(maxWidth: .infinity, alignment: .leading)
                Text("Outs")
                    .frame(width: 36, alignment: .trailing)
                Text("转牌")
                    .frame(width: 50, alignment: .trailing)
                Text("河牌")
                    .frame(width: 54, alignment: .trailing)
            }
            .font(.caption2.weight(.semibold))
            .foregroundStyle(.secondary)

            VStack(spacing: 0) {
                let draws = PokerQuickMathEngine.commonDraws
                ForEach(Array(draws.enumerated()), id: \.element.id) { index, draw in
                    Button {
                        PokerTheme.hapticSelection()
                        selectedOuts = draw.outs
                    } label: {
                        HStack(spacing: 6) {
                            Text(draw.name)
                                .font(.subheadline.weight(selectedOuts == draw.outs ? .bold : .medium))
                                .foregroundStyle(selectedOuts == draw.outs ? Color.accentColor : .primary)
                                .frame(maxWidth: .infinity, alignment: .leading)

                            Text("\(draw.outs)")
                                .font(.system(.caption, design: .rounded, weight: .semibold))
                                .monospacedDigit()
                                .foregroundStyle(.secondary)
                                .frame(width: 36, alignment: .trailing)

                            Text(formatPercent(draw.flopToTurn))
                                .font(.system(.caption, design: .rounded, weight: .semibold))
                                .monospacedDigit()
                                .foregroundStyle(.secondary)
                                .frame(width: 50, alignment: .trailing)

                            Text(formatPercent(draw.flopToRiver))
                                .font(.system(.subheadline, design: .rounded, weight: .bold))
                                .monospacedDigit()
                                .foregroundStyle(Color.accentColor)
                                .frame(width: 54, alignment: .trailing)
                        }
                        .padding(.vertical, 9)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)

                    if index < draws.count - 1 {
                        Divider().opacity(0.45)
                    }
                }
            }
        }
        .pokerCard(padding: 16)
    }

    private func ringGaugeCard(
        title: String,
        probability: Double,
        subline: String,
        color: Color
    ) -> some View {
        VStack(spacing: 8) {
            ZStack {
                Circle()
                    .stroke(color.opacity(0.16), lineWidth: 7)
                Circle()
                    .trim(from: 0, to: min(probability, 1.0))
                    .stroke(color, style: StrokeStyle(lineWidth: 7, lineCap: .round))
                    .rotationEffect(.degrees(-90))
                    .animation(.easeOut(duration: 0.25), value: probability)

                Text(formatPercent(probability))
                    .font(.system(.subheadline, design: .rounded, weight: .bold))
                    .monospacedDigit()
                    .foregroundStyle(.primary)
            }
            .frame(width: 68, height: 68)

            VStack(spacing: 2) {
                Text(title)
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.primary)
                Text(subline)
                    .font(.system(size: 10, design: .rounded))
                    .monospacedDigit()
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 12)
        .padding(.horizontal, 8)
        .background(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .fill(PokerTheme.tertiaryBackground)
        )
    }

    // MARK: - Tab 3: 经典对决

    @ViewBuilder
    private var matchupsContent: some View {
        aaEquityChartCard

        matchupGroupCard(
            title: "AA 对阵",
            items: PokerQuickMathEngine.aaMatchups
        )

        matchupGroupCard(
            title: "高频翻前全下",
            items: PokerQuickMathEngine.classicMatchups
        )
    }

    private var aaEquityChartCard: some View {
        let sortedAA = PokerQuickMathEngine.aaMatchups.sorted { $0.heroEquity > $1.heroEquity }

        return VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("AA 胜率对比")
                    .font(.headline)
                Spacer()
                Text("76s 最抗 AA")
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(.orange)
            }

            Chart(sortedAA) { item in
                BarMark(
                    x: .value("对手", item.villainHand),
                    y: .value("胜率", item.heroEquity * 100)
                )
                .foregroundStyle(
                    item.villainHand == "76s"
                        ? Color.orange
                        : Color.accentColor
                )
                .cornerRadius(5)
                .annotation(position: .top, spacing: 3) {
                    Text(String(format: "%.0f%%", item.heroEquity * 100))
                        .font(.system(size: 9, weight: .bold, design: .rounded))
                        .monospacedDigit()
                        .foregroundStyle(.secondary)
                }
            }
            .chartYScale(domain: 65...100)
            .chartYAxis(.hidden)
            .chartXAxis {
                AxisMarks { value in
                    AxisValueLabel {
                        if let label = value.as(String.self) {
                            Text(label)
                                .font(.system(size: 10, weight: .semibold, design: .rounded))
                                .foregroundStyle(.primary)
                        }
                    }
                }
            }
            .frame(height: 152)
        }
        .pokerCard(padding: 16)
    }

    private func matchupGroupCard(
        title: String,
        items: [MatchupReferenceItem]
    ) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(title)
                .font(.headline)

            VStack(spacing: 11) {
                ForEach(items) { item in
                    VStack(spacing: 5) {
                        HStack(alignment: .firstTextBaseline) {
                            HStack(spacing: 5) {
                                Text("\(item.heroHand) vs \(item.villainHand)")
                                    .font(.system(.subheadline, design: .rounded, weight: .bold))
                                    .foregroundStyle(.primary)
                                Text(item.tag)
                                    .font(.caption2)
                                    .foregroundStyle(.secondary)
                            }

                            Spacer(minLength: 6)

                            HStack(spacing: 4) {
                                Text(formatPercent(item.heroEquity))
                                    .foregroundStyle(Color.accentColor)
                                Text("/")
                                    .foregroundStyle(.tertiary)
                                Text(formatPercent(item.villainEquity))
                                    .foregroundStyle(.secondary)
                            }
                            .font(.system(.caption, design: .rounded, weight: .bold))
                            .monospacedDigit()
                        }

                        GeometryReader { geo in
                            let heroWidth = max(4, geo.size.width * item.heroEquity)
                            HStack(spacing: 2) {
                                RoundedRectangle(cornerRadius: 4, style: .continuous)
                                    .fill(Color.accentColor)
                                    .frame(width: heroWidth)
                                RoundedRectangle(cornerRadius: 4, style: .continuous)
                                    .fill(PokerTheme.tertiaryBackground)
                            }
                        }
                        .frame(height: 6)
                    }
                }
            }
        }
        .pokerCard(padding: 16)
    }

    // MARK: - Tab 4: 底池赔率

    @ViewBuilder
    private var potOddsContent: some View {
        let calc = PokerQuickMathEngine.calculatePotOdds(
            potBeforeBet: parsedPot,
            betAmount: parsedBet
        )
        let currentMultiplier = min(max(parsedBet / parsedPot, 0.2), 2.0)

        VStack(alignment: .leading, spacing: 14) {
            HStack {
                Text("跟注赔率速算")
                    .font(.headline)
                Spacer()
                Text(String(format: "%.1f : 1", calc.oddsToOne))
                    .font(.system(.subheadline, design: .rounded, weight: .bold))
                    .monospacedDigit()
                    .foregroundStyle(Color.accentColor)
            }

            HStack(spacing: 10) {
                VStack(alignment: .leading, spacing: 4) {
                    Text("底池")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    TextField("200", text: $potAmountText)
                        .font(.system(.headline, design: .rounded, weight: .bold))
                        .monospacedDigit()
                        #if os(iOS)
                        .keyboardType(.decimalPad)
                        #endif
                        .padding(.horizontal, 12)
                        .padding(.vertical, 9)
                        .background(
                            RoundedRectangle(cornerRadius: 10, style: .continuous)
                                .fill(PokerTheme.tertiaryBackground)
                        )
                }

                VStack(alignment: .leading, spacing: 4) {
                    Text("对手下注")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    TextField("100", text: $betAmountText)
                        .font(.system(.headline, design: .rounded, weight: .bold))
                        .monospacedDigit()
                        #if os(iOS)
                        .keyboardType(.decimalPad)
                        #endif
                        .padding(.horizontal, 12)
                        .padding(.vertical, 9)
                        .background(
                            RoundedRectangle(cornerRadius: 10, style: .continuous)
                                .fill(PokerTheme.tertiaryBackground)
                        )
                }
            }

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(PokerQuickMathEngine.potSizingBenchmarks, id: \.label) { item in
                        Button {
                            PokerTheme.hapticSelection()
                            let value = (parsedPot * item.multiplier).rounded()
                            betAmountText = "\(Int(max(value, 1)))"
                        } label: {
                            Text(item.label)
                                .font(.caption.weight(.medium))
                                .foregroundStyle(.primary)
                                .padding(.horizontal, 10)
                                .padding(.vertical, 6)
                                .background(
                                    Capsule(style: .continuous)
                                        .fill(PokerTheme.tertiaryBackground)
                                )
                        }
                        .buttonStyle(.plain)
                    }
                }
            }

            // Visual Pot Composition Bar
            VStack(spacing: 6) {
                GeometryReader { geo in
                    let total = max(calc.totalPotAfterCall, 1)
                    let potW = geo.size.width * (calc.potBeforeBet / total)
                    let betW = geo.size.width * (calc.betAmount / total)
                    HStack(spacing: 2) {
                        RoundedRectangle(cornerRadius: 4, style: .continuous)
                            .fill(Color.secondary.opacity(0.35))
                            .frame(width: max(4, potW))
                        RoundedRectangle(cornerRadius: 4, style: .continuous)
                            .fill(Color.orange.opacity(0.8))
                            .frame(width: max(4, betW))
                        RoundedRectangle(cornerRadius: 4, style: .continuous)
                            .fill(Color.accentColor)
                    }
                }
                .frame(height: 8)

                HStack {
                    legendDot(title: "原池", color: .secondary.opacity(0.5))
                    legendDot(title: "对手下注", color: .orange)
                    legendDot(title: "你的跟注（\(formatPercent(calc.requiredEquity))）", color: Color.accentColor)
                    Spacer()
                }
            }

            HStack(spacing: 0) {
                potResultColumn(
                    title: "最低胜率",
                    value: formatPercent(calc.requiredEquity),
                    color: Color.accentColor
                )
                Divider().frame(height: 32)
                potResultColumn(
                    title: "底池赔率",
                    value: String(format: "%.1f : 1", calc.oddsToOne),
                    color: .primary
                )
                Divider().frame(height: 32)
                potResultColumn(
                    title: "最少 Outs",
                    value: "翻\(calc.minFlopOuts) / 转\(calc.minTurnOuts)",
                    color: .orange
                )
            }
            .padding(.vertical, 10)
            .background(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .fill(PokerTheme.tertiaryBackground)
            )
        }
        .pokerCard(padding: 16)

        // Pot Sizing -> Breakeven Equity Curve
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("下注尺度 → 所需胜率")
                    .font(.headline)
                Spacer()
                Text("16.7% ~ 40%")
                    .font(.caption2.weight(.semibold))
                    .monospacedDigit()
                    .foregroundStyle(.secondary)
            }

            Chart {
                ForEach(potCurveData) { point in
                    AreaMark(
                        x: .value("尺度", point.multiplier),
                        yStart: .value("起点", 10),
                        yEnd: .value("胜率", point.requiredEquity)
                    )
                    .foregroundStyle(
                        LinearGradient(
                            colors: [Color.accentColor.opacity(0.22), Color.accentColor.opacity(0.02)],
                            startPoint: .top,
                            endPoint: .bottom
                        )
                    )
                    .interpolationMethod(.catmullRom)

                    LineMark(
                        x: .value("尺度", point.multiplier),
                        y: .value("胜率", point.requiredEquity)
                    )
                    .foregroundStyle(Color.accentColor)
                    .lineStyle(StrokeStyle(lineWidth: 2.2))
                    .interpolationMethod(.catmullRom)
                }

                PointMark(
                    x: .value("当前", currentMultiplier),
                    y: .value("胜率", calc.requiredEquity * 100)
                )
                .foregroundStyle(.orange)
                .symbolSize(56)
            }
            .chartXScale(domain: 0.2...2.0)
            .chartYScale(domain: 10...45)
            .chartXAxis {
                AxisMarks(values: [0.33, 0.5, 0.75, 1.0, 1.5, 2.0]) { value in
                    AxisGridLine().foregroundStyle(.secondary.opacity(0.12))
                    AxisValueLabel {
                        if let v = value.as(Double.self) {
                            Text(v == 0.33 ? "1/3" : (v == 0.5 ? "1/2" : (v == 1.0 ? "1x" : String(format: "%.1fx", v))))
                                .font(.caption2)
                                .monospacedDigit()
                        }
                    }
                }
            }
            .chartYAxis {
                AxisMarks(position: .leading, values: [15, 25, 35, 45]) { value in
                    AxisGridLine().foregroundStyle(.secondary.opacity(0.14))
                    AxisValueLabel {
                        if let v = value.as(Int.self) {
                            Text("\(v)%")
                                .font(.caption2)
                                .monospacedDigit()
                        }
                    }
                }
            }
            .frame(height: 146)
        }
        .pokerCard(padding: 16)

        VStack(alignment: .leading, spacing: 10) {
            Text("尺度速查")
                .font(.headline)

            VStack(spacing: 0) {
                let benchmarks = PokerQuickMathEngine.potSizingBenchmarks
                ForEach(Array(benchmarks.enumerated()), id: \.element.label) { index, item in
                    let res = PokerQuickMathEngine.calculatePotOdds(potBeforeBet: 100, betAmount: 100 * item.multiplier)
                    HStack {
                        Text(item.label)
                            .font(.subheadline.weight(.semibold))
                            .frame(width: 78, alignment: .leading)

                        Text(String(format: "%.1f : 1", res.oddsToOne))
                            .font(.system(.caption, design: .rounded, weight: .medium))
                            .monospacedDigit()
                            .foregroundStyle(.secondary)

                        Spacer()

                        Text(formatPercent(res.requiredEquity))
                            .font(.system(.subheadline, design: .rounded, weight: .bold))
                            .monospacedDigit()
                            .foregroundStyle(Color.accentColor)
                    }
                    .padding(.vertical, 8)

                    if index < benchmarks.count - 1 {
                        Divider().opacity(0.45)
                    }
                }
            }
        }
        .pokerCard(padding: 16)
    }

    private func potResultColumn(title: String, value: String, color: Color) -> some View {
        VStack(spacing: 4) {
            Text(title)
                .font(.caption2)
                .foregroundStyle(.secondary)
            Text(value)
                .font(.system(.headline, design: .rounded, weight: .bold))
                .monospacedDigit()
                .foregroundStyle(color)
        }
        .frame(maxWidth: .infinity)
    }

    private func legendDot(title: String, color: Color) -> some View {
        HStack(spacing: 4) {
            Circle()
                .fill(color)
                .frame(width: 6, height: 6)
            Text(title)
                .font(.system(size: 10, weight: .medium))
                .foregroundStyle(.secondary)
        }
    }

    // MARK: - Formatting

    private func formatPercent(_ value: Double) -> String {
        let pct = value * 100.0
        if pct < 1.0 {
            return String(format: "%.2f%%", pct)
        }
        return String(format: "%.1f%%", pct)
    }
}
