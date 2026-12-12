import SwiftUI

private enum EquitySlot: Int, CaseIterable, Hashable {
    case p1First = 0
    case p1Second = 1
    case p2First = 2
    case p2Second = 3
    case flop1 = 4
    case flop2 = 5
    case flop3 = 6
    case turn = 7
    case river = 8

    var displayName: String {
        switch self {
        case .p1First: return "P1 手牌 1"
        case .p1Second: return "P1 手牌 2"
        case .p2First: return "P2 手牌 1"
        case .p2Second: return "P2 手牌 2"
        case .flop1: return "翻牌 1"
        case .flop2: return "翻牌 2"
        case .flop3: return "翻牌 3"
        case .turn: return "转牌"
        case .river: return "河牌"
        }
    }

    var isP1: Bool { self == .p1First || self == .p1Second }
    var isP2: Bool { self == .p2First || self == .p2Second }
}

struct EquityCalculatorView: View {
    @Environment(\.colorScheme) private var colorScheme

    @State private var slots: [PlayingCard?] = Array(repeating: nil, count: EquitySlot.allCases.count)
    @State private var activeSlot: EquitySlot = .p1First
    @State private var result: HoldemEquityResult? = nil
    @State private var isCalculating: Bool = false

    private var usedCardIDs: Set<Int> {
        Set(slots.compactMap { $0?.id })
    }

    private var p1Cards: [PlayingCard] {
        [slots[EquitySlot.p1First.rawValue], slots[EquitySlot.p1Second.rawValue]].compactMap { $0 }
    }

    private var p2Cards: [PlayingCard] {
        [slots[EquitySlot.p2First.rawValue], slots[EquitySlot.p2Second.rawValue]].compactMap { $0 }
    }

    private var boardCards: [PlayingCard] {
        (EquitySlot.flop1.rawValue...EquitySlot.river.rawValue).compactMap { slots[$0] }
    }

    private var hasAnyCard: Bool {
        slots.contains { $0 != nil }
    }

    private var calculationKey: String {
        slots.map { $0.map { String($0.id) } ?? "_" }.joined(separator: ",")
    }

    var body: some View {
        VStack(spacing: 0) {
            ScrollView {
                VStack(spacing: 14) {
                    playersSection
                    communityCardsSection
                }
                .padding(.horizontal, 14)
                .padding(.top, 12)
                .padding(.bottom, 12)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)

            cardPickerKeyboard
        }
        .background(PokerTheme.groupedBackground)
        .navigationTitle("胜率计算")
        #if os(iOS)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar(.visible, for: .navigationBar)
        #endif
        .task(id: calculationKey) {
            let p1 = p1Cards
            let p2 = p2Cards
            let board = boardCards

            guard p1.count == 2, p2.count == 2 else {
                result = nil
                isCalculating = false
                return
            }

            isCalculating = true
            let computed = await Task.detached(priority: .userInitiated) {
                HoldemEquityEngine.calculate(p1: p1, p2: p2, board: board)
            }.value

            guard !Task.isCancelled else { return }
            result = computed
            isCalculating = false
        }
    }

    // MARK: - Top Section: P1 & P2 Cards

    private var playersSection: some View {
        HStack(spacing: 12) {
            playerCard(
                title: "P1",
                firstSlot: .p1First,
                secondSlot: .p1Second,
                isFocused: activeSlot.isP1,
                equity: result?.p1Equity,
                winRate: result?.p1WinRate,
                tieRate: result?.tieRate,
                opponentEquity: result?.p2Equity
            )

            playerCard(
                title: "P2",
                firstSlot: .p2First,
                secondSlot: .p2Second,
                isFocused: activeSlot.isP2,
                equity: result?.p2Equity,
                winRate: result?.p2WinRate,
                tieRate: result?.tieRate,
                opponentEquity: result?.p1Equity
            )
        }
    }

    private func playerCard(
        title: String,
        firstSlot: EquitySlot,
        secondSlot: EquitySlot,
        isFocused: Bool,
        equity: Double?,
        winRate: Double?,
        tieRate: Double?,
        opponentEquity: Double?
    ) -> some View {
        let equityColor = equityHighlightColor(equity: equity, opponentEquity: opponentEquity)

        return VStack(spacing: 10) {
            HStack(spacing: 6) {
                Text(title)
                    .font(.subheadline.weight(.bold))
                    .foregroundStyle(isFocused ? Color.accentColor : .primary)

                if let equity, let opponentEquity, equity - opponentEquity > 0.0005 {
                    Text("领先")
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundStyle(.green)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .background(
                            Capsule(style: .continuous)
                                .fill(Color.green.opacity(0.14))
                        )
                }
            }

            HStack(spacing: 8) {
                slotCardButton(for: firstSlot, height: 74)
                slotCardButton(for: secondSlot, height: 74)
            }

            VStack(spacing: 3) {
                Text(formattedPercent(equity))
                    .font(.system(.title2, design: .rounded, weight: .bold))
                    .monospacedDigit()
                    .foregroundStyle(equityColor)

                HStack(spacing: 8) {
                    Text("赢: \(formattedPercent(winRate))")
                    Text("平: \(formattedPercent(tieRate))")
                }
                .font(.caption2.weight(.medium))
                .monospacedDigit()
                .foregroundStyle(.secondary)
                .lineLimit(1)
                .minimumScaleFactor(0.85)
            }
        }
        .frame(maxWidth: .infinity)
        .pokerCard(padding: 12)
        .overlay(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .strokeBorder(isFocused ? Color.accentColor.opacity(0.55) : Color.clear, lineWidth: 1.5)
        )
    }

