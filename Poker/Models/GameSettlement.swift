import Foundation
import SwiftData

@Model
final class GameSettlement {
    var id: UUID
    var date: Date
    var createdAt: Date
    var location: String
    var blinds: String
    var defaultBuyIn: Double
    var chipScaleDivisor: Double = 1.0
    var durationHours: Double
    var notes: String
    var syncedSessionID: UUID?

    @Relationship(deleteRule: .cascade, inverse: \SettlementPlayer.settlement)
    var players: [SettlementPlayer] = []

    init(
        id: UUID = UUID(),
        date: Date = Date(),
        createdAt: Date = Date(),
        location: String = "",
        blinds: String = "2/4",
        defaultBuyIn: Double = 400,
        chipScaleDivisor: Double = 1.0,
        durationHours: Double = 4,
        notes: String = "",
        syncedSessionID: UUID? = nil
    ) {
        self.id = id
        self.date = date
        self.createdAt = createdAt
        self.location = location
        self.blinds = blinds
        self.defaultBuyIn = defaultBuyIn
        self.chipScaleDivisor = chipScaleDivisor > 0 ? chipScaleDivisor : 1.0
        self.durationHours = durationHours
        self.notes = notes
        self.syncedSessionID = syncedSessionID
    }

    var effectiveScaleDivisor: Double {
        chipScaleDivisor > 0 ? chipScaleDivisor : 1.0
    }

    var hasChipScaling: Bool {
        abs(effectiveScaleDivisor - 1.0) > 0.0001
    }

    var chipScaleLabel: String {
        let divisor = effectiveScaleDivisor
        if abs(divisor - 1.0) < 0.0001 {
            return "1"
        }
        return "1/\(PokerFormatters.plainCurrency(divisor))"
    }

    var displayTitle: String {
        let trimmed = location.trimmingCharacters(in: .whitespacesAndNewlines)
        let dateText = PokerFormatters.fullDate(date)
        return trimmed.isEmpty ? dateText : "\(dateText) · \(trimmed)"
    }

    var sortedPlayers: [SettlementPlayer] {
        players.sorted {
            if $0.orderIndex != $1.orderIndex { return $0.orderIndex < $1.orderIndex }
            return $0.name < $1.name
        }
    }

    var playerRecords: [SettlementPlayerRecord] {
        let divisor = effectiveScaleDivisor
        return sortedPlayers.map { $0.scaledRecord(divisor: divisor) }
    }

    func clearAdjustments() {
        for player in players {
            player.adjustment = 0
        }
    }
}

@Model
final class SettlementPlayer {
    var id: UUID
    var name: String
    var buyIn: Double
    var cashOut: Double
    var adjustment: Double
    var isMe: Bool
    var orderIndex: Int
    var settlement: GameSettlement?

    init(
        id: UUID = UUID(),
        name: String,
        buyIn: Double = 0,
        cashOut: Double = 0,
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

    var record: SettlementPlayerRecord {
        scaledRecord(divisor: 1.0)
    }

    func scaledRecord(divisor: Double) -> SettlementPlayerRecord {
        let safeDivisor = divisor > 0 ? divisor : 1.0
        return SettlementPlayerRecord(
            id: id,
            name: name,
            buyIn: buyIn / safeDivisor,
            cashOut: cashOut / safeDivisor,
            adjustment: adjustment / safeDivisor,
            isMe: isMe,
            orderIndex: orderIndex
        )
    }
}
