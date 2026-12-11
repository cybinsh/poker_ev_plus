# Poker 德州扑克记账 App Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Build a complete Apple Finance-style SwiftUI + SwiftData + Swift Charts poker bankroll tracker (`Poker.xcodeproj`) pre-seeded with the 28 historical sessions from `Poker OKR 2026 H2`, supporting Overview, History, Analytics, dual-mode Add/Edit Session, Detail, and Settings.

**Architecture:** Separate pure domain logic (`SessionRecord`, `PokerAnalyticsEngine`, `InitialSeedData`, `PokerFormatters`, `CSVExporter`) from SwiftData persistence (`PokerSession`) and SwiftUI views. All derived statistics (cumulative series, monthly summaries, drawdown, streaks, location/blinds breakdowns) are computed deterministically from raw session records so edits and deletions never cause stale state.

**Tech Stack:** Swift 5 (Xcode 27.1, `SWIFT_DEFAULT_ACTOR_ISOLATION = MainActor`, `PBXFileSystemSynchronizedRootGroup`), SwiftUI, SwiftData, Swift Charts, iOS 27.0+ (with macOS compile compatibility).

## Global Constraints

- Design spec: `docs/superpowers/specs/2026-12-11-poker-tracker-design.md`
- Visual style: Modern Apple Finance aesthetic (adaptive light/dark semantic colors, `.fontDesign(.rounded)` + `.monospacedDigit()`).
- Profit/loss semantic colors: Default **红盈绿亏** (`.redUpGreenDown`), user-toggleable to **绿盈红亏** (`.greenUpRedDown`), breakeven (`0`) is neutral secondary gray.
- Navigation: 3 native Tabs — `概览`, `战绩`, `统计` — with global `+` quick-add entry.
- Entry modes: Dual mode in Add/Edit sheet — `直接填净盈亏` AND `买入 / 结账` (with `+加买` cumulative rebuy helper).
- Seed data: Exact 28 records from Lark `Poker OKR 2026 H2` (`+12,174` total profit, `112h`, `+108.7/h`, `67.9%` win rate, `19W/8L/1B`, max drawdown `9,200`), seeded once on first launch via `UserDefaults` flag `hasSeededInitialSessions`.
- Build verification: Must compile cleanly for iOS Simulator (`xcodebuild -project Poker.xcodeproj -scheme Poker -destination 'platform=iOS Simulator,id=BA29D47B-8E64-48A6-9D95-46CC13A4A41B' build`) with zero errors and zero Swift concurrency warnings.
- Do NOT overwrite the user's `DEVELOPMENT_TEAM` or `PRODUCT_BUNDLE_IDENTIFIER` changes in `Poker.xcodeproj/project.pbxproj`.

---

### Task 1: Core Domain Models, Value Types, Seed Data & Preferences

**Files:**
- Create: `Poker/Models/AnalyticsModels.swift`
- Create: `Poker/Models/PokerSession.swift`
- Create: `Poker/Models/AppPreferences.swift`
- Create: `Poker/Services/InitialSeedData.swift`
- Create: `Tests/PokerLogicTests.swift`

**Interfaces:**
- Produces:
  - `SessionOutcome` (`.win`, `.loss`, `.breakeven`)
  - `EntryMode` (`.directNet`, `.buyInCashOut`)
  - `ProfitColorScheme` (`.redUpGreenDown`, `.greenUpRedDown`)
  - `AnalyticsTimeRange` (`.all`, `.last3Months`, `.last6Months`, `.thisYear`)
  - `OverviewChartWindow` (`.all`, `.last3Months`, `.last10Sessions`)
  - `HistorySortOption` (`.dateDescending`, `.profitDescending`, `.profitAscending`)
  - `OutcomeFilter` (`.all`, `.win`, `.loss`, `.breakeven`)
  - `SessionRecord` (value type `Sendable`, `Identifiable`, `Hashable` with `outcome`, `hourlyRate`, `monthKey`, `bigBlind`, `bbPerHour`, `roi`, `chronologicalOrder`)
  - `OverviewMetrics`, `CumulativePoint`, `MonthlySummary`, `LocationSummary`, `BlindsSummary`
  - `@Model final class PokerSession` with `var record: SessionRecord`
  - `@Observable final class AppPreferences`
  - `InitialSeedData.records: [SessionRecord]` (28 exact sessions) and `InitialSeedData.seedIfNeeded(context:)` / `InitialSeedData.resetToInitialData(context:)`

- [ ] **Step 1: Create `Poker/Models/AnalyticsModels.swift`**

