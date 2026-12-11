import Foundation

func assertEqual<T: Equatable>(
    _ actual: T,
    _ expected: T,
    _ message: String = "",
    file: String = #file,
    line: Int = #line
) {
    if actual != expected {
        fputs("FAIL [\(file):\(line)] \(message) — expected \(expected), got \(actual)\n", stderr)
        exit(1)
    }
}

func assertApprox(
    _ actual: Double,
    _ expected: Double,
    tolerance: Double = 0.06,
    _ message: String = "",
    file: String = #file,
    line: Int = #line
) {
    if abs(actual - expected) > tolerance {
        fputs("FAIL [\(file):\(line)] \(message) — expected \(expected)±\(tolerance), got \(actual)\n", stderr)
        exit(1)
    }
}

func loadSeedFromJSON() -> (SessionsPayloadDTO, [SessionRecord]) {
    let url = URL(fileURLWithPath: "Poker/Resources/initial_sessions.json")
    do {
        let data = try Data(contentsOf: url)
        let payload = try InitialSeedData.decodePayload(from: data)
        let records = try InitialSeedData.decodeRecords(from: data)
        return (payload, records)
    } catch {
        fputs("FAIL: Could not load/decode Poker/Resources/initial_sessions.json: \(error)\n", stderr)
        exit(1)
    }
}

func runTask1Tests(payload: SessionsPayloadDTO, seed: [SessionRecord]) {
    assertEqual(payload.schemaVersion, 1, "JSON schema_version should be 1")
    assertEqual(payload.currency, "CNY", "JSON currency should be CNY")
    assertEqual(payload.sessions.count, 28, "JSON sessions count should be 28")
    assertEqual(seed.count, 28, "Initial seed should have 28 sessions")
    assertEqual(seed[0].id.uuidString, "00000000-0000-4000-8000-000000000001", "Deterministic UUID preserved")
    assertEqual(seed[7].location, "K.NI家", "First 2026-08-22 session should be K.NI家")
    assertEqual(seed[8].location, "醒醒家", "Second 2026-08-22 session should be 醒醒家")
    assertEqual(SessionRecord.parseBigBlind(from: "2/4"), 4.0, "Parse 2/4 BB")
    assertEqual(SessionRecord.parseBigBlind(from: "1/2/5"), 5.0, "Parse 1/2/5 BB")
    assertEqual(SessionRecord.parseBigBlind(from: "自由局"), nil, "Invalid blinds returns nil")

    let sorted = seed.reversed().sorted(by: SessionRecord.chronologicalComparator)
    assertEqual(sorted[7].location, "K.NI家", "Stable same-day chronological sort #1")
    assertEqual(sorted[8].location, "醒醒家", "Stable same-day chronological sort #2")
}

