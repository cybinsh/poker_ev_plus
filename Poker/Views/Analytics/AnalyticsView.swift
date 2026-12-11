import SwiftUI

struct AnalyticsView: View {
    let sessions: [PokerSession]
    let canGoBack: Bool
    let onBackTap: () -> Void
    let onSettingsTap: () -> Void
    let onAddTap: () -> Void

    @Environment(AppPreferences.self) private var preferences
    @Environment(\.colorScheme) private var colorScheme

    @State private var timeRange: AnalyticsTimeRange = .all

    private var allRecords: [SessionRecord] {
        sessions.map(\.record)
    }

    private var scopedRecords: [SessionRecord] {
        PokerAnalyticsEngine.filter(allRecords, timeRange: timeRange)
    }

    private var metrics: OverviewMetrics {
        PokerAnalyticsEngine.overviewMetrics(for: scopedRecords)
    }

    private var monthlySummaries: [MonthlySummary] {
        PokerAnalyticsEngine.monthlySummaries(for: scopedRecords, ascending: false)
    }

    private var locationSummaries: [LocationSummary] {
        PokerAnalyticsEngine.locationSummaries(for: scopedRecords)
    }

    private var blindsSummaries: [BlindsSummary] {
        PokerAnalyticsEngine.blindsSummaries(for: scopedRecords)
    }

    private let twoColumns = [
        GridItem(.flexible(), spacing: 12),
        GridItem(.flexible(), spacing: 12)
    ]

    private let threeColumns = [
        GridItem(.flexible(), spacing: 10),
        GridItem(.flexible(), spacing: 10),
        GridItem(.flexible(), spacing: 10)
    ]

    var body: some View {
        NavigationStack {
            ScrollView {
                LazyVStack(spacing: 16) {
                    if sessions.isEmpty {
                        EmptyStateView(
                            title: "暂无统计数据",
                            subtitle: "录入牌局战绩后，这里将展示月度对比、胜率分析、地点与盲注拆解。",
                            buttonTitle: "新增战绩",
                            action: onAddTap
                        )
                    } else {
                        timeRangePicker

                        if scopedRecords.isEmpty {
                            EmptyStateView(
                                title: "该时间段暂无战绩",
                                subtitle: "切换至「全部」查看完整历史统计。"
                            )
                        } else {
                            efficiencySection
                            extremesSection
                            advancedInsightsSection
                            MonthlyProfitChartCard(summaries: monthlySummaries)
                            MonthlySummaryTableCard(summaries: monthlySummaries, totalMetrics: metrics)
                            LocationBreakdownCard(summaries: locationSummaries)
                            BlindsBreakdownCard(summaries: blindsSummaries)
                        }
                    }
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 12)
            }
            .background(PokerTheme.groupedBackground)
            .pokerPageNavigationBar(
                title: "统计",
                canGoBack: canGoBack,
                onBackTap: onBackTap
            ) {
                Button(action: onSettingsTap) {
                    Image(systemName: "gearshape")
                }
                .accessibilityLabel("设置")

                Button {
                    PokerTheme.hapticImpact()
                    onAddTap()
                } label: {
                    Image(systemName: "plus.circle.fill")
                        .font(.title3)
                }
                .accessibilityLabel("新增战绩")
            }
        }
    }

    private var timeRangePicker: some View {
        Picker("统计区间", selection: $timeRange) {
            ForEach(AnalyticsTimeRange.allCases) { range in
                Text(range.rawValue).tag(range)
            }
        }
        .pickerStyle(.segmented)
        .onChange(of: timeRange) { _, _ in
            PokerTheme.hapticSelection()
        }
    }

    private var efficiencySection: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("效率与胜率")
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(.secondary)
                .padding(.horizontal, 2)