```swift
import Foundation

enum SessionOutcome: String, CaseIterable, Sendable, Hashable {
    case win
    case loss
    case breakeven

    var label: String {
        switch self {
        case .win: return "盈利"
        case .loss: return "亏损"
        case .breakeven: return "打平"
        }
    }
}

enum EntryMode: String, CaseIterable, Identifiable, Sendable {
    case directNet
    case buyInCashOut

    var id: String { rawValue }

    var title: String {
        switch self {
        case .directNet: return "直接填净盈亏"
        case .buyInCashOut: return "买入 / 结账"
        }
    }
}

enum ProfitColorScheme: String, CaseIterable, Identifiable, Sendable {
    case redUpGreenDown
    case greenUpRedDown

    var id: String { rawValue }

    var title: String {
        switch self {
        case .redUpGreenDown: return "红盈绿亏（国内习惯）"
        case .greenUpRedDown: return "绿盈红亏（国际习惯）"
        }
    }

    var shortTitle: String {
        switch self {
        case .redUpGreenDown: return "红盈绿亏"
        case .greenUpRedDown: return "绿盈红亏"
        }
    }
}

enum AnalyticsTimeRange: String, CaseIterable, Identifiable, Sendable {
    case all = "全部"
    case last3Months = "近3月"
    case last6Months = "近6月"
    case thisYear = "今年"

    var id: String { rawValue }
}

enum OverviewChartWindow: String, CaseIterable, Identifiable, Sendable {
    case all = "全部"
    case last3Months = "近3月"
    case last10Sessions = "近10场"

    var id: String { rawValue }
}

enum HistorySortOption: String, CaseIterable, Identifiable, Sendable {
    case dateDescending = "日期最新"
    case profitDescending = "盈利最高"
    case profitAscending = "亏损最多"

    var id: String { rawValue }
}

enum OutcomeFilter: String, CaseIterable, Identifiable, Sendable {
    case all = "全部"
    case win = "盈利"
    case loss = "亏损"
    case breakeven = "打平"

    var id: String { rawValue }

    func matches(_ outcome: SessionOutcome) -> Bool {
        switch self {
        case .all: return true
        case .win: return outcome == .win
        case .loss: return outcome == .loss
        case .breakeven: return outcome == .breakeven
        }
    }
}

struct SessionRecord: Identifiable, Hashable, Sendable {
    let id: UUID
    let date: Date
    let createdAt: Date
    let blinds: String
    let durationHours: Double
    let netProfit: Double
    let buyIn: Double?
    let cashOut: Double?
    let location: String
    let notes: String

    init(
        id: UUID = UUID(),
        date: Date,
        createdAt: Date = Date(),
        blinds: String,
        durationHours: Double,
        netProfit: Double,
        buyIn: Double? = nil,
        cashOut: Double? = nil,
        location: String,
        notes: String = ""
    ) {
        self.id = id
        self.date = date
        self.createdAt = createdAt
        self.blinds = blinds
        self.durationHours = durationHours
        self.netProfit = netProfit
        self.buyIn = buyIn
        self.cashOut = cashOut
        self.location = location
        self.notes = notes
    }

    var outcome: SessionOutcome {
        if netProfit > 0 { return .win }
        if netProfit < 0 { return .loss }
        return .breakeven
    }

    var hourlyRate: Double {
        guard durationHours > 0 else { return 0 }
        return netProfit / durationHours
    }

    var monthKey: String {
        let components = Calendar.current.dateComponents([.year, .month], from: date)
        let year = components.year ?? 2026
        let month = components.month ?? 1
        return String(format: "%04d-%02d", year, month)
    }

    var bigBlind: Double? {
        Self.parseBigBlind(from: blinds)
    }

    var bbPerHour: Double? {
        guard let bb = bigBlind, bb > 0, durationHours > 0 else { return nil }
        return hourlyRate / bb
    }

    var roi: Double? {
        guard let buyIn, buyIn > 0 else { return nil }
        return netProfit / buyIn
    }

    static func parseBigBlind(from blinds: String) -> Double? {
        let trimmed = blinds.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }
        let parts = trimmed.split(separator: "/").map {
            $0.trimmingCharacters(in: .whitespacesAndNewlines)
        }
        guard parts.count >= 2, let last = parts.last, let value = Double(last), value > 0 else {
            return nil
        }
        return value
    }

    static func chronologicalComparator(_ lhs: SessionRecord, _ rhs: SessionRecord) -> Bool {
        let calendar = Calendar.current
        let lhsDay = calendar.startOfDay(for: lhs.date)
        let rhsDay = calendar.startOfDay(for: rhs.date)
        if lhsDay != rhsDay {
            return lhsDay < rhsDay
        }
        if lhs.createdAt != rhs.createdAt {
            return lhs.createdAt < rhs.createdAt
        }
        return lhs.id.uuidString < rhs.id.uuidString
    }
}

struct OverviewMetrics: Equatable, Sendable {
    let totalSessions: Int
    let totalProfit: Double
    let totalHours: Double
    let hourlyRate: Double
    let averageProfitPerSession: Double
    let winningSessions: Int
    let losingSessions: Int
    let breakevenSessions: Int
    let winRate: Double
    let maxWin: Double?
    let maxLoss: Double?
    let averageWin: Double?
    let averageLoss: Double?
    let profitLossRatio: Double?
    let longestWinStreak: Int
    let currentStreakCount: Int
    let currentStreakOutcome: SessionOutcome?
    let maxDrawdown: Double

    static let empty = OverviewMetrics(
        totalSessions: 0,
        totalProfit: 0,
        totalHours: 0,
        hourlyRate: 0,
        averageProfitPerSession: 0,
        winningSessions: 0,
        losingSessions: 0,
        breakevenSessions: 0,
        winRate: 0,
        maxWin: nil,
        maxLoss: nil,
        averageWin: nil,
        averageLoss: nil,
        profitLossRatio: nil,
        longestWinStreak: 0,
        currentStreakCount: 0,
        currentStreakOutcome: nil,
        maxDrawdown: 0
    )
}

struct CumulativePoint: Identifiable, Equatable, Sendable {
    let id: UUID
    let index: Int
    let session: SessionRecord
    let cumulativeProfit: Double
    let cumulativeHours: Double
    let cumulativeHourlyRate: Double
}

struct MonthlySummary: Identifiable, Equatable, Sendable {
    var id: String { monthKey }
    let monthKey: String
    let sessionCount: Int
    let winningSessions: Int
    let winRate: Double
    let totalHours: Double
    let totalProfit: Double
    let hourlyRate: Double
}

struct LocationSummary: Identifiable, Equatable, Sendable {
    var id: String { location }
    let location: String
    let sessionCount: Int
    let winningSessions: Int
    let winRate: Double
    let totalHours: Double
    let totalProfit: Double
    let hourlyRate: Double
}

struct BlindsSummary: Identifiable, Equatable, Sendable {
    var id: String { blinds }
    let blinds: String
    let sessionCount: Int
    let winningSessions: Int
    let winRate: Double
    let totalHours: Double
    let totalProfit: Double
    let hourlyRate: Double
    let bbPerHour: Double?
}
```

- [ ] **Step 2: Create `Poker/Models/PokerSession.swift` and `Poker/Models/AppPreferences.swift`**

`Poker/Models/PokerSession.swift`:
```swift
import Foundation
import SwiftData

@Model
final class PokerSession {
    var id: UUID
    var date: Date
    var createdAt: Date
    var blinds: String
    var durationHours: Double
    var netProfit: Double
    var buyIn: Double?
    var cashOut: Double?
    var location: String
    var notes: String

    init(
        id: UUID = UUID(),
        date: Date,
        createdAt: Date = Date(),
        blinds: String,
        durationHours: Double,
        netProfit: Double,
        buyIn: Double? = nil,
        cashOut: Double? = nil,
        location: String,
        notes: String = ""
    ) {
        self.id = id
        self.date = date
        self.createdAt = createdAt
        self.blinds = blinds
        self.durationHours = durationHours
        self.netProfit = netProfit
        self.buyIn = buyIn
        self.cashOut = cashOut
        self.location = location
        self.notes = notes
    }

    convenience init(record: SessionRecord) {
        self.init(
            id: record.id,
            date: record.date,
            createdAt: record.createdAt,
            blinds: record.blinds,
            durationHours: record.durationHours,
            netProfit: record.netProfit,
            buyIn: record.buyIn,
            cashOut: record.cashOut,
            location: record.location,
            notes: record.notes
        )
    }

    var record: SessionRecord {
        SessionRecord(
            id: id,
            date: date,
            createdAt: createdAt,
            blinds: blinds,
            durationHours: durationHours,
            netProfit: netProfit,
            buyIn: buyIn,
            cashOut: cashOut,
            location: location,
            notes: notes
        )
    }
}
```

`Poker/Models/AppPreferences.swift`:
```swift
import Foundation
import Observation

@Observable
final class AppPreferences {
    private enum Keys {
        static let profitColorScheme = "poker.profitColorScheme"
        static let defaultEntryMode = "poker.defaultEntryMode"
        static let defaultDurationHours = "poker.defaultDurationHours"
        static let defaultBlinds = "poker.defaultBlinds"
    }

    private let defaults: UserDefaults

    var profitColorScheme: ProfitColorScheme {
        didSet { defaults.set(profitColorScheme.rawValue, forKey: Keys.profitColorScheme) }
    }

    var defaultEntryMode: EntryMode {
        didSet { defaults.set(defaultEntryMode.rawValue, forKey: Keys.defaultEntryMode) }
    }

    var defaultDurationHours: Double {
        didSet { defaults.set(defaultDurationHours, forKey: Keys.defaultDurationHours) }
    }

    var defaultBlinds: String {
        didSet { defaults.set(defaultBlinds, forKey: Keys.defaultBlinds) }
    }

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        if let raw = defaults.string(forKey: Keys.profitColorScheme),
           let scheme = ProfitColorScheme(rawValue: raw) {
            self.profitColorScheme = scheme
        } else {
            self.profitColorScheme = .redUpGreenDown
        }

        if let raw = defaults.string(forKey: Keys.defaultEntryMode),
           let mode = EntryMode(rawValue: raw) {
            self.defaultEntryMode = mode
        } else {
            self.defaultEntryMode = .directNet
        }

        let storedDuration = defaults.double(forKey: Keys.defaultDurationHours)
        self.defaultDurationHours = storedDuration > 0 ? storedDuration : 4.0

        let storedBlinds = defaults.string(forKey: Keys.defaultBlinds) ?? ""
        self.defaultBlinds = storedBlinds.isEmpty ? "2/4" : storedBlinds
    }
}
```

