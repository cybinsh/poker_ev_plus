import SwiftUI

struct OverviewView: View {
    let sessions: [PokerSession]
    let onAddTap: () -> Void
    let onSettingsTap: () -> Void
    let onViewAllHistory: () -> Void
    let onEditSession: (PokerSession) -> Void

    @Environment(AppPreferences.self) private var preferences
    @Environment(\.colorScheme) private var colorScheme

    private var records: [SessionRecord] {
        sessions.map(\.record)
    }

    private var metrics: OverviewMetrics {
        PokerAnalyticsEngine.overviewMetrics(for: records)
    }

    private var recentSessions: [PokerSession] {
        sessions
            .sorted { !SessionRecord.chronologicalComparator($0.record, $1.record) }
            .prefix(5)
            .map { $0 }
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                LazyVStack(spacing: 16) {
                    if sessions.isEmpty {
                        EmptyStateView(
                            title: "还没有战绩记录",
                            subtitle: "记录你的第一场德州扑克牌局，自动生成资金曲线与胜率统计。",
                            buttonTitle: "记下第一场",
                            action: onAddTap
                        )
                    } else {
                        heroCard
                        CumulativeProfitChartCard(records: records)
                        recentSessionsCard
                    }
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 12)
            }
            .background(PokerTheme.groupedBackground)
            .navigationTitle("概览")
            .toolbar {
                ToolbarItemGroup(placement: toolbarTrailingPlacement) {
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
    }

    private var toolbarTrailingPlacement: ToolbarItemPlacement {
        #if os(iOS)
        .topBarTrailing
        #else
        .automatic
        #endif
    }

    private var heroCard: some View {
        let profitColor = PokerTheme.profitColor(
            for: metrics.totalProfit,
            scheme: preferences.profitColorScheme,
            colorScheme: colorScheme
        )

        return VStack(alignment: .leading, spacing: 16) {
            HStack(alignment: .center) {
                Text("累计净盈亏")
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
                    title: "综合时薪",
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
                    title: "场均盈亏",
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

    private var recentSessionsCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("最近战绩")
                    .font(.headline)

                Spacer()

                Button {
                    PokerTheme.hapticSelection()
                    onViewAllHistory()
                } label: {
                    HStack(spacing: 2) {
                        Text("查看全部")
                        Image(systemName: "chevron.right")
                            .font(.caption.weight(.semibold))
                    }
                    .font(.subheadline)
                }
            }

            VStack(spacing: 0) {
                ForEach(Array(recentSessions.enumerated()), id: \.element.id) { index, session in
                    NavigationLink {
                        SessionDetailView(
                            session: session,
                            allRecords: records,
                            onEdit: { onEditSession(session) }
                        )
                    } label: {
                        SessionRowView(record: session.record)
                            .padding(.vertical, 10)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)

                    if index < recentSessions.count - 1 {
                        Divider()
                            .padding(.leading, 14)
                    }
                }
            }
        }
        .pokerCard()
    }
}
