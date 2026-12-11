import Foundation

struct SettlementPlayerRecord: Identifiable, Hashable, Sendable {
    let id: UUID
    let name: String
    let buyIn: Double
    let cashOut: Double
    let adjustment: Double
    let isMe: Bool
    let orderIndex: Int

    init(
        id: UUID = UUID(),
        name: String,
        buyIn: Double,
        cashOut: Double,
        adjustment: Double = 0,
        isMe: Bool = false,
        orderIndex: Int = 0
    ) {
        self.id = id
        self.name = name
        self.buyIn = buyIn
        self.cashOut = cashOut
        self.adjustment = adjustment
        self.isMe = isMe
        self.orderIndex = orderIndex
    }

    var rawNet: Double {
        cashOut - buyIn
    }

    var finalNet: Double {
        rawNet + adjustment
    }

    var hasAdjustment: Bool {
        abs(adjustment) > 0.0001
    }
}

enum SettlementDiscrepancyState: Equatable, Sendable {
    case balanced
    /// Total buy-in < total cash-out (bank is short by `amount`, winners share the deficit)
    case shortage(amount: Double)
    /// Total buy-in > total cash-out (bank has extra `amount`, losers share the surplus)
    case surplus(amount: Double)
}

struct SettlementSummary: Equatable, Sendable {
    let playerCount: Int
    let totalBuyIn: Double
    let totalCashOut: Double
    /// totalBuyIn - totalCashOut (< 0 means shortage / 钱少了, > 0 means surplus / 钱多了)
    let rawCashBalance: Double
    /// Sum of all players' finalNet (0 means completely settled)
    let finalNetSum: Double
    let hasAdjustments: Bool
    let discrepancyState: SettlementDiscrepancyState

    var isSettled: Bool {
        playerCount > 0 && abs(finalNetSum) < 0.005
    }

    var isRawBalanced: Bool {
        abs(rawCashBalance) < 0.005
    }
}

struct BalanceAllocationItem: Identifiable, Equatable, Sendable {
    var id: UUID { playerID }
    let playerID: UUID
    let name: String
    let rawNet: Double
    let shareRatio: Double
    let adjustment: Double
    let finalNet: Double
}

struct BalanceProposal: Equatable, Sendable {
    let state: SettlementDiscrepancyState
    let discrepancyAmount: Double
    let allocations: [BalanceAllocationItem]
    let totalRawNetBefore: Double
    let totalFinalNetAfter: Double

    var adjustmentByPlayerID: [UUID: Double] {
        Dictionary(uniqueKeysWithValues: allocations.map { ($0.playerID, $0.adjustment) })
    }
}

enum BalanceProposalError: Error, Equatable, LocalizedError, Sendable {
    case emptyPlayers
    case alreadyBalanced
    case noEligibleWinners
    case noEligibleLosers

    var errorDescription: String? {
        switch self {
        case .emptyPlayers:
            return "当前大富翁对局还没有玩家记录。"
        case .alreadyBalanced:
            return "当前银行台账已经对齐，无需配平。"
        case .noEligibleWinners:
            return "当前存在银行缺口，但本场没有正收益（净资产 > 0）玩家，无法按比例分摊，请先核对各位玩家的起始与终盘资产。"
        case .noEligibleLosers:
            return "当前存在银行盈余，但本场没有负收益（净资产 < 0）玩家，无法按比例分配，请先核对各位玩家的起始与终盘资产。"
        }
    }
}

struct TransferInstruction: Identifiable, Equatable, Sendable {
    let id = UUID()
    let fromName: String
    let toName: String
    let amount: Double

    static func == (lhs: TransferInstruction, rhs: TransferInstruction) -> Bool {
        lhs.fromName == rhs.fromName && lhs.toName == rhs.toName && abs(lhs.amount - rhs.amount) < 0.005
    }
}