- [ ] **Step 3: Create `Poker/Services/InitialSeedData.swift` (pure records + SwiftData seeder)**

```swift
import Foundation
#if canImport(SwiftData)
import SwiftData
#endif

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

    #if canImport(SwiftData)
    @MainActor
    static func seedIfNeeded(context: ModelContext, defaults: UserDefaults = .standard) {
        guard !defaults.bool(forKey: hasSeededKey) else { return }
        let existingCount = (try? context.fetchCount(FetchDescriptor<PokerSession>())) ?? 0
        if existingCount == 0 {
            for record in records {
                context.insert(PokerSession(record: record))
            }
            try? context.save()
        }
        defaults.set(true, forKey: hasSeededKey)
    }

    @MainActor
    static func resetToInitialData(context: ModelContext, defaults: UserDefaults = .standard) throws {
        try context.delete(model: PokerSession.self)
        for record in records {
            context.insert(PokerSession(record: record))
        }
        try context.save()
        defaults.set(true, forKey: hasSeededKey)
    }
    #endif
}
```

- [ ] **Step 4: Write `Tests/PokerLogicTests.swift` for Task 1 and verify it runs**

```swift
import Foundation

func assertEqual<T: Equatable>(_ actual: T, _ expected: T, _ message: String = "", file: String = #file, line: Int = #line) {
    if actual != expected {
        fputs("FAIL [\(file):\(line)] \(message) — expected \(expected), got \(actual)\n", stderr)
        exit(1)
    }
}

func assertApprox(_ actual: Double, _ expected: Double, tolerance: Double = 0.05, _ message: String = "", file: String = #file, line: Int = #line) {
    if abs(actual - expected) > tolerance {
        fputs("FAIL [\(file):\(line)] \(message) — expected \(expected)±\(tolerance), got \(actual)\n", stderr)
        exit(1)
    }
}

func runTask1Tests() {
    let seed = InitialSeedData.records
    assertEqual(seed.count, 28, "Initial seed should have 28 sessions")
    assertEqual(seed[7].location, "K.NI家", "First 2026-08-22 session should be K.NI家")
    assertEqual(seed[8].location, "醒醒家", "Second 2026-08-22 session should be 醒醒家")
    assertEqual(SessionRecord.parseBigBlind(from: "2/4"), 4.0, "Parse 2/4 BB")
    assertEqual(SessionRecord.parseBigBlind(from: "1/2/5"), 5.0, "Parse 1/2/5 BB")
    assertEqual(SessionRecord.parseBigBlind(from: "自由局"), nil, "Invalid blinds returns nil")
    let sorted = seed.reversed().sorted(by: SessionRecord.chronologicalComparator)
    assertEqual(sorted[7].location, "K.NI家", "Stable same-day chronological sort #1")
    assertEqual(sorted[8].location, "醒醒家", "Stable same-day chronological sort #2")
    print("Task 1 tests passed!")
}

runTask1Tests()
```

Run:
```bash
xcrun swiftc Poker/Models/AnalyticsModels.swift Poker/Services/InitialSeedData.swift Tests/PokerLogicTests.swift -o /tmp/poker_logic_tests && /tmp/poker_logic_tests
```
Expected: `Task 1 tests passed!`

- [ ] **Step 5: Commit Task 1**

```bash
git add Poker/Models/ Poker/Services/InitialSeedData.swift Tests/PokerLogicTests.swift
git commit -m "feat: add poker domain models, preferences, and 28-session seed data"
```

---

### Task 2: Pure Analytics Engine, Formatters & CSV Exporter

**Files:**
- Create: `Poker/Services/PokerAnalyticsEngine.swift`
- Create: `Poker/Services/PokerFormatters.swift`
- Create: `Poker/Services/CSVExporter.swift`
- Modify: `Tests/PokerLogicTests.swift`

**Interfaces:**
- Consumes: `SessionRecord`, `OverviewMetrics`, `CumulativePoint`, `MonthlySummary`, `LocationSummary`, `BlindsSummary`, `AnalyticsTimeRange`, `OverviewChartWindow`, `InitialSeedData.records`
- Produces:
  - `PokerAnalyticsEngine.filter(_:timeRange:referenceDate:)`
  - `PokerAnalyticsEngine.overviewMetrics(for:)`
  - `PokerAnalyticsEngine.cumulativeSeries(for:)`
  - `PokerAnalyticsEngine.cumulativeSeries(for:window:referenceDate:)`
  - `PokerAnalyticsEngine.monthlySummaries(for:ascending:)`
  - `PokerAnalyticsEngine.locationSummaries(for:)`
  - `PokerAnalyticsEngine.blindsSummaries(for:)`
  - `PokerAnalyticsEngine.suggestedLocations(from:)`
  - `PokerAnalyticsEngine.suggestedBlinds(from:)`
  - `PokerFormatters` (`signedCurrency(_:)`, `plainCurrency(_:)`, `signedHourly(_:)`, `winRate(_:)`, `hours(_:)`, `signedBBPerHour(_:)`, `shortDate(_:)`, `fullDate(_:)`, `monthTitle(_:)`, `signedPercentage(_:)`)
  - `CSVExporter.generateCSV(from:)` and `CSVExporter.writeTemporaryCSV(from:)`

- [ ] **Step 1: Add failing tests for analytics, formatters & CSV exporter in `Tests/PokerLogicTests.swift`**

Update `Tests/PokerLogicTests.swift` to call `runTask2Tests()` asserting:
- All 12+ metrics on `InitialSeedData.records` match Lark `统计概览`:
  - `totalSessions == 28`, `totalProfit == 12174`, `totalHours == 112`, `hourlyRate ≈ 108.7`, `averageProfitPerSession ≈ 434.8`, `winningSessions == 19`, `losingSessions == 8`, `breakevenSessions == 1`, `winRate ≈ 0.6786`, `maxWin == 4550`, `maxLoss == -4000`, `averageWin ≈ 1478.4`, `averageLoss ≈ -1989.5`, `maxDrawdown == 9200`
