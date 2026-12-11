import SwiftUI

struct SessionDetailView: View {
    let session: PokerSession
    let allRecords: [SessionRecord]
    let onEdit: () -> Void

    @Environment(AppPreferences.self) private var preferences
    @Environment(\.colorScheme) private var colorScheme

    private var record: SessionRecord {
        session.record
    }

    private var cumulativePoint: CumulativePoint? {
        PokerAnalyticsEngine.cumulativeSeries(for: allRecords).first { $0.id == session.id }
    }

    private var profitColor: Color {
        PokerTheme.profitColor(
            for: record.netProfit,
            scheme: preferences.profitColorScheme,
            colorScheme: colorScheme
        )
    }

    private let columns = [
        GridItem(.flexible(), spacing: 12),
        GridItem(.flexible(), spacing: 12)
    ]

    var body: some View {
        ScrollView {
            VStack(spacing: 16) {
                headerCard
                metricsGrid
                if record.buyIn != nil && record.cashOut != nil {
                    buyInBreakdownCard
                }
                if let point = cumulativePoint {
                    cumulativeContextCard(point: point)
                }
                notesCard
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 12)
        }
        .background(PokerTheme.groupedBackground)
        .navigationTitle("战绩详情")
        #if os(iOS)
        .navigationBarTitleDisplayMode(.inline)
        .toolbarBackground(.visible, for: .navigationBar)
        #endif
        .toolbar {
            ToolbarItem(placement: .principal) {
                Text("战绩详情")
                    .font(.headline.weight(.semibold))
                    .foregroundStyle(.primary)
            }

            ToolbarItem(placement: toolbarTrailingPlacement) {
                Button("编辑") {
                    PokerTheme.hapticImpact()
                    onEdit()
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

    private var headerCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text(record.outcome.label)
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(profitColor)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 4)
                    .background(
                        Capsule(style: .continuous)
                            .fill(profitColor.opacity(0.14))
                    )

                Spacer()

                Text(PokerFormatters.fullDate(record.date))
                    .font(.subheadline)
                    .monospacedDigit()
                    .foregroundStyle(.secondary)
            }

            Text(PokerFormatters.signedCurrency(record.netProfit))
                .font(.system(size: 40, weight: .bold, design: .rounded))
                .monospacedDigit()
                .foregroundStyle(profitColor)

            HStack(spacing: 10) {
                Label(record.location.isEmpty ? "其他" : record.location, systemImage: "mappin.and.ellipse")
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(.primary)

                if !record.blinds.isEmpty {
                    Text("·")
                        .foregroundStyle(.secondary)
                    Text("盲注 \(record.blinds)")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .pokerCard(padding: 18)
    }

    private var metricsGrid: some View {
        LazyVGrid(columns: columns, spacing: 12) {
            MetricCardView(
                title: "本场时薪",
                value: PokerFormatters.signedHourly(record.hourlyRate),
                valueColor: profitColor
            )

            MetricCardView(
                title: "对局时长",
                value: PokerFormatters.hours(record.durationHours)
            )

            MetricCardView(
                title: "盲注级别",
                value: record.blinds.isEmpty ? "—" : record.blinds
            )

            MetricCardView(
                title: "BB / 小时",
                value: PokerFormatters.signedBBPerHour(record.bbPerHour),
                valueColor: record.bbPerHour != nil ? profitColor : .secondary
            )
        }
    }

    private var buyInBreakdownCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("买入与结账明细")
                .font(.headline)

            HStack(spacing: 0) {
                VStack(spacing: 4) {
                    Text("总买入")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    Text(PokerFormatters.plainCurrency(record.buyIn ?? 0))
                        .font(.system(.headline, design: .rounded, weight: .bold))
                        .monospacedDigit()
                }
                .frame(maxWidth: .infinity)

                Divider().frame(height: 30)

                VStack(spacing: 4) {
                    Text("结账离桌")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    Text(PokerFormatters.plainCurrency(record.cashOut ?? 0))
                        .font(.system(.headline, design: .rounded, weight: .bold))
                        .monospacedDigit()
                }
                .frame(maxWidth: .infinity)

                Divider().frame(height: 30)

                VStack(spacing: 4) {
                    Text("本场 ROI")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    Text(record.roi.map(PokerFormatters.signedPercentage) ?? "—")
                        .font(.system(.headline, design: .rounded, weight: .bold))
                        .monospacedDigit()
                        .foregroundStyle(profitColor)
                }
                .frame(maxWidth: .infinity)
            }
        }
        .pokerCard()
    }

    private func cumulativeContextCard(point: CumulativePoint) -> some View {
        let cumColor = PokerTheme.profitColor(
            for: point.cumulativeProfit,
            scheme: preferences.profitColorScheme,
            colorScheme: colorScheme
        )

        return VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("历史累计上下文")
                    .font(.headline)
                Spacer()
                Text("第 \(point.index) 场")
                    .font(.caption.weight(.medium))
                    .foregroundStyle(.secondary)
            }

            HStack(spacing: 0) {
                VStack(alignment: .leading, spacing: 4) {
                    Text("截至本场累计盈亏")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    Text(PokerFormatters.signedCurrency(point.cumulativeProfit))
                        .font(.system(.title3, design: .rounded, weight: .bold))
                        .monospacedDigit()
                        .foregroundStyle(cumColor)
                }
                .frame(maxWidth: .infinity, alignment: .leading)

                VStack(alignment: .trailing, spacing: 4) {
                    Text("累计时长 · 累计时薪")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    Text("\(PokerFormatters.hours(point.cumulativeHours)) · \(PokerFormatters.signedHourly(point.cumulativeHourlyRate))")
                        .font(.system(.subheadline, design: .rounded, weight: .semibold))
                        .monospacedDigit()
                        .foregroundStyle(.primary)
                }
            }
        }
        .pokerCard()
    }

    private var notesCard: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("复盘备注")
                .font(.headline)

            let trimmed = record.notes.trimmingCharacters(in: .whitespacesAndNewlines)
            if trimmed.isEmpty {
                Text("暂无备注，点击右上角「编辑」可补充关键手牌或牌桌心得。")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            } else {
                Text(trimmed)
                    .font(.body)
                    .foregroundStyle(.primary)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .pokerCard()
    }
}
