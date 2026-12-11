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
    tolerance: Double = 0.05,
    _ message: String = "",
    file: String = #file,
    line: Int = #line
) {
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

@main
struct PokerLogicTestsMain {
    static func main() {
        runTask1Tests()
    }
}