- Cumulative series last point has `cumulativeProfit == 12174`, `cumulativeHours == 112`, point index 4 (`2026-07-25`) has `cumulativeProfit == -8680`
- Monthly summaries count == 7, `2026-07` profit == `-8200`, `2026-10` profit == `6695`, `2026-11` sessions == 8 and profit == `4250`
- Empty records return `.empty` without `NaN`
- All-win records have `maxLoss == nil`, `averageLoss == nil`, `profitLossRatio == nil`
- Formatters format `+12,174`, `-1,000`, `0`, `+108.7/h`, `67.9%`, `4h`, `3.5h`
- CSV exporter emits UTF-8 BOM, headers, 28 rows, and escapes commas/quotes in notes

- [ ] **Step 2: Create `Poker/Services/PokerAnalyticsEngine.swift`**

```swift
import Foundation

enum PokerAnalyticsEngine {
    static func sortedChronologically(_ sessions: [SessionRecord]) -> [SessionRecord] {
        sessions.sorted(by: SessionRecord.chronologicalComparator)
    }

    static func filter(
        _ sessions: [SessionRecord],
        timeRange: AnalyticsTimeRange,
        referenceDate: Date = Date()
    ) -> [SessionRecord] {
        guard !sessions.isEmpty else { return [] }
        let calendar = Calendar.current
        let anchorDate = max(referenceDate, sessions.map(\.date).max() ?? referenceDate)

        switch timeRange {
        case .all:
            return sessions
        case .last3Months:
            guard let cutoff = calendar.date(byAdding: .month, value: -3, to: calendar.startOfDay(for: anchorDate)) else {
                return sessions
            }
            return sessions.filter { $0.date >= cutoff }
        case .last6Months:
            guard let cutoff = calendar.date(byAdding: .month, value: -6, to: calendar.startOfDay(for: anchorDate)) else {
                return sessions
            }
            return sessions.filter { $0.date >= cutoff }
        case .thisYear:
            let year = calendar.component(.year, from: anchorDate)
            return sessions.filter { calendar.component(.year, from: $0.date) == year }
        }
    }

    static func overviewMetrics(for sessions: [SessionRecord]) -> OverviewMetrics {
        guard !sessions.isEmpty else { return .empty }
        let ordered = sortedChronologically(sessions)

        let totalSessions = ordered.count
        let totalProfit = ordered.reduce(0) { $0 + $1.netProfit }
        let totalHours = ordered.reduce(0) { $0 + $1.durationHours }
        let hourlyRate = totalHours > 0 ? totalProfit / totalHours : 0
        let avgPerSession = totalProfit / Double(totalSessions)

        let wins = ordered.filter { $0.netProfit > 0 }
        let losses = ordered.filter { $0.netProfit < 0 }
        let breakevens = totalSessions - wins.count - losses.count

        let winRate = Double(wins.count) / Double(totalSessions)
        let maxWin = wins.map(\.netProfit).max()
        let maxLoss = losses.map(\.netProfit).min()
        let averageWin = wins.isEmpty ? nil : wins.reduce(0) { $0 + $1.netProfit } / Double(wins.count)
        let averageLoss = losses.isEmpty ? nil : losses.reduce(0) { $0 + $1.netProfit } / Double(losses.count)

        let profitLossRatio: Double? = {
            guard let avgWin = averageWin, let avgLoss = averageLoss, avgLoss < 0 else { return nil }
            return avgWin / abs(avgLoss)
        }()

        // Streaks & Drawdown
        var longestWinStreak = 0
        var runningWinStreak = 0
        var peakProfit = 0.0
        var runningProfit = 0.0
        var maxDrawdown = 0.0

        for session in ordered {
            if session.netProfit > 0 {
                runningWinStreak += 1
                longestWinStreak = max(longestWinStreak, runningWinStreak)
            } else {
                runningWinStreak = 0
            }

            runningProfit += session.netProfit
            if runningProfit > peakProfit {
                peakProfit = runningProfit
            }
            let drawdown = peakProfit - runningProfit
            if drawdown > maxDrawdown {
                maxDrawdown = drawdown
            }
        }

        // Current streak (from latest session backwards)
        var currentStreakCount = 0
        let currentOutcome = ordered.last?.outcome
        if let targetOutcome = currentOutcome {
            for session in ordered.reversed() {
                if session.outcome == targetOutcome {
                    currentStreakCount += 1
                } else {
                    break
                }
            }
        }

        return OverviewMetrics(
            totalSessions: totalSessions,
            totalProfit: totalProfit,
            totalHours: totalHours,
            hourlyRate: hourlyRate,
            averageProfitPerSession: avgPerSession,
            winningSessions: wins.count,
            losingSessions: losses.count,
            breakevenSessions: breakevens,
            winRate: winRate,
            maxWin: maxWin,
            maxLoss: maxLoss,
            averageWin: averageWin,
            averageLoss: averageLoss,
            profitLossRatio: profitLossRatio,
            longestWinStreak: longestWinStreak,
            currentStreakCount: currentStreakCount,
            currentStreakOutcome: currentOutcome,
            maxDrawdown: maxDrawdown
        )
    }

    static func cumulativeSeries(for sessions: [SessionRecord]) -> [CumulativePoint] {
        let ordered = sortedChronologically(sessions)
        var runningProfit = 0.0
        var runningHours = 0.0

        return ordered.enumerated().map { index, session in
            runningProfit += session.netProfit
            runningHours += session.durationHours
            let rate = runningHours > 0 ? runningProfit / runningHours : 0
            return CumulativePoint(
                id: session.id,
                index: index + 1,
                session: session,
                cumulativeProfit: runningProfit,
                cumulativeHours: runningHours,
                cumulativeHourlyRate: rate
            )
        }
    }

    static func cumulativeSeries(
        for sessions: [SessionRecord],
        window: OverviewChartWindow,
        referenceDate: Date = Date()
    ) -> [CumulativePoint] {
        let ordered = sortedChronologically(sessions)
        let subset: [SessionRecord]
        switch window {
        case .all:
            subset = ordered
        case .last3Months:
            subset = filter(ordered, timeRange: .last3Months, referenceDate: referenceDate)
        case .last10Sessions:
            subset = Array(ordered.suffix(10))
        }
        return cumulativeSeries(for: subset)
    }

    static func monthlySummaries(
        for sessions: [SessionRecord],
        ascending: Bool = false
    ) -> [MonthlySummary] {
        let grouped = Dictionary(grouping: sessions, by: \.monthKey)
        let summaries = grouped.map { monthKey, items -> MonthlySummary in
            let count = items.count
            let wins = items.filter { $0.netProfit > 0 }.count
            let hours = items.reduce(0) { $0 + $1.durationHours }
            let profit = items.reduce(0) { $0 + $1.netProfit }
            return MonthlySummary(
                monthKey: monthKey,
                sessionCount: count,
                winningSessions: wins,
                winRate: count > 0 ? Double(wins) / Double(count) : 0,
                totalHours: hours,
                totalProfit: profit,
                hourlyRate: hours > 0 ? profit / hours : 0
            )
        }
        return summaries.sorted { ascending ? $0.monthKey < $1.monthKey : $0.monthKey > $1.monthKey }
    }

    static func locationSummaries(for sessions: [SessionRecord]) -> [LocationSummary] {
        let grouped = Dictionary(grouping: sessions) { session -> String in
            let trimmed = session.location.trimmingCharacters(in: .whitespacesAndNewlines)
            return trimmed.isEmpty ? "其他" : trimmed
        }
        return grouped.map { location, items in
            let count = items.count
            let wins = items.filter { $0.netProfit > 0 }.count
            let hours = items.reduce(0) { $0 + $1.durationHours }
            let profit = items.reduce(0) { $0 + $1.netProfit }
            return LocationSummary(
                location: location,
                sessionCount: count,
                winningSessions: wins,
                winRate: count > 0 ? Double(wins) / Double(count) : 0,
                totalHours: hours,
                totalProfit: profit,
                hourlyRate: hours > 0 ? profit / hours : 0
            )
        }.sorted {
            if $0.totalProfit != $1.totalProfit { return $0.totalProfit > $1.totalProfit }
            return $0.sessionCount > $1.sessionCount
        }
    }

    static func blindsSummaries(for sessions: [SessionRecord]) -> [BlindsSummary] {
        let grouped = Dictionary(grouping: sessions) { session -> String in
            let trimmed = session.blinds.trimmingCharacters(in: .whitespacesAndNewlines)
            return trimmed.isEmpty ? "未填写" : trimmed
        }
        return grouped.map { blinds, items in
            let count = items.count
            let wins = items.filter { $0.netProfit > 0 }.count
            let hours = items.reduce(0) { $0 + $1.durationHours }
            let profit = items.reduce(0) { $0 + $1.netProfit }
            let hourly = hours > 0 ? profit / hours : 0
            let bb = SessionRecord.parseBigBlind(from: blinds)
            let bbPerHour = (bb != nil && bb! > 0 && hours > 0) ? hourly / bb! : nil
            return BlindsSummary(
                blinds: blinds,
                sessionCount: count,
                winningSessions: wins,
                winRate: count > 0 ? Double(wins) / Double(count) : 0,
                totalHours: hours,
                totalProfit: profit,
                hourlyRate: hourly,
                bbPerHour: bbPerHour
            )
        }.sorted {
            if $0.sessionCount != $1.sessionCount { return $0.sessionCount > $1.sessionCount }
            return $0.totalProfit > $1.totalProfit
        }
    }

    static func suggestedLocations(from sessions: [SessionRecord]) -> [String] {
        var counts: [String: Int] = [:]
        for session in sessions {
            let trimmed = session.location.trimmingCharacters(in: .whitespacesAndNewlines)
            if !trimmed.isEmpty {
                counts[trimmed, default: 0] += 1
            }
        }
        let defaults = ["醒醒家", "K.NI家", "阿猫家", "其他"]
        for loc in defaults where counts[loc] == nil {
            counts[loc] = 0
        }
        return counts.sorted {
            if $0.value != $1.value { return $0.value > $1.value }
            return $0.key < $1.key
        }.map(\.key)
    }

    static func suggestedBlinds(from sessions: [SessionRecord]) -> [String] {
        var counts: [String: Int] = [:]
        for session in sessions {
            let trimmed = session.blinds.trimmingCharacters(in: .whitespacesAndNewlines)
            if !trimmed.isEmpty {
                counts[trimmed, default: 0] += 1
            }
        }
        let presets = ["2/4", "1/2", "2/5", "5/10"]
        var ordered = counts.sorted {
            if $0.value != $1.value { return $0.value > $1.value }
            return $0.key < $1.key
        }.map(\.key)
        for preset in presets where !ordered.contains(preset) {
            ordered.append(preset)
        }
        return ordered
    }
}
```