    // MARK: - Middle Section: 5 Community Cards

    private var communityCardsSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("公共牌")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.secondary)

                Spacer()

                if let result {
                    Text(result.isExact ? "精确计算（\(result.samples) 局）" : "蒙特卡洛模拟（\(result.samples) 次）")
                        .font(.caption2.weight(.medium))
                        .monospacedDigit()
                        .foregroundStyle(.secondary)
                } else {
                    Text("选满 P1、P2 手牌自动计算")
                        .font(.caption2)
                        .foregroundStyle(.tertiary)
                }
            }

            HStack(spacing: 6) {
                communitySlotColumn(slot: .flop1, label: " ")
                communitySlotColumn(slot: .flop2, label: "翻牌")
                communitySlotColumn(slot: .flop3, label: " ")
                communitySlotColumn(slot: .turn, label: "转牌")
                communitySlotColumn(slot: .river, label: "河牌")
            }
        }
        .pokerCard(padding: 12)
    }

    private func communitySlotColumn(slot: EquitySlot, label: String) -> some View {
        VStack(spacing: 6) {
            slotCardButton(for: slot, height: 72)
            Text(label)
                .font(.caption2)
                .foregroundStyle(.secondary)
                .lineLimit(1)
        }
        .frame(maxWidth: .infinity)
    }

    private func slotCardButton(for slot: EquitySlot, height: CGFloat) -> some View {
        let card = slots[slot.rawValue]
        let isSelected = activeSlot == slot

        return Button {
            PokerTheme.hapticSelection()
            activeSlot = slot
        } label: {
            ZStack {
                if let card {
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .fill(filledCardBackground)
                        .shadow(color: Color.black.opacity(colorScheme == .dark ? 0.25 : 0.08), radius: 3, x: 0, y: 1)

                    VStack(spacing: 2) {
                        Text(card.rank.shortLabel)
                            .font(.system(size: 18, weight: .bold, design: .rounded))
                            .monospacedDigit()
                        Text(card.suit.symbol)
                            .font(.system(size: 17))
                    }
                    .foregroundStyle(suitColor(card.suit))
                } else {
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .fill(PokerTheme.tertiaryBackground.opacity(0.65))

                    Image(systemName: "plus")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(isSelected ? Color.accentColor : Color.secondary.opacity(0.45))
                }
            }
            .frame(maxWidth: .infinity)
            .frame(height: height)
            .overlay(
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .strokeBorder(
                        isSelected ? Color.accentColor : Color.secondary.opacity(card == nil ? 0.25 : 0.16),
                        lineWidth: isSelected ? 2 : 1
                    )
            )
        }
        .buttonStyle(.plain)
        .accessibilityLabel(card.map { "\(slot.displayName) \($0.suit.symbol)\($0.rank.shortLabel)" } ?? "\(slot.displayName) 空")
    }

    // MARK: - Bottom Section: Always-Visible 52-Card Keyboard

    private var cardPickerKeyboard: some View {
        VStack(spacing: 8) {
            Divider()

            HStack(spacing: 10) {
                HStack(spacing: 6) {
                    Circle()
                        .fill(Color.accentColor)
                        .frame(width: 7, height: 7)
                    Text("当前：\(activeSlot.displayName)")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.primary)

                    if isCalculating {
                        ProgressView()
                            .controlSize(.mini)
                    }
                }

                Spacer()

                Button {
                    PokerTheme.hapticSelection()
                    deleteCard()
                } label: {
                    Label("删除", systemImage: "delete.left")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(hasAnyCard ? Color.red : Color.secondary)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 6)
                        .background(
                            Capsule(style: .continuous)
                                .fill(hasAnyCard ? Color.red.opacity(0.12) : PokerTheme.tertiaryBackground)
                        )
                }
                .buttonStyle(.plain)
                .disabled(!hasAnyCard)

                Button {
                    PokerTheme.hapticImpact()
                    resetAll()
                } label: {
                    Label("重置", systemImage: "arrow.counterclockwise")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(hasAnyCard ? Color.primary : Color.secondary)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 6)
                        .background(
                            Capsule(style: .continuous)
                                .fill(PokerTheme.tertiaryBackground)
                        )
                }
                .buttonStyle(.plain)
                .disabled(!hasAnyCard)
            }
            .padding(.horizontal, 12)

            VStack(spacing: 5) {
                ForEach(CardSuit.allCases) { suit in
                    HStack(spacing: 3) {
                        ForEach(CardRank.descendingCases) { rank in
                            let card = PlayingCard(rank: rank, suit: suit)
                            let isUsed = usedCardIDs.contains(card.id)
                            keyboardCardKey(card: card, isUsed: isUsed)
                        }
                    }
                }
            }
            .padding(.horizontal, 6)
            .padding(.bottom, 10)
        }
        .background(PokerTheme.cardBackground)
    }

    private func keyboardCardKey(card: PlayingCard, isUsed: Bool) -> some View {
        Button {
            PokerTheme.hapticSelection()
            selectCard(card)
        } label: {
            VStack(spacing: 1) {
                Text(card.rank.shortLabel)
                    .font(.system(size: 13, weight: .bold, design: .rounded))
                    .minimumScaleFactor(0.7)
                    .lineLimit(1)
                Text(card.suit.symbol)
                    .font(.system(size: 11))
            }
            .foregroundStyle(suitColor(card.suit))
            .frame(maxWidth: .infinity)
            .frame(height: 44)
            .background(
                RoundedRectangle(cornerRadius: 6, style: .continuous)
                    .fill(keycapBackground)
                    .overlay(
                        RoundedRectangle(cornerRadius: 6, style: .continuous)
                            .strokeBorder(Color.secondary.opacity(0.18), lineWidth: 0.6)
                    )
            )
            .opacity(isUsed ? 0.2 : 1.0)
        }
        .buttonStyle(.plain)
        .disabled(isUsed)
    }

    // MARK: - Slot State Actions

    private func selectCard(_ card: PlayingCard) {
        guard !usedCardIDs.contains(card.id) else { return }
        slots[activeSlot.rawValue] = card
        advanceToNextEmptySlot(after: activeSlot)
    }

    private func advanceToNextEmptySlot(after current: EquitySlot) {
        let all = EquitySlot.allCases
        let start = current.rawValue + 1

        if start < all.count {
            for idx in start..<all.count where slots[idx] == nil {
                activeSlot = all[idx]
                return
            }
        }
        for idx in 0..<current.rawValue where slots[idx] == nil {
            activeSlot = all[idx]
            return
        }
    }

    private func deleteCard() {
        if slots[activeSlot.rawValue] != nil {
            slots[activeSlot.rawValue] = nil
            return
        }

        let all = EquitySlot.allCases
        for idx in stride(from: activeSlot.rawValue - 1, through: 0, by: -1) {
            if slots[idx] != nil {
                slots[idx] = nil
                activeSlot = all[idx]
                return
            }
        }
        for idx in stride(from: all.count - 1, through: activeSlot.rawValue, by: -1) {
            if slots[idx] != nil {
                slots[idx] = nil
                activeSlot = all[idx]
                return
            }
        }
    }

    private func resetAll() {
        slots = Array(repeating: nil, count: EquitySlot.allCases.count)
        activeSlot = .p1First
        result = nil
        isCalculating = false
    }

    // MARK: - Adaptive Styling Helpers

    private var filledCardBackground: Color {
        colorScheme == .dark ? Color(white: 0.16) : .white
    }

    private var keycapBackground: Color {
        colorScheme == .dark ? Color(white: 0.18) : .white
    }

    private func suitColor(_ suit: CardSuit) -> Color {
        switch suit {
        case .spades:
            return colorScheme == .dark ? .white : Color(red: 0.12, green: 0.13, blue: 0.16)
        case .hearts:
            return Color(red: 0.88, green: 0.18, blue: 0.22)
        case .clubs:
            return Color(red: 0.11, green: 0.65, blue: 0.34)
        case .diamonds:
            return Color(red: 0.13, green: 0.48, blue: 0.90)
        }
    }

    private func equityHighlightColor(equity: Double?, opponentEquity: Double?) -> Color {
        guard let equity, let opponentEquity else { return .secondary }
        if equity - opponentEquity > 0.0005 {
            return .green
        } else if opponentEquity - equity > 0.0005 {
            return .primary
        } else {
            return .orange
        }
    }

    private func formattedPercent(_ value: Double?) -> String {
        guard let value else { return "--%" }
        return String(format: "%.1f%%", value * 100)
    }
}

#Preview {
    NavigationStack {
        EquityCalculatorView()
    }
}
