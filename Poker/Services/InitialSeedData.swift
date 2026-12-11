import Foundation

enum InitialSeedData {
    static let hasSeededKey = "poker.hasSeededInitialSessions"

    private struct RawRow {
        let dateString: String
        let blinds: String
        let durationHours: Double
        let netProfit: Double
        let location: String
        let notes: String
    }

    private static let rawRows: [RawRow] = [
        RawRow(dateString: "2026-06-06", blinds: "2/4", durationHours: 4, netProfit: 520, location: "其他", notes: ""),
        RawRow(dateString: "2026-06-07", blinds: "2/4", durationHours: 4, netProfit: -1000, location: "K.NI家", notes: ""),
        RawRow(dateString: "2026-07-02", blinds: "2/4", durationHours: 4, netProfit: -600, location: "阿猫家", notes: ""),
        RawRow(dateString: "2026-07-11", blinds: "2/4", durationHours: 4, netProfit: -3600, location: "醒醒家", notes: ""),
        RawRow(dateString: "2026-07-25", blinds: "2/4", durationHours: 4, netProfit: -4000, location: "醒醒家", notes: ""),
        RawRow(dateString: "2026-08-01", blinds: "2/4", durationHours: 4, netProfit: 380, location: "醒醒家", notes: ""),
        RawRow(dateString: "2026-08-09", blinds: "2/4", durationHours: 4, netProfit: 700, location: "醒醒家", notes: ""),
        RawRow(dateString: "2026-08-22", blinds: "2/4", durationHours: 4, netProfit: -716, location: "K.NI家", notes: ""),
        RawRow(dateString: "2026-08-22", blinds: "2/4", durationHours: 4, netProfit: 410, location: "醒醒家", notes: ""),
        RawRow(dateString: "2026-08-29", blinds: "2/4", durationHours: 4, netProfit: 3590, location: "醒醒家", notes: ""),
        RawRow(dateString: "2026-08-30", blinds: "2/4", durationHours: 4, netProfit: 495, location: "其他", notes: ""),
        RawRow(dateString: "2026-09-13", blinds: "2/4", durationHours: 4, netProfit: 4550, location: "醒醒家", notes: ""),
        RawRow(dateString: "2026-09-19", blinds: "2/4", durationHours: 4, netProfit: -1220, location: "醒醒家", notes: ""),
        RawRow(dateString: "2026-09-21", blinds: "2/4", durationHours: 4, netProfit: 200, location: "其他", notes: ""),
        RawRow(dateString: "2026-10-08", blinds: "2/4", durationHours: 4, netProfit: -1770, location: "醒醒家", notes: ""),
        RawRow(dateString: "2026-10-12", blinds: "2/4", durationHours: 4, netProfit: 3810, location: "醒醒家", notes: ""),
        RawRow(dateString: "2026-10-17", blinds: "2/4", durationHours: 4, netProfit: 350, location: "醒醒家", notes: ""),
        RawRow(dateString: "2026-10-24", blinds: "2/4", durationHours: 4, netProfit: 4305, location: "醒醒家", notes: ""),
        RawRow(dateString: "2026-11-01", blinds: "2/4", durationHours: 4, netProfit: 970, location: "醒醒家", notes: ""),
        RawRow(dateString: "2026-11-02", blinds: "2/4", durationHours: 4, netProfit: 1000, location: "其他", notes: ""),
        RawRow(dateString: "2026-11-07", blinds: "2/4", durationHours: 4, netProfit: 740, location: "醒醒家", notes: ""),
        RawRow(dateString: "2026-11-08", blinds: "2/4", durationHours: 4, netProfit: 1420, location: "醒醒家", notes: ""),
        RawRow(dateString: "2026-11-12", blinds: "2/4", durationHours: 4, netProfit: 500, location: "其他", notes: ""),
        RawRow(dateString: "2026-11-14", blinds: "2/4", durationHours: 4, netProfit: 1450, location: "醒醒家", notes: ""),
        RawRow(dateString: "2026-11-20", blinds: "2/4", durationHours: 4, netProfit: 1180, location: "醒醒家", notes: ""),
        RawRow(dateString: "2026-11-27", blinds: "2/4", durationHours: 4, netProfit: -3010, location: "醒醒家", notes: ""),
        RawRow(dateString: "2026-12-06", blinds: "2/4", durationHours: 4, netProfit: 1520, location: "醒醒家", notes: ""),
        RawRow(dateString: "2026-12-11", blinds: "2/4", durationHours: 4, netProfit: 0, location: "醒醒家", notes: "")
    ]

    static var records: [SessionRecord] {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone.current
        let baseCreatedAt = Date(timeIntervalSince1970: 1_780_000_000)

        return rawRows.enumerated().map { index, row in
            let parts = row.dateString.split(separator: "-").compactMap { Int($0) }
            let components = DateComponents(
                year: parts[0],
                month: parts[1],
                day: parts[2],
                hour: 12
            )
            let date = calendar.date(from: components) ?? Date()
            return SessionRecord(
                date: date,
                createdAt: baseCreatedAt.addingTimeInterval(Double(index) * 60),
                blinds: row.blinds,
                durationHours: row.durationHours,
                netProfit: row.netProfit,
                buyIn: nil,
                cashOut: nil,
                location: row.location,
                notes: row.notes
            )
        }
    }
}