- [ ] **Step 3: Create `Poker/Services/PokerFormatters.swift` and `Poker/Services/CSVExporter.swift`**

`Poker/Services/PokerFormatters.swift`:
```swift
import Foundation

enum PokerFormatters {
    private static let integerCurrencyFormatter: NumberFormatter = {
        let f = NumberFormatter()
        f.numberStyle = .decimal
        f.maximumFractionDigits = 0
        f.minimumFractionDigits = 0
        f.groupingSeparator = ","
        return f
    }()

    private static let decimalCurrencyFormatter: NumberFormatter = {
        let f = NumberFormatter()
        f.numberStyle = .decimal
        f.maximumFractionDigits = 1
        f.minimumFractionDigits = 1
        f.groupingSeparator = ","
        return f
    }()

    private static let flexibleCurrencyFormatter: NumberFormatter = {
        let f = NumberFormatter()
        f.numberStyle = .decimal
        f.maximumFractionDigits = 2
        f.minimumFractionDigits = 0
        f.groupingSeparator = ","
        return f
    }()

    static func signedCurrency(_ value: Double, forceOneDecimal: Bool = false) -> String {
        if abs(value) < 0.0001 {
            return forceOneDecimal ? "0.0" : "0"
        }
        let absVal = abs(value)
        let formatted: String
        if forceOneDecimal {
            formatted = decimalCurrencyFormatter.string(from: NSNumber(value: absVal)) ?? String(format: "%.1f", absVal)
        } else if abs(absVal.rounded() - absVal) < 0.001 {
            formatted = integerCurrencyFormatter.string(from: NSNumber(value: absVal.rounded())) ?? "\(Int(absVal.rounded()))"
        } else {
            formatted = flexibleCurrencyFormatter.string(from: NSNumber(value: absVal)) ?? String(format: "%.1f", absVal)
        }
        return value > 0 ? "+\(formatted)" : "-\(formatted)"
    }

    static func plainCurrency(_ value: Double) -> String {
        let absVal = abs(value)
        let formatted: String
        if abs(absVal.rounded() - absVal) < 0.001 {
            formatted = integerCurrencyFormatter.string(from: NSNumber(value: absVal.rounded())) ?? "\(Int(absVal.rounded()))"
        } else {
            formatted = flexibleCurrencyFormatter.string(from: NSNumber(value: absVal)) ?? String(format: "%.1f", absVal)
        }
        return value < 0 ? "-\(formatted)" : formatted
    }

    static func signedHourly(_ value: Double) -> String {
        "\(signedCurrency(value, forceOneDecimal: true))/h"
    }

    static func winRate(_ ratio: Double) -> String {
        String(format: "%.1f%%", ratio * 100)
    }

    static func signedPercentage(_ ratio: Double) -> String {
        if abs(ratio) < 0.0001 { return "0.0%" }
        let sign = ratio > 0 ? "+" : "-"
        return String(format: "%@%.1f%%", sign, abs(ratio) * 100)
    }

    static func hours(_ value: Double) -> String {
        if abs(value.rounded() - value) < 0.001 {
            return "\(Int(value.rounded()))h"
        }
        return String(format: "%.1fh", value)
    }

    static func signedBBPerHour(_ value: Double?) -> String {
        guard let value else { return "—" }
        if abs(value) < 0.0001 { return "0.0 BB/h" }
        let sign = value > 0 ? "+" : "-"
        return String(format: "%@%.1f BB/h", sign, abs(value))
    }

    static func ratio(_ value: Double?) -> String {
        guard let value else { return "—" }
        return String(format: "%.2f", value)
    }

    static func shortDate(_ date: Date) -> String {
        let components = Calendar.current.dateComponents([.month, .day], from: date)
        return String(format: "%02d-%02d", components.month ?? 1, components.day ?? 1)
    }

    static func fullDate(_ date: Date) -> String {
        let components = Calendar.current.dateComponents([.year, .month, .day], from: date)
        return String(format: "%04d-%02d-%02d", components.year ?? 2026, components.month ?? 1, components.day ?? 1)
    }

    static func monthTitle(_ monthKey: String) -> String {
        let parts = monthKey.split(separator: "-")
        guard parts.count == 2, let year = Int(parts[0]), let month = Int(parts[1]) else {
            return monthKey
        }
        return "\(year)年\(month)月"
    }

    static func shortMonthLabel(_ monthKey: String) -> String {
        let parts = monthKey.split(separator: "-")
        guard parts.count == 2, let month = Int(parts[1]) else {
            return monthKey
        }
        return "\(month)月"
    }
}
```

