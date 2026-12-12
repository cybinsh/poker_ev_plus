import SwiftUI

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
        ("15 花+两头顺", 15)
    ]

    private var parsedPot: Double {
        max(Double(potAmountText.trimmingCharacters(in: .whitespacesAndNewlines)) ?? 200, 1)
    }

    private var parsedBet: Double {
        max(Double(betAmountText.trimmingCharacters(in: .whitespacesAndNewlines)) ?? 100, 1)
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
        probabilitySectionCard(
            title: "口袋对翻牌速查",
            subtitle: "设套（Set Mining）与高牌压力精确概率",
            items: PokerQuickMathEngine.pocketPairFlopItems
        )

        probabilitySectionCard(
            title: "非对子 / 同花 / 起手发牌",
            subtitle: "翻牌命中率与经典起手牌出现频率",
            items: PokerQuickMathEngine.nonPairAndPreflopItems
        )
    }

    private func probabilitySectionCard(
        title: String,
        subtitle: String,
        items: [ProbabilityReferenceItem]
    ) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.headline)
                Text(subtitle)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            VStack(spacing: 0) {
                ForEach(Array(items.enumerated()), id: \.element.id) { index, item in
                    HStack(alignment: .center, spacing: 10) {
                        VStack(alignment: .leading, spacing: 3) {
                            Text(item.title)
                                .font(.subheadline.weight(item.highlight ? .bold : .semibold))
                                .foregroundStyle(.primary)

                            Text(item.detail)
                                .font(.caption2)
                                .foregroundStyle(.secondary)
                                .fixedSize(horizontal: false, vertical: true)
                        }

                        Spacer(minLength: 8)

                        VStack(alignment: .trailing, spacing: 2) {
                            Text(formatPercent(item.probability))
                                .font(.system(.headline, design: .rounded, weight: .bold))
                                .monospacedDigit()
                                .foregroundStyle(item.highlight ? Color.accentColor : .primary)

                            Text(item.ratioText)
                                .font(.system(size: 10, weight: .medium, design: .rounded))
                                .monospacedDigit()
                                .foregroundStyle(.secondary)
                        }
                        .frame(minWidth: 68, alignment: .trailing)
                    }
                    .padding(.vertical, 10)

                    if index < items.count - 1 {
                        Divider().opacity(0.5)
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
                VStack(alignment: .leading, spacing: 2) {
                    Text("Outs 实时速算器")
                        .font(.headline)
                    Text("精确组合概率 vs 牌桌 2-4 速算法")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                Spacer()
                Text("\(selectedOuts) Outs")
                    .font(.system(.title3, design: .rounded, weight: .bold))
                    .monospacedDigit()
                    .foregroundStyle(Color.accentColor)
            }

            Slider(
                value: Binding(
                    get: { Double(selectedOuts) },
                    set: { selectedOuts = Int($0.rounded()) }
                ),
                in: 1...20,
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

            HStack(spacing: 10) {
                outsMetricBox(
                    title: "翻牌 → 河牌（2 张）",
                    exact: formatPercent(calc.flopToRiver),
                    estimate: "4x 估 \(formatPercent(calc.ruleOf4Estimate))",
                    odds: String(format: "需赔率 %.1f : 1", calc.flopToRiverOddsAgainst),
                    accent: Color.accentColor
                )

                outsMetricBox(
                    title: "转牌 → 河牌（1 张）",
                    exact: formatPercent(calc.turnToRiver),
                    estimate: "2x 估 \(formatPercent(calc.ruleOf2Estimate))",
                    odds: String(format: "需赔率 %.1f : 1", calc.turnToRiverOddsAgainst),
                    accent: .orange
                )
            }
        }
        .pokerCard(padding: 16)

        VStack(alignment: .leading, spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                Text("常见听牌速查表")
                    .font(.headline)
                Text("点击任意一行可快速代入上方 Outs 速算器")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            HStack(spacing: 6) {
                Text("听牌类型")
                    .frame(maxWidth: .infinity, alignment: .leading)
                Text("补牌")
                    .frame(width: 36, alignment: .trailing)
                Text("转牌")
                    .frame(width: 50, alignment: .trailing)
                Text("到河牌")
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
                            VStack(alignment: .leading, spacing: 2) {
                                Text(draw.name)
                                    .font(.subheadline.weight(.semibold))
                                    .foregroundStyle(.primary)
                                Text(draw.subtitle)
                                    .font(.caption2)
                                    .foregroundStyle(.secondary)
                                    .lineLimit(1)
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)

                            Text("\(draw.outs)")
                                .font(.system(.subheadline, design: .rounded, weight: .semibold))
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
                        .padding(.vertical, 10)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)

                    if index < draws.count - 1 {
                        Divider().opacity(0.5)
                    }
                }
            }
        }
        .pokerCard(padding: 16)
    }

    private func outsMetricBox(
        title: String,
        exact: String,
        estimate: String,
        odds: String,
        accent: Color
    ) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title)
                .font(.caption2.weight(.semibold))
                .foregroundStyle(.secondary)
            Text(exact)
                .font(.system(.title2, design: .rounded, weight: .bold))
                .monospacedDigit()
                .foregroundStyle(accent)
            Text(estimate)
                .font(.caption2)
                .monospacedDigit()
                .foregroundStyle(.secondary)
            Text(odds)
                .font(.caption2.weight(.medium))
                .monospacedDigit()
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(12)
        .background(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .fill(PokerTheme.tertiaryBackground)
        )
    }

    // MARK: - Tab 3: 经典对决

    @ViewBuilder
    private var matchupsContent: some View {
        matchupGroupCard(
            title: "AA 对阵不同牌型",
            subtitle: "翻前单挑全下精确胜率参考（含平局平分）",
            items: PokerQuickMathEngine.aaMatchups
        )

        matchupGroupCard(
            title: "其他高频翻前全下",
            subtitle: "跑马、踢脚压制与同花连张对抗",
            items: PokerQuickMathEngine.classicMatchups
        )
    }

    private func matchupGroupCard(
        title: String,
        subtitle: String,
        items: [MatchupReferenceItem]
    ) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.headline)
                Text(subtitle)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            VStack(spacing: 12) {
                ForEach(items) { item in
                    VStack(spacing: 6) {
                        HStack(alignment: .firstTextBaseline) {
                            HStack(spacing: 6) {
                                Text(item.heroHand)
                                    .font(.system(.subheadline, design: .rounded, weight: .bold))
                                    .foregroundStyle(.primary)
                                Text("vs")
                                    .font(.caption2.weight(.semibold))
                                    .foregroundStyle(.secondary)
                                Text(item.villainHand)
                                    .font(.system(.subheadline, design: .rounded, weight: .bold))
                                    .foregroundStyle(.primary)
                                Text(item.tag)
                                    .font(.caption2)
                                    .foregroundStyle(.secondary)
                                    .lineLimit(1)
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

        VStack(alignment: .leading, spacing: 14) {
            VStack(alignment: .leading, spacing: 2) {
                Text("跟注盈亏平衡速算")
                    .font(.headline)
                Text("输入底池与对手下注额，立算所需最低胜率")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            HStack(spacing: 10) {
                VStack(alignment: .leading, spacing: 4) {
                    Text("下注前底池")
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
                    Text("对手下注额")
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

            HStack(spacing: 0) {
                potResultColumn(
                    title: "所需最低胜率",
                    value: formatPercent(calc.requiredEquity),
                    color: Color.accentColor
                )
                Divider().frame(height: 34)
                potResultColumn(
                    title: "底池赔率",
                    value: String(format: "%.1f : 1", calc.oddsToOne),
                    color: .primary
                )
                Divider().frame(height: 34)
                potResultColumn(
                    title: "翻 / 转最少 Outs",
                    value: "\(calc.minFlopOuts) / \(calc.minTurnOuts)",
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

        VStack(alignment: .leading, spacing: 12) {
            Text("常见下注尺度速查")
                .font(.headline)

            VStack(spacing: 0) {
                let benchmarks = PokerQuickMathEngine.potSizingBenchmarks
                ForEach(Array(benchmarks.enumerated()), id: \.element.label) { index, item in
                    let res = PokerQuickMathEngine.calculatePotOdds(potBeforeBet: 100, betAmount: 100 * item.multiplier)
                    HStack {
                        Text(item.label)
                            .font(.subheadline.weight(.semibold))
                            .frame(width: 82, alignment: .leading)

                        Text(String(format: "%.1f : 1", res.oddsToOne))
                            .font(.system(.caption, design: .rounded, weight: .medium))
                            .monospacedDigit()
                            .foregroundStyle(.secondary)

                        Spacer()

                        Text("需胜率 \(formatPercent(res.requiredEquity))")
                            .font(.system(.subheadline, design: .rounded, weight: .bold))
                            .monospacedDigit()
                            .foregroundStyle(Color.accentColor)
                    }
                    .padding(.vertical, 9)

                    if index < benchmarks.count - 1 {
                        Divider().opacity(0.5)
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

    // MARK: - Formatting

    private func formatPercent(_ value: Double) -> String {
        let pct = value * 100.0
        if pct < 1.0 {
            return String(format: "%.2f%%", pct)
        }
        return String(format: "%.1f%%", pct)
    }
}
