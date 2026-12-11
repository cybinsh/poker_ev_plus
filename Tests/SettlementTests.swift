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
    tolerance: Double = 0.001,
    _ message: String = "",
    file: String = #file,
    line: Int = #line
) {
    if abs(actual - expected) > tolerance {
        fputs("FAIL [\(file):\(line)] \(message) — expected \(expected)±\(tolerance), got \(actual)\n", stderr)
        exit(1)
    }
}

func testShortageProportionalSplit() {
    // Total buyIn = 3000, total cashOut = 3200 -> 钱少了 200
    // Winners: A (+1000), B (+200). Loser: C (-1000).
    let a = SettlementPlayerRecord(name: "A", buyIn: 1000, cashOut: 2000, orderIndex: 0)
    let b = SettlementPlayerRecord(name: "B", buyIn: 1000, cashOut: 1200, orderIndex: 1)
    let c = SettlementPlayerRecord(name: "C", buyIn: 1000, cashOut: 0, orderIndex: 2)
    let players = [a, b, c]

    let summary = SettlementEngine.summary(for: players)
    assertEqual(summary.discrepancyState, .shortage(amount: 200), "Detect 200 shortage")
    assertEqual(summary.isSettled, false, "Unbalanced before adjustment")

    guard case .success(let proposal) = SettlementEngine.proposeProportionalBalance(for: players) else {
        fputs("FAIL: Expected successful shortage proposal\n", stderr)
        exit(1)
    }

    assertEqual(proposal.allocations.count, 2, "Only 2 winners share the shortage")
    assertApprox(proposal.totalFinalNetAfter, 0, "Zero-sum after balancing")

    let map = proposal.adjustmentByPlayerID
    // 200 * 1000/1200 = 166.67 -> -167; 200 * 200/1200 = 33.33 -> -33
    assertEqual(map[a.id], -167, "A shares -167")
    assertEqual(map[b.id], -33, "B shares -33")
    assertEqual(map[c.id], nil, "Loser C untouched")

    let settledPlayers = players.map { p in
        SettlementPlayerRecord(
            id: p.id,
            name: p.name,
            buyIn: p.buyIn,
            cashOut: p.cashOut,
            adjustment: map[p.id] ?? 0,
            isMe: p.isMe,
            orderIndex: p.orderIndex
        )
    }
    let settledSummary = SettlementEngine.summary(for: settledPlayers)
    assertEqual(settledSummary.isSettled, true, "Settled after applying adjustments")
    assertApprox(settledSummary.finalNetSum, 0, "Final sum strictly zero")

    let transfers = SettlementEngine.computeTransfers(for: settledPlayers)
    assertEqual(transfers.count, 2, "2 transfers needed from C to A and B")
    assertEqual(transfers[0].fromName, "C", "C pays A")
    assertEqual(transfers[0].toName, "A", "A receives")
    assertApprox(transfers[0].amount, 833, "A gets 833")
    assertEqual(transfers[1].fromName, "C", "C pays B")
    assertEqual(transfers[1].toName, "B", "B receives")
    assertApprox(transfers[1].amount, 167, "B gets 167")
}

func testSurplusProportionalSplit() {
    // Total buyIn = 3000, total cashOut = 2800 -> 钱多了 200
    // Winner: A (+800). Losers: B (-400), C (-600).
    let a = SettlementPlayerRecord(name: "A", buyIn: 1000, cashOut: 1800, orderIndex: 0)
    let b = SettlementPlayerRecord(name: "B", buyIn: 1000, cashOut: 600, orderIndex: 1)
    let c = SettlementPlayerRecord(name: "C", buyIn: 1000, cashOut: 400, orderIndex: 2)
    let players = [a, b, c]

    let summary = SettlementEngine.summary(for: players)
    assertEqual(summary.discrepancyState, .surplus(amount: 200), "Detect 200 surplus")

    guard case .success(let proposal) = SettlementEngine.proposeProportionalBalance(for: players) else {
        fputs("FAIL: Expected successful surplus proposal\n", stderr)
        exit(1)
    }

    assertEqual(proposal.allocations.count, 2, "Only 2 losers receive surplus")
    assertApprox(proposal.totalFinalNetAfter, 0, "Zero-sum after balancing")

    let map = proposal.adjustmentByPlayerID
    assertEqual(map[a.id], nil, "Winner A untouched")
    assertEqual(map[b.id], 80, "B gets +80")
    assertEqual(map[c.id], 120, "C gets +120")
}

func testThreeWayTieRemainder() {
    // 3 equal winners (+500 each), 1 loser (-1400), shortage = 100 -> -34, -33, -33
    let p1 = SettlementPlayerRecord(name: "P1", buyIn: 500, cashOut: 1000, orderIndex: 0)
    let p2 = SettlementPlayerRecord(name: "P2", buyIn: 500, cashOut: 1000, orderIndex: 1)
    let p3 = SettlementPlayerRecord(name: "P3", buyIn: 500, cashOut: 1000, orderIndex: 2)
    let p4 = SettlementPlayerRecord(name: "P4", buyIn: 1400, cashOut: 0, orderIndex: 3)

    guard case .success(let proposal) = SettlementEngine.proposeProportionalBalance(for: [p1, p2, p3, p4]) else {
        fputs("FAIL: Expected 3-way tie success\n", stderr)
        exit(1)
    }

    let map = proposal.adjustmentByPlayerID
    assertEqual(map[p1.id], -34, "Deterministic tie-break first winner -34")
    assertEqual(map[p2.id], -33, "Second winner -33")
    assertEqual(map[p3.id], -33, "Third winner -33")
    assertApprox(proposal.totalFinalNetAfter, 0, "Exact zero-sum")
}

func testEdgeErrors() {
    // Shortage but no winners (everyone breakeven or negative — impossible unless cashOut > buyIn somewhere, wait:
    // if cashOut > buyIn for at least one person, someone MUST have rawNet > 0! Let's still test alreadyBalanced & noEligibleLosers!)
    let balanced = [
        SettlementPlayerRecord(name: "A", buyIn: 500, cashOut: 800),
        SettlementPlayerRecord(name: "B", buyIn: 500, cashOut: 200)
    ]
    assertEqual(SettlementEngine.proposeProportionalBalance(for: balanced), .failure(.alreadyBalanced), "Already balanced error")
    assertEqual(SettlementEngine.proposeProportionalBalance(for: []), .failure(.emptyPlayers), "Empty players error")

    // Share text check
    let transfers = SettlementEngine.computeTransfers(for: balanced)
    let text = SettlementEngine.formatShareText(
        date: Date(),
        location: "醒醒家",
        blinds: "2/4",
        players: balanced,
        summary: SettlementEngine.summary(for: balanced),
        transfers: transfers
    )
    assertEqual(text.contains("B → A：300"), true, "Share text includes transfer line")
}

@main
struct SettlementTestsMain {
    static func main() {
        testShortageProportionalSplit()
        testSurplusProportionalSplit()
        testThreeWayTieRemainder()
        testEdgeErrors()
        print("All settlement engine tests passed!")
    }
}