`Poker/Services/CSVExporter.swift`:
```swift
import Foundation

enum CSVExporter {
    static func generateCSV(from sessions: [SessionRecord]) -> String {
        let series = PokerAnalyticsEngine.cumulativeSeries(for: sessions)
        var lines: [String] = [
            "日期,月份,盲注,时长(小时),单场盈亏,总买入,结账离桌,地点,备注,本场时薪,累计盈亏,累计时长(小时),累计时薪,胜负"
        ]

        for point in series {
            let s = point.session
            let fields: [String] = [
                PokerFormatters.fullDate(s.date),
                s.monthKey,
                s.blinds,
                formatNumber(s.durationHours),
                formatNumber(s.netProfit),
                s.buyIn.map(formatNumber) ?? "",
                s.cashOut.map(formatNumber) ?? "",
                s.location,
                s.notes,
                String(format: "%.1f", s.hourlyRate),
                formatNumber(point.cumulativeProfit),
                formatNumber(point.cumulativeHours),
                String(format: "%.1f", point.cumulativeHourlyRate),
                s.outcome.label
            ]
            lines.append(fields.map(escapeCSV).joined(separator: ","))
        }

        // Prepend UTF-8 BOM for Excel & Lark Sheets compatibility
        return "\u{FEFF}" + lines.joined(separator: "\n")
    }

    static func writeTemporaryCSV(from sessions: [SessionRecord]) throws -> URL {
        let csv = generateCSV(from: sessions)
        let dateStamp = PokerFormatters.fullDate(Date())
        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent("Poker战绩导出-\(dateStamp).csv")
        try csv.write(to: url, atomically: true, encoding: .utf8)
        return url
    }

    private static func formatNumber(_ value: Double) -> String {
        if abs(value.rounded() - value) < 0.001 {
            return "\(Int(value.rounded()))"
        }
        return String(format: "%.2f", value)
    }

    private static func escapeCSV(_ value: String) -> String {
        if value.contains(",") || value.contains("\"") || value.contains("\n") {
            let escaped = value.replacingOccurrences(of: "\"", with: "\"\"")
            return "\"\(escaped)\""
        }
        return value
    }
}
```

- [ ] **Step 4: Run complete Task 1 + Task 2 logic test suite**

Run:
```bash
xcrun swiftc Poker/Models/AnalyticsModels.swift Poker/Services/InitialSeedData.swift Poker/Services/PokerAnalyticsEngine.swift Poker/Services/PokerFormatters.swift Poker/Services/CSVExporter.swift Tests/PokerLogicTests.swift -o /tmp/poker_logic_tests && /tmp/poker_logic_tests
```
Expected: All assertions pass, printing `All logic tests passed!`

- [ ] **Step 5: Commit Task 2**

```bash
git add Poker/Services/ Tests/PokerLogicTests.swift
git commit -m "feat: implement poker analytics engine, formatters, and CSV exporter"
```

---

### Task 3: Apple Finance Theme System & Shared UI Components

**Files:**
- Create: `Poker/Theme/PokerTheme.swift`
- Create: `Poker/Views/Components/MetricCardView.swift`
- Create: `Poker/Views/Components/FilterChipView.swift`
- Create: `Poker/Views/Components/EmptyStateView.swift`

**Interfaces:**
- Consumes: `ProfitColorScheme`, `SessionOutcome`
- Produces:
  - `PokerTheme` (`groupedBackground`, `cardBackground`, `tertiaryBackground`, `profitColor(for:scheme:colorScheme:)`, `outcomeColor(_:scheme:colorScheme:)`, `hapticSelection()`, `hapticImpact()`)
  - `View.pokerCard(padding:)`
  - `MetricCardView(title:value:subtitle:valueColor:)`
  - `FilterChipView(title:isSelected:action:)`
  - `EmptyStateView(title:subtitle:buttonTitle:action:)`

- [ ] **Step 1: Create `Poker/Theme/PokerTheme.swift`**

```swift
import SwiftUI
#if canImport(UIKit)
import UIKit
#endif

enum PokerTheme {
    static var groupedBackground: Color {
        #if canImport(UIKit)
        Color(uiColor: .systemGroupedBackground)
        #else
        Color(nsColor: .windowBackgroundColor)
        #endif
    }

    static var cardBackground: Color {
        #if canImport(UIKit)
        Color(uiColor: .secondarySystemGroupedBackground)
        #else
        Color(nsColor: .controlBackgroundColor)
        #endif
    }

    static var tertiaryBackground: Color {
        #if canImport(UIKit)
        Color(uiColor: .tertiarySystemGroupedBackground)
        #else
        Color.secondary.opacity(0.12)
        #endif
    }

    static func positiveColor(scheme: ProfitColorScheme, colorScheme: ColorScheme) -> Color {
        switch scheme {
        case .redUpGreenDown:
            return colorScheme == .dark
                ? Color(red: 1.0, green: 0.35, blue: 0.32)
                : Color(red: 0.85, green: 0.19, blue: 0.15)
        case .greenUpRedDown:
            return colorScheme == .dark
                ? Color(red: 0.20, green: 0.83, blue: 0.60)
                : Color(red: 0.08, green: 0.56, blue: 0.28)
        }
    }

    static func negativeColor(scheme: ProfitColorScheme, colorScheme: ColorScheme) -> Color {
        switch scheme {
        case .redUpGreenDown:
            return colorScheme == .dark
                ? Color(red: 0.20, green: 0.83, blue: 0.60)
                : Color(red: 0.08, green: 0.56, blue: 0.28)
        case .greenUpRedDown:
            return colorScheme == .dark
                ? Color(red: 1.0, green: 0.35, blue: 0.32)
                : Color(red: 0.85, green: 0.19, blue: 0.15)
        }
    }

    static func profitColor(for value: Double, scheme: ProfitColorScheme, colorScheme: ColorScheme) -> Color {
        if value > 0.0001 {
            return positiveColor(scheme: scheme, colorScheme: colorScheme)
        } else if value < -0.0001 {
            return negativeColor(scheme: scheme, colorScheme: colorScheme)
        } else {
            return .secondary
        }
    }

    static func outcomeColor(_ outcome: SessionOutcome, scheme: ProfitColorScheme, colorScheme: ColorScheme) -> Color {
        switch outcome {
        case .win: return positiveColor(scheme: scheme, colorScheme: colorScheme)
        case .loss: return negativeColor(scheme: scheme, colorScheme: colorScheme)
        case .breakeven: return .secondary
        }
    }

    @MainActor
    static func hapticSelection() {
        #if canImport(UIKit)
        UISelectionFeedbackGenerator().selectionChanged()
        #endif
    }

    @MainActor
    static func hapticImpact() {
        #if canImport(UIKit)
        UIImpactFeedbackGenerator(style: .light).impactOccurred()
        #endif
    }
}

extension View {
    func pokerCard(padding: CGFloat = 16) -> some View {
        self
            .padding(padding)
            .background(
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .fill(PokerTheme.cardBackground)
            )
    }
}
```

