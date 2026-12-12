import SwiftUI

private struct HomeToolItem: Identifiable {
    let id: String
    let title: String
    let subtitle: String
    let systemImage: String
    let tint: Color
}

struct HomeView: View {
    let sessionCount: Int
    let onStartSessionTap: () -> Void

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

    // MARK: - PokerMate-Style Showcase Banner

    private var showcaseBanner: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 20, style: .continuous)
                .fill(
                    LinearGradient(
                        colors: [
                            Color(red: 0.07, green: 0.09, blue: 0.14),
                            Color(red: 0.10, green: 0.15, blue: 0.22)
                        ],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                )

            // Subtle emerald glow behind decorative cards
            Circle()
                .fill(
                    RadialGradient(
                        colors: [
                            Color(red: 0.14, green: 0.78, blue: 0.56).opacity(0.28),
                            Color.clear
                        ],
                        center: .center,
                        startRadius: 4,
                        endRadius: 96
                    )
                )
                .frame(width: 192, height: 192)
                .offset(x: 118, y: -14)

            HStack(alignment: .center, spacing: 12) {
                VStack(alignment: .leading, spacing: 8) {
                    HStack(spacing: 6) {
                        Circle()
                            .fill(Color(red: 0.20, green: 0.84, blue: 0.58))
                            .frame(width: 6, height: 6)
                        Text("POKER COMPANION")
                            .font(.system(size: 10, weight: .bold, design: .rounded))
                            .tracking(1.1)
                            .foregroundStyle(Color.white.opacity(0.68))
                    }

                    VStack(alignment: .leading, spacing: 3) {
                        Text("德州记")
                            .font(.system(size: 24, weight: .bold, design: .rounded))
                            .foregroundStyle(.white)

                        Text("对局记录 · 多人结算 · 牌桌决策")
                            .font(.caption)
                            .foregroundStyle(Color.white.opacity(0.72))
                            .lineLimit(1)
                    }

                    HStack(spacing: 6) {
                        Image(systemName: "chart.bar.fill")
                            .font(.system(size: 10, weight: .semibold))
                            .foregroundStyle(Color(red: 0.24, green: 0.86, blue: 0.60))

                        Text(sessionCount > 0 ? "已累计记录 \(sessionCount) 场对局" : "随时记录你的下一场对局")
                            .font(.system(size: 11, weight: .semibold, design: .rounded))
                            .monospacedDigit()
                            .foregroundStyle(Color.white.opacity(0.88))
                    }
                    .padding(.horizontal, 10)
                    .padding(.vertical, 5)
                    .background(
                        Capsule(style: .continuous)
                            .fill(Color.white.opacity(0.10))
                    )
                }

                Spacer(minLength: 4)

                showcaseCardsVisual
            }
            .padding(.horizontal, 18)
            .padding(.vertical, 16)
        }
        .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 20, style: .continuous)
                .strokeBorder(Color.white.opacity(0.10), lineWidth: 0.8)
        )
        .shadow(color: Color.black.opacity(0.16), radius: 12, x: 0, y: 6)
    }

    private var showcaseCardsVisual: some View {
        ZStack {
            miniShowcaseCard(
                rank: "K",
                suit: "♥",
                suitColor: Color(red: 0.90, green: 0.25, blue: 0.28),
                background: Color(red: 0.96, green: 0.97, blue: 0.99)
            )
            .rotationEffect(.degrees(-10))
            .offset(x: -14, y: 4)

            miniShowcaseCard(
                rank: "A",
                suit: "♠",
                suitColor: Color(red: 0.11, green: 0.13, blue: 0.18),
                background: Color.white
            )
            .rotationEffect(.degrees(7))
            .offset(x: 12, y: -3)
        }
        .frame(width: 84, height: 84)
        .accessibilityHidden(true)
    }

    private func miniShowcaseCard(
        rank: String,
        suit: String,
        suitColor: Color,
        background: Color
    ) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(rank)
                .font(.system(size: 14, weight: .bold, design: .rounded))
                .foregroundStyle(suitColor)
            Text(suit)
                .font(.system(size: 11, weight: .bold))
                .foregroundStyle(suitColor)
                .offset(y: -2)

            Spacer(minLength: 0)

            HStack {
                Spacer(minLength: 0)
                Text(suit)
                    .font(.system(size: 20, weight: .semibold))
                    .foregroundStyle(suitColor.opacity(0.9))
            }
        }
        .padding(.horizontal, 6)
        .padding(.vertical, 5)
        .frame(width: 48, height: 68)
        .background(
            RoundedRectangle(cornerRadius: 9, style: .continuous)
                .fill(background)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 9, style: .continuous)
                .strokeBorder(Color.black.opacity(0.08), lineWidth: 0.6)
        )
        .shadow(color: Color.black.opacity(0.28), radius: 6, x: 0, y: 4)
    }

    // MARK: - Start Game

    private var startGameCard: some View {
        Button {
            PokerTheme.hapticImpact()
            onStartSessionTap()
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

                    Text("快速记录个人对局与积分变动")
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