func runTask2Tests(seed: [SessionRecord]) {
    // 1. Exact Lark Sheet 统计概览 verification
    let m = PokerAnalyticsEngine.overviewMetrics(for: seed)
    assertEqual(m.totalSessions, 28, "Total sessions")
    assertApprox(m.totalProfit, 12174, "Total profit")
    assertApprox(m.totalHours, 112, "Total hours")
    assertApprox(m.hourlyRate, 108.7, "Hourly rate")
    assertApprox(m.averageProfitPerSession, 434.8, "Avg profit per session")
    assertEqual(m.winningSessions, 19, "Winning sessions")
    assertEqual(m.losingSessions, 8, "Losing sessions")
    assertEqual(m.breakevenSessions, 1, "Breakeven sessions")
    assertApprox(m.winRate, 0.6786, tolerance: 0.001, "Win rate")
    assertEqual(m.maxWin, 4550, "Max win")
    assertEqual(m.maxLoss, -4000, "Max loss")
    assertApprox(m.averageWin ?? 0, 1478.4, "Avg win")
    assertApprox(m.averageLoss ?? 0, -1989.5, "Avg loss")
    assertApprox(m.maxDrawdown, 9200, "Max drawdown (+520 -> -8680)")
    assertEqual(m.longestWinStreak, 10, "Longest win streak (2026-10-12 to 2026-11-20 = 10 wins)")
    assertEqual(m.currentStreakOutcome, .breakeven, "Current streak outcome")
    assertEqual(m.currentStreakCount, 1, "Current streak count")

    // 2. Cumulative series verification
    let series = PokerAnalyticsEngine.cumulativeSeries(for: seed)
    assertEqual(series.count, 28, "Cumulative series length")
    assertApprox(series[4].cumulativeProfit, -8680, "Trough on 2026-07-25")
    assertApprox(series[11].cumulativeProfit, 729, "First return to profit on 2026-09-13")
    assertApprox(series.last?.cumulativeProfit ?? 0, 12174, "Final cumulative profit")

    // 3. Monthly summaries verification
    let monthly = PokerAnalyticsEngine.monthlySummaries(for: seed, ascending: true)
    assertEqual(monthly.count, 7, "7 months from 2026-06 to 2026-12")
    assertEqual(monthly[0].monthKey, "2026-06", "First month")
    assertApprox(monthly[0].totalProfit, -480, "2026-06 profit")
    assertApprox(monthly[1].totalProfit, -8200, "2026-07 profit")
    assertApprox(monthly[2].totalProfit, 4859, "2026-08 profit")
    assertApprox(monthly[3].totalProfit, 3530, "2026-09 profit")
    assertApprox(monthly[4].totalProfit, 6695, "2026-10 profit")
    assertEqual(monthly[5].sessionCount, 8, "2026-11 sessions")
    assertApprox(monthly[5].totalProfit, 4250, "2026-11 profit")
    assertApprox(monthly[6].totalProfit, 1520, "2026-12 profit")

    // 4. Location & Blinds breakdowns
    let locations = PokerAnalyticsEngine.locationSummaries(for: seed)
    assertEqual(locations.first?.location, "醒醒家", "Most profitable location")
    let blinds = PokerAnalyticsEngine.blindsSummaries(for: seed)
    assertEqual(blinds.count, 1, "Single blind level in seed")
    assertApprox(blinds[0].bbPerHour ?? 0, 27.17, tolerance: 0.1, "BB/h for 2/4")

    // 5. Edge cases
    let emptyMetrics = PokerAnalyticsEngine.overviewMetrics(for: [])
    assertEqual(emptyMetrics, .empty, "Empty metrics safe")

    let winOnly = [
        SessionRecord(date: Date(), blinds: "5/10", durationHours: 3.5, netProfit: 1400, buyIn: 2000, cashOut: 3400, location: "Club", notes: "AA, KK \"big pot\"")
    ]
    let winMetrics = PokerAnalyticsEngine.overviewMetrics(for: winOnly)
    assertEqual(winMetrics.maxLoss, nil, "No losses -> maxLoss nil")
    assertEqual(winMetrics.averageLoss, nil, "No losses -> averageLoss nil")
    assertEqual(winMetrics.profitLossRatio, nil, "No losses -> ratio nil")
    assertApprox(winOnly[0].roi ?? 0, 0.70, tolerance: 0.001, "ROI calculation")

    // 6. Formatters
    assertEqual(PokerFormatters.signedCurrency(12174), "+12,174", "Signed positive currency")
    assertEqual(PokerFormatters.signedCurrency(-1000), "-1,000", "Signed negative currency")
    assertEqual(PokerFormatters.signedCurrency(0), "0", "Zero currency")
    assertEqual(PokerFormatters.signedHourly(108.696), "+108.7/h", "Signed hourly")
    assertEqual(PokerFormatters.winRate(19.0 / 28.0), "67.9%", "Win rate format")
    assertEqual(PokerFormatters.hours(4), "4h", "Integer hours")
    assertEqual(PokerFormatters.hours(3.5), "3.5h", "Decimal hours")

    // 7. CSV Exporter
    let csv = CSVExporter.generateCSV(from: winOnly)
    assertEqual(csv.hasPrefix("\u{FEFF}日期,月份,棋盘倍率"), true, "UTF-8 BOM and headers")
    assertEqual(csv.contains("\"AA, KK \"\"big pot\"\"\""), true, "CSV escaping commas and quotes")
}

@main
struct PokerLogicTestsMain {
    static func main() {
        let (payload, seed) = loadSeedFromJSON()
        runTask1Tests(payload: payload, seed: seed)
        runTask2Tests(seed: seed)
        print("All JSON + analytics logic tests passed!")
    }
}