- [ ] **Step 2: Create `MetricCardView.swift`, `FilterChipView.swift`, and `EmptyStateView.swift`**

`Poker/Views/Components/MetricCardView.swift`:
```swift
import SwiftUI

struct MetricCardView: View {
    let title: String
    let value: String
    var subtitle: String? = nil
    var valueColor: Color = .primary

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title)
                .font(.caption)
                .foregroundStyle(.secondary)
                .lineLimit(1)

            Text(value)
                .font(.system(.title3, design: .rounded, weight: .bold))
                .monospacedDigit()
                .foregroundStyle(valueColor)
                .lineLimit(1)
                .minimumScaleFactor(0.75)

            if let subtitle {
                Text(subtitle)
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .pokerCard(padding: 14)
    }
}
```

`Poker/Views/Components/FilterChipView.swift`:
```swift
import SwiftUI

struct FilterChipView: View {
    let title: String
    let isSelected: Bool
    let action: () -> Void

    var body: some View {
        Button(action: {
            PokerTheme.hapticSelection()
            action()
        }) {
            Text(title)
                .font(.subheadline.weight(isSelected ? .semibold : .regular))
                .foregroundStyle(isSelected ? Color.white : Color.primary)
                .padding(.horizontal, 12)
                .padding(.vertical, 7)
                .background(
                    Capsule(style: .continuous)
                        .fill(isSelected ? Color.accentColor : PokerTheme.cardBackground)
                )
        }
        .buttonStyle(.plain)
    }
}
```

`Poker/Views/Components/EmptyStateView.swift`:
```swift
import SwiftUI

struct EmptyStateView: View {
    let title: String
    let subtitle: String
    var buttonTitle: String? = nil
    var action: (() -> Void)? = nil

    var body: some View {
        VStack(spacing: 14) {
            Image(systemName: "suit.spade.fill")
                .font(.system(size: 36))
                .foregroundStyle(.secondary)
                .padding(.bottom, 2)

            Text(title)
                .font(.headline)

            Text(subtitle)
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)

            if let buttonTitle, let action {
                Button(action: action) {
                    Label(buttonTitle, systemImage: "plus")
                        .font(.subheadline.weight(.semibold))
                        .padding(.horizontal, 18)
                        .padding(.vertical, 10)
                }
                .buttonStyle(.borderedProminent)
                .padding(.top, 4)
            }
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 36)
        .padding(.horizontal, 24)
        .pokerCard()
    }
}
```

- [ ] **Step 3: Commit Task 3**

```bash
git add Poker/Theme/ Poker/Views/Components/
git commit -m "feat: add Apple Finance theme system and shared UI components"
```

---

### Task 4: Overview Tab & Interactive Cumulative Profit Chart

**Files:**
- Create: `Poker/Views/Overview/CumulativeProfitChartCard.swift`
- Create: `Poker/Views/Overview/OverviewView.swift`

**Interfaces:**
- Consumes: `PokerSession`, `SessionRecord`, `AppPreferences`, `PokerAnalyticsEngine`, `PokerFormatters`, `PokerTheme`, `SessionRowView`, `SessionDetailView`, `EmptyStateView`
- Produces:
  - `CumulativeProfitChartCard(records:)`
  - `OverviewView(sessions:onAddTap:onSettingsTap:onViewAllHistory:)`

- [ ] **Step 1: Create `Poker/Views/Overview/CumulativeProfitChartCard.swift`**

Implement interactive Swift Charts line + area gradient + dashed zero baseline, window picker (`全部` / `近3月` / `近10场`), and `.chartXSelection(value: $selectedIndex)` scrubbing that displays selected point details (`日期 · 地点 · 单场盈亏 · 累计盈亏`) with haptic feedback on index change.

- [ ] **Step 2: Create `Poker/Views/Overview/OverviewView.swift`**

Implement:
- Hero Net Profit card: title `累计净盈亏`, pill `\(totalSessions) 场 · \(hours)`, `36pt` rounded bold monospaced total profit, 3-column metrics strip (`综合时薪`, `胜率`, `场均盈亏`).
- `CumulativeProfitChartCard(records: records)`.
- Recent 5 sessions card with `查看全部` button triggering `onViewAllHistory()`, each row navigating to `SessionDetailView`.
- Empty state when `sessions.isEmpty`.
- Toolbar with Settings (`gearshape`) and Add (`plus.circle.fill`).

- [ ] **Step 3: Commit Task 4**

```bash
git add Poker/Views/Overview/
git commit -m "feat: add Overview tab with Hero metrics and interactive cumulative chart"
```

---

### Task 5: History Tab, Session Row & Session Detail View

**Files:**
- Create: `Poker/Views/History/SessionRowView.swift`
- Create: `Poker/Views/History/SessionDetailView.swift`
- Create: `Poker/Views/History/HistoryView.swift`

**Interfaces:**
- Consumes: `PokerSession`, `SessionRecord`, `AppPreferences`, `PokerAnalyticsEngine`, `PokerFormatters`, `PokerTheme`, `FilterChipView`, `EmptyStateView`, `SessionEditorView`
- Produces:
  - `SessionRowView(record:)`
  - `SessionDetailView(session:allRecords:onEdit:)`
  - `HistoryView(sessions:onAddTap:onEditSession:)`

- [ ] **Step 1: Create `Poker/Views/History/SessionRowView.swift`**

Single-row layout:
- Left 3pt semantic color bar (`RoundedRectangle(cornerRadius: 2)`).
- Center: location + blinds capsule (`2/4`), subtitle `MM-dd · 4h` + optional `买X→结Y`, and optional 1-line truncated notes preview.
- Right: rounded bold monospaced `netProfit` + caption `hourlyRate`.

- [ ] **Step 2: Create `Poker/Views/History/SessionDetailView.swift`**

Detail screen showing:
- Top profit hero card (net profit, outcome pill, full date, location).
- 2-column metrics grid: 本场时薪, 时长, 盲注, BB/小时, plus conditional 总买入 / 结账离桌 / 本场 ROI when `buyIn` & `cashOut` exist.
- Historical cumulative context card: lookup `session.id` in `PokerAnalyticsEngine.cumulativeSeries(for: allRecords)` and display `截至本场累计盈亏`, `累计时长`, `累计时薪`.
- Notes card + toolbar `编辑` button.

- [ ] **Step 3: Create `Poker/Views/History/HistoryView.swift`**