            LazyVGrid(columns: twoColumns, spacing: 12) {
                MetricCardView(
                    title: "综合时薪",
                    value: PokerFormatters.signedHourly(metrics.hourlyRate),
                    subtitle: "净盈亏 \(PokerFormatters.signedCurrency(metrics.totalProfit))",
                    valueColor: PokerTheme.profitColor(
                        for: metrics.hourlyRate,
                        scheme: preferences.profitColorScheme,
                        colorScheme: colorScheme
                    )
                )

                MetricCardView(
                    title: "胜率",
                    value: PokerFormatters.winRate(metrics.winRate),
                    subtitle: "\(metrics.winningSessions)胜 · \(metrics.losingSessions)负\(metrics.breakevenSessions > 0 ? " · \(metrics.breakevenSessions)平" : "")"
                )

                MetricCardView(
                    title: "总时长",
                    value: PokerFormatters.hours(metrics.totalHours),
                    subtitle: "共 \(metrics.totalSessions) 场"
                )

                MetricCardView(
                    title: "场均盈亏",
                    value: PokerFormatters.signedCurrency(metrics.averageProfitPerSession, forceOneDecimal: true),
                    subtitle: "单场平均净收益",
                    valueColor: PokerTheme.profitColor(
                        for: metrics.averageProfitPerSession,
                        scheme: preferences.profitColorScheme,
                        colorScheme: colorScheme
                    )
                )
            }
        }
    }

    private var extremesSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("盈亏极值与均值")
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(.secondary)
                .padding(.horizontal, 2)

            LazyVGrid(columns: twoColumns, spacing: 12) {
                MetricCardView(
                    title: "单场最大盈利",
                    value: metrics.maxWin.map { PokerFormatters.signedCurrency($0) } ?? "—",
                    valueColor: metrics.maxWin != nil
                        ? PokerTheme.positiveColor(scheme: preferences.profitColorScheme, colorScheme: colorScheme)
                        : .secondary
                )

                MetricCardView(
                    title: "单场最大亏损",
                    value: metrics.maxLoss.map { PokerFormatters.signedCurrency($0) } ?? "—",
                    valueColor: metrics.maxLoss != nil
                        ? PokerTheme.negativeColor(scheme: preferences.profitColorScheme, colorScheme: colorScheme)
                        : .secondary
                )

                MetricCardView(
                    title: "平均盈利场收益",
                    value: metrics.averageWin.map { PokerFormatters.signedCurrency($0, forceOneDecimal: true) } ?? "—",
                    valueColor: metrics.averageWin != nil
                        ? PokerTheme.positiveColor(scheme: preferences.profitColorScheme, colorScheme: colorScheme)
                        : .secondary
                )

                MetricCardView(
                    title: "平均亏损场损失",
                    value: metrics.averageLoss.map { PokerFormatters.signedCurrency($0, forceOneDecimal: true) } ?? "—",
                    valueColor: metrics.averageLoss != nil
                        ? PokerTheme.negativeColor(scheme: preferences.profitColorScheme, colorScheme: colorScheme)
                        : .secondary
                )
            }
        }
    }

    private var advancedInsightsSection: some View {
        let streakSubtitle: String = {
            guard let outcome = metrics.currentStreakOutcome, metrics.currentStreakCount > 0 else {
                return "—"
            }
            switch outcome {
            case .win: return "当前 \(metrics.currentStreakCount) 连胜"
            case .loss: return "当前 \(metrics.currentStreakCount) 连负"
            case .breakeven: return "上场打平"
            }
        }()

        return VStack(alignment: .leading, spacing: 10) {
            Text("进阶洞察")
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(.secondary)
                .padding(.horizontal, 2)

            LazyVGrid(columns: threeColumns, spacing: 10) {
                MetricCardView(
                    title: "盈亏比",
                    value: PokerFormatters.ratio(metrics.profitLossRatio),
                    subtitle: "均赢 / 均亏"
                )

                MetricCardView(
                    title: "最长连胜",
                    value: "\(metrics.longestWinStreak) 场",
                    subtitle: streakSubtitle
                )

                MetricCardView(
                    title: "最大回撤",
                    value: metrics.maxDrawdown > 0
                        ? PokerFormatters.signedCurrency(-metrics.maxDrawdown)
                        : "0",
                    subtitle: "峰值至谷底",
                    valueColor: metrics.maxDrawdown > 0
                        ? PokerTheme.negativeColor(scheme: preferences.profitColorScheme, colorScheme: colorScheme)
                        : .secondary
                )
            }
        }
    }
}
