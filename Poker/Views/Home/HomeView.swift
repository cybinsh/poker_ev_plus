import SwiftUI

private struct HomeToolItem: Identifiable {
    let id: String
    let title: String
    let subtitle: String
    let systemImage: String
    let tint: Color
}

struct HomeView: View {
    let onStartGameTap: () -> Void

    private let toolItems: [HomeToolItem] = [
        HomeToolItem(
            id: "equity",
            title: "胜率计算",
            subtitle: "翻前 / 翻后模拟",
            systemImage: "desktopcomputer",
            tint: .orange
        ),
        HomeToolItem(
            id: "call_fold",
            title: "Call / Fold",
            subtitle: "关键决策参考",
            systemImage: "sparkles",
            tint: .purple
        ),
        HomeToolItem(
            id: "timer",
            title: "倒计时",
            subtitle: "回合 / 行动计时",
            systemImage: "timer",
            tint: .red
        ),
        HomeToolItem(
            id: "quick_math",
            title: "德州速算",
            subtitle: "成牌 / 买花 / 胜率速查",
            systemImage: "percent",
            tint: .teal
        )
    ]

    private let columns = [
        GridItem(.flexible(), spacing: 12),
        GridItem(.flexible(), spacing: 12)
    ]

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    showcaseBanner
                    startGameCard
                    toolsSection
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 14)
            }
            .background(PokerTheme.groupedBackground)
            .pokerPageNavigationBar(title: "首页") {
                EmptyView()
            }
        }
    }

    // MARK: - Minimalist Geek Showcase Banner

    private var showcaseBanner: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .fill(
                    LinearGradient(
                        colors: [
                            Color(red: 0.06, green: 0.08, blue: 0.12),
                            Color(red: 0.10, green: 0.14, blue: 0.20)
                        ],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                )

            // Subtle emerald-cyan ambient glow behind geek bar emblem
            Circle()
                .fill(
                    RadialGradient(
                        colors: [
                            Color(red: 0.16, green: 0.80, blue: 0.58).opacity(0.24),
                            Color.clear
                        ],
                        center: .center,
                        startRadius: 2,
                        endRadius: 72
                    )
                )
                .frame(width: 144, height: 144)
                .offset(x: 124, y: 0)

            HStack(alignment: .center, spacing: 12) {
                VStack(alignment: .leading, spacing: 5) {
                    Text("德州记")
                        .font(.system(size: 22, weight: .bold, design: .rounded))
                        .foregroundStyle(.white)

                    Text("牌桌决策 · 多人结算 · 战绩统计")
                        .font(.caption.weight(.medium))
                        .foregroundStyle(Color.white.opacity(0.76))
                        .lineLimit(1)
                }

                Spacer(minLength: 8)

                geekBarsEmblem
            }
            .padding(.horizontal, 18)
            .padding(.vertical, 14)
        }
        .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .strokeBorder(Color.white.opacity(0.09), lineWidth: 0.8)
        )
        .shadow(color: Color.black.opacity(0.14), radius: 10, x: 0, y: 5)
    }

    private var geekBarsEmblem: some View {
        HStack(alignment: .bottom, spacing: 5) {
            geekBar(height: 16, opacity: 0.45)
            geekBar(height: 26, opacity: 0.68)
            geekBar(height: 21, opacity: 0.56)
            geekBar(height: 36, opacity: 1.0)
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 8)
        .background(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .fill(Color.white.opacity(0.06))
                .overlay(
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .strokeBorder(Color.white.opacity(0.08), lineWidth: 0.6)
                )
        )
        .accessibilityHidden(true)
    }

    private func geekBar(height: CGFloat, opacity: Double) -> some View {
        RoundedRectangle(cornerRadius: 3, style: .continuous)
            .fill(
                LinearGradient(
                    colors: [
                        Color(red: 0.22, green: 0.90, blue: 0.64).opacity(opacity),
                        Color(red: 0.14, green: 0.68, blue: 0.96).opacity(opacity * 0.85)
                    ],
                    startPoint: .top,
                    endPoint: .bottom
                )
            )
            .frame(width: 7, height: height)
    }

    // MARK: - Start Game

    private var startGameCard: some View {
        Button {
            PokerTheme.hapticImpact()
            onStartGameTap()
        } label: {
            HStack(spacing: 14) {
                ZStack {
                    RoundedRectangle(cornerRadius: 16, style: .continuous)
                        .fill(Color.green.opacity(0.14))
                        .frame(width: 56, height: 56)

                    Image(systemName: "play.circle.fill")
                        .font(.system(size: 28, weight: .semibold))
                        .foregroundStyle(.green)
                }

                VStack(alignment: .leading, spacing: 4) {
                    Text("开一局")
                        .font(.title3.weight(.bold))
                        .foregroundStyle(.primary)

                    Text("立即新建多人对局并实时计分")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(2)
                }

                Spacer()

                Image(systemName: "chevron.right")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.tertiary)
            }
            .pokerCard(padding: 18)
        }
        .buttonStyle(.plain)
    }

    // MARK: - Tools

    private var toolsSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("实用工具")
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(.secondary)
                .padding(.horizontal, 2)

            LazyVGrid(columns: columns, spacing: 12) {
                ForEach(toolItems) { item in
                    NavigationLink {
                        if item.id == "equity" {
                            EquityCalculatorView()
                        } else if item.id == "call_fold" {
                            CallFoldView()
                        } else if item.id == "timer" {
                            CountdownTimerView()
                        } else if item.id == "quick_math" {
                            QuickMathView()
                        } else {
                            FeaturePlaceholderView(
                                title: item.title,
                                subtitle: item.subtitle,
                                systemImage: item.systemImage,
                                tint: item.tint
                            )
                        }
                    } label: {
                        VStack(spacing: 12) {
                            ZStack {
                                RoundedRectangle(cornerRadius: 14, style: .continuous)
                                    .fill(item.tint.opacity(0.14))
                                    .frame(width: 48, height: 48)

                                Image(systemName: item.systemImage)
                                    .font(.system(size: 22, weight: .semibold))
                                    .foregroundStyle(item.tint)
                            }

                            VStack(spacing: 3) {
                                Text(item.title)
                                    .font(.subheadline.weight(.semibold))
                                    .foregroundStyle(.primary)

                                Text(item.subtitle)
                                    .font(.caption2)
                                    .foregroundStyle(.secondary)
                                    .lineLimit(1)
                            }
                        }
                        .frame(maxWidth: .infinity)
                        .pokerCard(padding: 18)
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }
}