History screen featuring:
- `.searchable` by location, blinds, notes.
- Horizontal filter chips: Outcome (`全部`/`盈利`/`亏损`/`打平`), Location (dynamic from `suggestedLocations`), Blinds (shown when `>= 2` distinct blinds).
- Dynamic filtered summary bar when any filter/search is active (`共 X 场 · 合计 +Y · 胜率 Z% · 时薪 W/h` + `重置`).
- Grouped by month (`yyyy年M月` + count + monthly profit) in `.dateDescending` mode; flat ranked list in `.profitDescending` / `.profitAscending` modes.
- Row click pushes `SessionDetailView`; swipe actions for `编辑` (blue) and `删除` (red, with confirmation alert).

- [ ] **Step 4: Commit Task 5**

```bash
git add Poker/Views/History/
git commit -m "feat: add History tab, session row, and session detail view"
```

---

### Task 6: Analytics Tab (Charts, Monthly Table & Breakdowns)

**Files:**
- Create: `Poker/Views/Analytics/MonthlyProfitChartCard.swift`
- Create: `Poker/Views/Analytics/MonthlySummaryTableCard.swift`
- Create: `Poker/Views/Analytics/BreakdownSectionCard.swift`
- Create: `Poker/Views/Analytics/AnalyticsView.swift`

**Interfaces:**
- Consumes: `SessionRecord`, `OverviewMetrics`, `MonthlySummary`, `LocationSummary`, `BlindsSummary`, `AnalyticsTimeRange`, `AppPreferences`, `PokerAnalyticsEngine`, `PokerFormatters`, `PokerTheme`, `MetricCardView`, `EmptyStateView`
- Produces:
  - `MonthlyProfitChartCard(summaries:)`
  - `MonthlySummaryTableCard(summaries:totalMetrics:)`
  - `BreakdownSectionCard` (for Location and Blinds breakdowns)
  - `AnalyticsView(sessions:onAddTap:)`

- [ ] **Step 1: Create `MonthlyProfitChartCard.swift`, `MonthlySummaryTableCard.swift`, and `BreakdownSectionCard.swift`**

- `MonthlyProfitChartCard`: Swift Charts `BarMark` ordered chronologically ascending, positive/negative bars colored with `PokerTheme`, zero `RuleMark`, interactive `.chartXSelection(value: $selectedMonthKey)` showing selected month's count, win rate, profit, hourly rate.
- `MonthlySummaryTableCard`: Monospaced aligned columns (`月份`, `场次`, `胜率`, `时长`, `盈亏`, `时薪`), descending by month, bold bottom `合计` row.
- `BreakdownSectionCard`: Displays `LocationSummary` rows with proportional profit/loss bars and `BlindsSummary` rows with `BB/h`.

- [ ] **Step 2: Create `Poker/Views/Analytics/AnalyticsView.swift`**

Top `AnalyticsTimeRange` segmented picker driving:
- Section 1: 效率与胜率 (2×2 `MetricCardView`: 综合时薪, 胜率, 总时长, 场均盈亏)
- Section 2: 盈亏分布与极值 (2×2: 单场最大盈利, 单场最大亏损, 平均盈利场, 平均亏损场)
- Section 3: 进阶洞察 (3-column compact row: 盈亏比, 最长连胜 + 当前状态, 最大回撤)
- `MonthlyProfitChartCard`
- `MonthlySummaryTableCard`
- Location Breakdown & Blinds Breakdown cards

- [ ] **Step 3: Commit Task 6**

```bash
git add Poker/Views/Analytics/
git commit -m "feat: add Analytics tab with monthly charts, tables, and breakdowns"
```

---

### Task 7: Dual-Mode Session Editor, Settings View, App Wiring & Full Verification

**Files:**
- Create: `Poker/Views/Editor/SessionEditorView.swift`
- Create: `Poker/Views/Settings/SettingsView.swift`
- Modify: `Poker/ContentView.swift`
- Modify: `Poker/MyApp.swift`

**Interfaces:**
- Consumes: All models, services, theme, and tab views from Tasks 1–6.
- Produces: Complete runnable `Poker.app` with SwiftData persistence, first-launch seeding of 28 records, dual-mode Add/Edit sheet, and Settings sheet.

- [ ] **Step 1: Create `Poker/Views/Editor/SessionEditorView.swift`**

Full Add/Edit sheet supporting:
- Segmented picker: `直接填净盈亏` | `买入 / 结账` (with state sync when switching from Buy-in/Cash-out back to Direct Net).
- Direct Net mode: prominent `+ 盈利` / `- 亏损` toggle capsule with semantic color + large rounded numeric TextField.
- Buy-in/Cash-out mode: `总买入` TextField + `+ 加买` alert dialog that adds rebuy amount to current `buyIn`, `结账离桌` TextField, live preview card showing computed `本场净盈亏` and `本场时薪`.
- Session metadata: `DatePicker` (date only), duration TextField + quick chips (`2h`/`3h`/`4h`/`5h`/`6h`), location TextField + frequency-sorted quick chips, blinds TextField + preset chips (`1/2`/`2/4`/`2/5`/`5/10`), multi-line notes.
- Save validation (`durationHours > 0`, valid profit inputs); Edit mode pre-fills fields and exposes destructive delete with confirmation alert.

- [ ] **Step 2: Create `Poker/Views/Settings/SettingsView.swift`**

Settings sheet with:
- Profit color scheme picker (`红盈绿亏（国内习惯）` / `绿盈红亏（国际习惯）`) + live preview pill (`+1,520` / `-1,000`).
- Defaults section: default entry mode, default duration hours, default blinds.
- Data management section: CSV export via `ShareLink` (using `CSVExporter.writeTemporaryCSV`) and destructive `恢复初始 28 条数据` with confirmation alert.

- [ ] **Step 3: Wire `Poker/ContentView.swift` and `Poker/MyApp.swift`**

- `MyApp.swift`: configures `.modelContainer(for: PokerSession.self)`, creates `@State private var preferences = AppPreferences()`, injects `.environment(preferences)`.
- `ContentView.swift`: `@Query private var sessions: [PokerSession]`, triggers `InitialSeedData.seedIfNeeded(context:)` in `.task`, hosts 3-Tab `TabView` (`概览`, `战绩`, `统计`), manages global Add/Edit sheet and Settings sheet.

- [ ] **Step 4: Run full verification (Logic Tests + iOS Simulator Build + macOS Build)**

Run:
```bash
xcrun swiftc Poker/Models/AnalyticsModels.swift Poker/Services/InitialSeedData.swift Poker/Services/PokerAnalyticsEngine.swift Poker/Services/PokerFormatters.swift Poker/Services/CSVExporter.swift Tests/PokerLogicTests.swift -o /tmp/poker_logic_tests && /tmp/poker_logic_tests
```
Run:
```bash
xcodebuild -project Poker.xcodeproj -scheme Poker -destination 'platform=iOS Simulator,id=BA29D47B-8E64-48A6-9D95-46CC13A4A41B' build
```
Expected: Both exit 0 with `BUILD SUCCEEDED` and all logic assertions passing.

- [ ] **Step 5: Commit Task 7**

```bash
git add Poker/Views/Editor/ Poker/Views/Settings/ Poker/ContentView.swift Poker/MyApp.swift
git commit -m "feat: add dual-mode session editor, settings, and wire complete Poker app"
```
