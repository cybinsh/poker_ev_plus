import SwiftUI

struct LocationBreakdownCard: View {
    let summaries: [LocationSummary]

    @Environment(AppPreferences.self) private var preferences
    @Environment(\.colorScheme) private var colorScheme

    private var maxMagnitude: Double {
        max(summaries.map { abs($0.totalProfit) }.max() ?? 1, 1)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("按地点分析")
                .font(.headline)

            VStack(spacing: 14) {
                ForEach(summaries) { item in
                    let color = PokerTheme.profitColor(
                        for: item.totalProfit,
                        scheme: preferences.profitColorScheme,
                        colorScheme: colorScheme
                    )
                    let progress = min(max(abs(item.totalProfit) / maxMagnitude, 0.04), 1.0)

                    VStack(alignment: .leading, spacing: 6) {
                        HStack(alignment: .firstTextBaseline) {
                            Text(item.location)
                                .font(.subheadline.weight(.semibold))
                                .foregroundStyle(.primary)

                            Text("\(item.sessionCount)场 · \(PokerFormatters.winRate(item.winRate))")
                                .font(.caption)
                                .monospacedDigit()
                                .foregroundStyle(.secondary)

                            Spacer()

                            VStack(alignment: .trailing, spacing: 1) {
                                Text(PokerFormatters.signedCurrency(item.totalProfit))
                                    .font(.system(.subheadline, design: .rounded, weight: .bold))
                                    .monospacedDigit()
                                    .foregroundStyle(color)

                                Text("\(PokerFormatters.hours(item.totalHours)) · \(PokerFormatters.signedHourly(item.hourlyRate))")
                                    .font(.caption2)
                                    .monospacedDigit()
                                    .foregroundStyle(.secondary)
                            }
                        }

                        GeometryReader { proxy in
                            ZStack(alignment: .leading) {
                                Capsule(style: .continuous)
                                    .fill(PokerTheme.tertiaryBackground)
                                    .frame(height: 6)

                                Capsule(style: .continuous)
                                    .fill(color.opacity(0.85))
                                    .frame(width: proxy.size.width * progress, height: 6)
                            }
                        }
                        .frame(height: 6)
                    }
                }
            }
        }
        .pokerCard()
    }
}

struct BlindsBreakdownCard: View {
    let summaries: [BlindsSummary]

    @Environment(AppPreferences.self) private var preferences
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("按棋盘倍率分析")
                .font(.headline)

            VStack(spacing: 0) {
                ForEach(Array(summaries.enumerated()), id: \.element.id) { index, item in
                    let color = PokerTheme.profitColor(
                        for: item.totalProfit,
                        scheme: preferences.profitColorScheme,
                        colorScheme: colorScheme
                    )

                    HStack(alignment: .center, spacing: 10) {
                        Text(item.blinds)
                            .font(.system(.subheadline, design: .rounded, weight: .bold))
                            .monospacedDigit()
                            .padding(.horizontal, 10)
                            .padding(.vertical, 5)
                            .background(
                                Capsule(style: .continuous)
                                    .fill(PokerTheme.tertiaryBackground)
                            )

                        VStack(alignment: .leading, spacing: 2) {
                            Text("\(item.sessionCount)场 · \(PokerFormatters.hours(item.totalHours)) · 胜率 \(PokerFormatters.winRate(item.winRate))")
                                .font(.caption)
                                .monospacedDigit()
                                .foregroundStyle(.secondary)

                            Text("效率：\(PokerFormatters.signedBBPerHour(item.bbPerHour))")
                                .font(.caption2.weight(.medium))
                                .monospacedDigit()
                                .foregroundStyle(.secondary)
                        }

                        Spacer()

                        VStack(alignment: .trailing, spacing: 2) {
                            Text(PokerFormatters.signedCurrency(item.totalProfit))
                                .font(.system(.subheadline, design: .rounded, weight: .bold))
                                .monospacedDigit()
                                .foregroundStyle(color)

                            Text(PokerFormatters.signedHourly(item.hourlyRate))
                                .font(.caption2)
                                .monospacedDigit()
                                .foregroundStyle(.secondary)
                        }
                    }
                    .padding(.vertical, 10)

                    if index < summaries.count - 1 {
                        Divider()
                    }
                }
            }
        }
        .pokerCard()
    }
}
