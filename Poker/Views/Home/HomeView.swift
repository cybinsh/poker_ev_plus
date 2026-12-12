import SwiftUI

private struct HomeToolItem: Identifiable {
    let id: String
    let title: String
    let subtitle: String
    let systemImage: String
    let tint: Color
}

struct HomeView: View {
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
                VStack(alignment: .leading, spacing: 20) {
                    startGameCard
                    toolsSection
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 14)
            }
            .background(PokerTheme.groupedBackground)
            #if os(iOS)
            .toolbar(.hidden, for: .navigationBar)
            #endif
        }
    }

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
