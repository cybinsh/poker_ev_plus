import SwiftUI

struct AnalyticsView: View {
    let sessions: [PokerSession]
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
                        HStack {
                            Spacer()
                            settingsButton
                        }

                        EmptyStateView(
                            title: "暂无统计数据",
                            subtitle: "录入对局战绩后，这里将展示累计曲线、月度对比、胜率分析、地点与档位拆解。",
                            buttonTitle: "新增战绩",
                            action: onAddTap
                        )
                    } else {
                        HStack(spacing: 10) {
                            timeRangePicker
                            settingsButton
                        }

                        if scopedRecords.isEmpty {
                            EmptyStateView(
                                title: "该时间段暂无战绩",
                                subtitle: "切换至「全部」查看完整历史统计。"
                            )
                        } else {
                            overviewHeroCard
                            CumulativeProfitChartCard(records: scopedRecords)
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
            #if os(iOS)
            .toolbar(.hidden, for: .navigationBar)
            #endif
        }
    }

    private var settingsButton: some View {
        Button {
            PokerTheme.hapticSelection()
            onSettingsTap()
        } label: {
            Image(systemName: "gearshape")
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(.secondary)
                .frame(width: 32, height: 32)
                .background(
                    Circle()
                        .fill(PokerTheme.cardBackground)
                )
        }
        .buttonStyle(.plain)
        .accessibilityLabel("设置")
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

    private var overviewHeroCard: some View {
        let profitColor = PokerTheme.profitColor(
            for: metrics.totalProfit,
            scheme: preferences.profitColorScheme,
            colorScheme: colorScheme
        )

        return VStack(alignment: .leading, spacing: 16) {
            HStack(alignment: .center) {
                Text("累计净分")
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(.secondary)

                Spacer()

                Text("\(metrics.totalSessions) 场 · \(PokerFormatters.hours(metrics.totalHours))")
                    .font(.caption.weight(.medium))
                    .monospacedDigit()
                    .foregroundStyle(.secondary)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 4)
                    .background(
                        Capsule(style: .continuous)
                            .fill(PokerTheme.tertiaryBackground)
                    )
            }

            Text(PokerFormatters.signedCurrency(metrics.totalProfit))
                .font(.system(size: 40, weight: .bold, design: .rounded))
                .monospacedDigit()
                .foregroundStyle(profitColor)
                .lineLimit(1)
                .minimumScaleFactor(0.7)

            Divider()

            HStack(spacing: 0) {
                heroMiniMetric(
                    title: "时均净分",
                    value: PokerFormatters.signedHourly(metrics.hourlyRate),
                    color: PokerTheme.profitColor(
                        for: metrics.hourlyRate,
                        scheme: preferences.profitColorScheme,
                        colorScheme: colorScheme
                    )
                )

                Divider()
                    .frame(height: 32)

                heroMiniMetric(
                    title: "胜率",
                    value: PokerFormatters.winRate(metrics.winRate),
                    subtitle: "\(metrics.winningSessions)胜\(metrics.losingSessions)负\(metrics.breakevenSessions > 0 ? "\(metrics.breakevenSessions)平" : "")",
                    color: .primary
                )

                Divider()
                    .frame(height: 32)

                heroMiniMetric(
                    title: "场均净分",
                    value: PokerFormatters.signedCurrency(metrics.averageProfitPerSession, forceOneDecimal: true),
                    color: PokerTheme.profitColor(
                        for: metrics.averageProfitPerSession,
                        scheme: preferences.profitColorScheme,
                        colorScheme: colorScheme
                    )
                )
            }
        }
        .pokerCard(padding: 18)
    }

    private func heroMiniMetric(
        title: String,
        value: String,
        subtitle: String? = nil,
        color: Color
    ) -> some View {
        VStack(alignment: .center, spacing: 3) {
            Text(title)
                .font(.caption2)
                .foregroundStyle(.secondary)

            Text(value)
                .font(.system(.subheadline, design: .rounded, weight: .bold))
                .monospacedDigit()
                .foregroundStyle(color)
                .lineLimit(1)
                .minimumScaleFactor(0.8)

            if let subtitle {
                Text(subtitle)
                    .font(.system(size: 10))
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
        }
        .frame(maxWidth: .infinity)
    }

    private var efficiencySection: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("效率与胜率")
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(.secondary)
                .padding(.horizontal, 2)

            LazyVGrid(columns: twoColumns, spacing: 12) {
                MetricCardView(
                    title: "时均得分",
                    value: PokerFormatters.signedHourly(metrics.hourlyRate),
                    subtitle: "净积分 \(PokerFormatters.signedCurrency(metrics.totalProfit))",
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
                    title: "场均积分",
                    value: PokerFormatters.signedCurrency(metrics.averageProfitPerSession, forceOneDecimal: true),
                    subtitle: "单场平均净积分",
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
            Text("积分极值与均值")
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(.secondary)
                .padding(.horizontal, 2)

            LazyVGrid(columns: twoColumns, spacing: 12) {
                MetricCardView(
                    title: "单场最高得分",
                    value: metrics.maxWin.map { PokerFormatters.signedCurrency($0) } ?? "—",
                    valueColor: metrics.maxWin != nil
                        ? PokerTheme.positiveColor(scheme: preferences.profitColorScheme, colorScheme: colorScheme)
                        : .secondary
                )

                MetricCardView(
                    title: "单场最大失分",
                    value: metrics.maxLoss.map { PokerFormatters.signedCurrency($0) } ?? "—",
                    valueColor: metrics.maxLoss != nil
                        ? PokerTheme.negativeColor(scheme: preferences.profitColorScheme, colorScheme: colorScheme)
                        : .secondary
                )

                MetricCardView(
                    title: "胜场场均得分",
                    value: metrics.averageWin.map { PokerFormatters.signedCurrency($0, forceOneDecimal: true) } ?? "—",
                    valueColor: metrics.averageWin != nil
                        ? PokerTheme.positiveColor(scheme: preferences.profitColorScheme, colorScheme: colorScheme)
                        : .secondary
                )

                MetricCardView(
                    title: "负场场均失分",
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
            case .breakeven: return "上场平局"
            }
        }()

        return VStack(alignment: .leading, spacing: 10) {
            Text("进阶洞察")
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(.secondary)
                .padding(.horizontal, 2)

            LazyVGrid(columns: threeColumns, spacing: 10) {
                MetricCardView(
                    title: "得失比",
                    value: PokerFormatters.ratio(metrics.profitLossRatio),
                    subtitle: "均得 / 均失"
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
