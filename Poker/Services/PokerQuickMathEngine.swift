import Foundation

// MARK: - Quick Math Data Models

enum QuickMathCategory: String, CaseIterable, Identifiable, Sendable {
    case flopHits = "成牌概率"
    case draws = "听牌补牌"
    case matchups = "经典对决"
    case potOdds = "底池赔率"

    var id: String { rawValue }
}

struct ProbabilityReferenceItem: Identifiable, Equatable, Sendable {
    let id: String
    let title: String
    let detail: String
    let probability: Double // 0...1
    let ratioText: String
    let highlight: Bool
}

struct DrawReferenceItem: Identifiable, Equatable, Sendable {
    let id: String
    let name: String
    let subtitle: String
    let outs: Int
    let flopToTurn: Double
    let flopToRiver: Double
    let turnToRiver: Double
}

struct MatchupReferenceItem: Identifiable, Equatable, Sendable {
    let id: String
    let group: String
    let heroHand: String
    let villainHand: String
    let tag: String
    let heroEquity: Double // 0...1
    let villainEquity: Double // 0...1
}

struct OutsCalculationResult: Equatable, Sendable {
    let outs: Int
    let flopToTurn: Double
    let turnToRiver: Double
    let flopToRiver: Double
    let ruleOf4Estimate: Double
    let ruleOf2Estimate: Double
    let flopToRiverOddsAgainst: Double
    let turnToRiverOddsAgainst: Double
}

struct PotOddsCalculationResult: Equatable, Sendable {
    let potBeforeBet: Double
    let betAmount: Double
    let totalPotAfterCall: Double
    let requiredEquity: Double // 0...1
    let oddsToOne: Double      // e.g. 3.0 means 3.0 : 1
    let minFlopOuts: Int
    let minTurnOuts: Int
}

// MARK: - Pure Exact Combinatorics & Quick Math Engine

enum PokerQuickMathEngine {
    /// Exact binomial coefficient C(n, k).
    nonisolated static func combination(_ n: Int, _ k: Int) -> Double {
        guard k >= 0, n >= k else { return 0 }
        if k == 0 || k == n { return 1 }
        let m = min(k, n - k)
        var result = 1.0
        for i in 1...m {
            result = result * Double(n - m + i) / Double(i)
        }
        return result
    }

    /// Probability of hitting at least 1 card from `targetCards` when drawing `drawCount` cards from `deckSize`.
    nonisolated static func hitAtLeastOne(
        targetCards: Int,
        drawCount: Int,
        deckSize: Int
    ) -> Double {
        guard targetCards > 0, drawCount > 0, deckSize >= drawCount else { return 0 }
        if targetCards > deckSize - drawCount { return 1.0 }
        let total = combination(deckSize, drawCount)
        let miss = combination(deckSize - targetCards, drawCount)
        guard total > 0 else { return 0 }
        return max(0, min(1, 1.0 - miss / total))
    }

    /// Exact outs math for Hold'em (47 unseen cards on flop, 46 unseen cards on turn).
    nonisolated static func calculateOuts(_ rawOuts: Int) -> OutsCalculationResult {
        let outs = max(1, min(rawOuts, 22))
        let flopToTurn = Double(outs) / 47.0
        let turnToRiver = Double(outs) / 46.0
        let flopToRiver = hitAtLeastOne(targetCards: outs, drawCount: 2, deckSize: 47)

        let ruleOf4 = min(Double(outs) * 0.04, 1.0)
        let ruleOf2 = min(Double(outs) * 0.02, 1.0)

        let flopOddsAgainst = flopToRiver > 0 ? (1.0 - flopToRiver) / flopToRiver : 0
        let turnOddsAgainst = turnToRiver > 0 ? (1.0 - turnToRiver) / turnToRiver : 0

        return OutsCalculationResult(
            outs: outs,
            flopToTurn: flopToTurn,
            turnToRiver: turnToRiver,
            flopToRiver: flopToRiver,
            ruleOf4Estimate: ruleOf4,
            ruleOf2Estimate: ruleOf2,
            flopToRiverOddsAgainst: flopOddsAgainst,
            turnToRiverOddsAgainst: turnOddsAgainst
        )
    }

    /// Exact pot odds & breakeven equity when villain bets `betAmount` into `potBeforeBet`.
    nonisolated static func calculatePotOdds(
        potBeforeBet: Double,
        betAmount: Double
    ) -> PotOddsCalculationResult {
        let pot = max(potBeforeBet, 0)
        let bet = max(betAmount, 0.01)
        let potAfterVillainBet = pot + bet
        let totalPotAfterCall = pot + 2.0 * bet
        let requiredEquity = bet / totalPotAfterCall
        let oddsToOne = potAfterVillainBet / bet

        var minFlopOuts = 1
        while minFlopOuts < 22 && hitAtLeastOne(targetCards: minFlopOuts, drawCount: 2, deckSize: 47) < requiredEquity {
            minFlopOuts += 1
        }
        var minTurnOuts = 1
        while minTurnOuts < 22 && (Double(minTurnOuts) / 46.0) < requiredEquity {
            minTurnOuts += 1
        }

        return PotOddsCalculationResult(
            potBeforeBet: pot,
            betAmount: bet,
            totalPotAfterCall: totalPotAfterCall,
            requiredEquity: requiredEquity,
            oddsToOne: oddsToOne,
            minFlopOuts: minFlopOuts,
            minTurnOuts: minTurnOuts
        )
    }

    nonisolated static func formatOddsAgainst(_ probability: Double) -> String {
        guard probability > 0.0001, probability < 0.9999 else { return "—" }
        let ratio = (1.0 - probability) / probability
        if ratio >= 10 {
            return String(format: "%.0f : 1", ratio)
        }
        return String(format: "%.1f : 1", ratio)
    }

    // MARK: - Curated Exact Reference Tables

    nonisolated static var pocketPairFlopItems: [ProbabilityReferenceItem] {
        let setOrBetterFlop = hitAtLeastOne(targetCards: 2, drawCount: 3, deckSize: 50) // 11.76%
        let quadsFlop = combination(48, 1) / combination(50, 3)                         // 0.24%
        let setOrBetterRiver = hitAtLeastOne(targetCards: 2, drawCount: 5, deckSize: 50) // 19.18%
        let kkSeesA = hitAtLeastOne(targetCards: 4, drawCount: 3, deckSize: 50)          // 22.55%
        let qqSeesAK = hitAtLeastOne(targetCards: 8, drawCount: 3, deckSize: 50)         // 41.43%
        let jjSeesAKQ = hitAtLeastOne(targetCards: 12, drawCount: 3, deckSize: 50)       // 56.96%

        return [
            ProbabilityReferenceItem(
                id: "pair_set_flop",
                title: "手里对翻牌中 Set（或以上）",
                detail: "含暗三、葫芦、暗四条，常见设套赔率基准",
                probability: setOrBetterFlop,
                ratioText: formatOddsAgainst(setOrBetterFlop),
                highlight: true
            ),
            ProbabilityReferenceItem(
                id: "pair_set_river",
                title: "手里对河牌前中 Set（5 张公牌）",
                detail: "打到摊牌全看 5 张公共牌的累计概率",
                probability: setOrBetterRiver,
                ratioText: formatOddsAgainst(setOrBetterRiver),
                highlight: false
            ),
            ProbabilityReferenceItem(
                id: "pair_quads_flop",
                title: "手里对翻牌直接中金刚（Quads）",
                detail: "两张补牌同时落在翻牌上",
                probability: quadsFlop,
                ratioText: formatOddsAgainst(quadsFlop),
                highlight: false
            ),
            ProbabilityReferenceItem(
                id: "kk_sees_a",
                title: "KK 翻牌见到 A",
                detail: "剩余 50 张牌中 4 张 A 至少出 1 张",
                probability: kkSeesA,
                ratioText: formatOddsAgainst(kkSeesA),
                highlight: false
            ),
            ProbabilityReferenceItem(
                id: "qq_sees_ak",
                title: "QQ 翻牌见到 A 或 K",
                detail: "8 张盖帽牌至少出 1 张",
                probability: qqSeesAK,
                ratioText: formatOddsAgainst(qqSeesAK),
                highlight: false
            ),
            ProbabilityReferenceItem(
                id: "jj_sees_akq",
                title: "JJ 翻牌见到 A / K / Q",
                detail: "超半数翻牌面会出现比 JJ 更高的公牌",
                probability: jjSeesAKQ,
                ratioText: formatOddsAgainst(jjSeesAKQ),
                highlight: false
            )
        ]
    }

    nonisolated static var nonPairAndPreflopItems: [ProbabilityReferenceItem] {
        let hitPairOrBetter = hitAtLeastOne(targetCards: 6, drawCount: 3, deckSize: 50) // 32.43%
        let suitedFlopFlush = combination(11, 3) / combination(50, 3)                   // 0.84%
        let suitedFlopFlushDraw = (combination(11, 2) * combination(39, 1)) / combination(50, 3) // 10.94%
        let backdoorFlush = (10.0 / 47.0) * (9.0 / 46.0)                                // 4.16%
        let dealtAA = 6.0 / combination(52, 2)                                          // 0.45%
        let dealtAnyPair = (13.0 * 6.0) / combination(52, 2)                            // 5.88%

        return [
            ProbabilityReferenceItem(
                id: "nonpair_hit_flop",
                title: "非对子（如 AK）翻牌至少中一对",
                detail: "约 1/3 的翻牌会命中一对、两对或三条",
                probability: hitPairOrBetter,
                ratioText: formatOddsAgainst(hitPairOrBetter),
                highlight: true
            ),
            ProbabilityReferenceItem(
                id: "suited_flush_draw",
                title: "同花起手牌翻牌听花（4 张同花）",
                detail: "翻牌正好来 2 张同花色进入买花听牌",
                probability: suitedFlopFlushDraw,
                ratioText: formatOddsAgainst(suitedFlopFlushDraw),
                highlight: false
            ),
            ProbabilityReferenceItem(
                id: "suited_flop_flush",
                title: "同花起手牌翻牌直接成花",
                detail: "翻牌 3 张全部同花色",
                probability: suitedFlopFlush,
                ratioText: formatOddsAgainst(suitedFlopFlush),
                highlight: false
            ),
            ProbabilityReferenceItem(
                id: "backdoor_flush",
                title: "后门买花（转牌+河牌连中两张）",
                detail: "翻牌仅 3 张同花，需转河连续来花（≈ 1.5 Outs）",
                probability: backdoorFlush,
                ratioText: formatOddsAgainst(backdoorFlush),
                highlight: false
            ),
            ProbabilityReferenceItem(
                id: "preflop_any_pair",
                title: "起手发到任意口袋对",
                detail: "平均每 17 手牌拿到 1 次口袋对",
                probability: dealtAnyPair,
                ratioText: formatOddsAgainst(dealtAnyPair),
                highlight: false
            ),
            ProbabilityReferenceItem(
                id: "preflop_aa",
                title: "起手发到 AA",
                detail: "52 张牌共 1,326 组合，AA 占 6 组",
                probability: dealtAA,
                ratioText: formatOddsAgainst(dealtAA),
                highlight: false
            )
        ]
    }

    nonisolated static var commonDraws: [DrawReferenceItem] {
        let specs: [(id: String, name: String, subtitle: String, outs: Int)] = [
            ("flush_draw", "翻牌买花（同花听牌）", "手里 2 张 + 翻牌 2 张同花色", 9),
            ("oesd", "两头顺子听牌（OESD）", "两端各 4 张补牌", 8),
            ("gutshot", "卡顺听牌（Gutshot）", "仅缺中间 1 个点数", 4),
            ("flush_oesd", "同花 + 两头顺（超级听牌）", "翻牌到河牌胜率超 54%", 15),
            ("flush_gutshot", "同花 + 卡顺", "9 张同花 + 3 张非同花卡顺", 12),
            ("two_overcards", "两张高牌（如 AK 没中）", "6 张补牌中顶对", 6),
            ("pair_to_trips_2p", "一对买三条或两对", "2 张三条 + 3 张两对", 5),
            ("set_to_boat_flop", "暗三买葫芦 / 金刚（翻牌）", "翻牌 7 补牌，转牌后变 10 补牌", 7)
        ]

        return specs.map { spec in
            let calc = calculateOuts(spec.outs)
            // Note: Set-to-full-house has 7 outs on turn, then 10 outs on river if turn misses (board pairs on turn or river).
            let exactFlopToRiver: Double
            if spec.id == "set_to_boat_flop" {
                // Exact: 1 - (miss turn: 40/47) * (miss river: 36/46) = 33.40%
                exactFlopToRiver = 1.0 - (40.0 / 47.0) * (36.0 / 46.0)
            } else {
                exactFlopToRiver = calc.flopToRiver
            }
            return DrawReferenceItem(
                id: spec.id,
                name: spec.name,
                subtitle: spec.subtitle,
                outs: spec.outs,
                flopToTurn: calc.flopToTurn,
                flopToRiver: exactFlopToRiver,
                turnToRiver: spec.id == "set_to_boat_flop" ? (10.0 / 46.0) : calc.turnToRiver
            )
        }
    }

    /// Exact preflop heads-up all-in equity benchmarks (splitting ties 50/50).
    nonisolated static var aaMatchups: [MatchupReferenceItem] {
        [
            MatchupReferenceItem(
                id: "aa_vs_kk",
                group: "AA 对阵不同牌型",
                heroHand: "AA",
                villainHand: "KK",
                tag: "大对压制小对",
                heroEquity: 0.8195,
                villainEquity: 0.1805
            ),
            MatchupReferenceItem(
                id: "aa_vs_77",
                group: "AA 对阵不同牌型",
                heroHand: "AA",
                villainHand: "77",
                tag: "压制中小口袋对",
                heroEquity: 0.8040,
                villainEquity: 0.1960
            ),
            MatchupReferenceItem(
                id: "aa_vs_aks",
                group: "AA 对阵不同牌型",
                heroHand: "AA",
                villainHand: "AKs",
                tag: "阻挡一张 A · 同花",
                heroEquity: 0.8786,
                villainEquity: 0.1214
            ),
            MatchupReferenceItem(
                id: "aa_vs_ako",
                group: "AA 对阵不同牌型",
                heroHand: "AA",
                villainHand: "AKo",
                tag: "重度压制 · 杂色",
                heroEquity: 0.9320,
                villainEquity: 0.0680
            ),
            MatchupReferenceItem(
                id: "aa_vs_76s",
                group: "AA 对阵不同牌型",
                heroHand: "AA",
                villainHand: "76s",
                tag: "最抗 AA 的同花连张",
                heroEquity: 0.7720,
                villainEquity: 0.2280
            ),
            MatchupReferenceItem(
                id: "aa_vs_jts",
                group: "AA 对阵不同牌型",
                heroHand: "AA",
                villainHand: "JTs",
                tag: "高同花连张",
                heroEquity: 0.7950,
                villainEquity: 0.2050
            ),
            MatchupReferenceItem(
                id: "aa_vs_kqo",
                group: "AA 对阵不同牌型",
                heroHand: "AA",
                villainHand: "KQo",
                tag: "杂色双高牌",
                heroEquity: 0.8750,
                villainEquity: 0.1250
            ),
            MatchupReferenceItem(
                id: "aa_vs_72o",
                group: "AA 对阵不同牌型",
                heroHand: "AA",
                villainHand: "72o",
                tag: "最弱杂色起手牌",
                heroEquity: 0.8820,
                villainEquity: 0.1180
            )
        ]
    }

    nonisolated static var classicMatchups: [MatchupReferenceItem] {
        [
            MatchupReferenceItem(
                id: "kk_vs_ako",
                group: "其他高频翻前全下",
                heroHand: "KK",
                villainHand: "AKo",
                tag: "大对 vs 单高牌杂色",
                heroEquity: 0.6990,
                villainEquity: 0.3010
            ),
            MatchupReferenceItem(
                id: "kk_vs_aks",
                group: "其他高频翻前全下",
                heroHand: "KK",
                villainHand: "AKs",
                tag: "大对 vs 单高牌同花",
                heroEquity: 0.6590,
                villainEquity: 0.3410
            ),
            MatchupReferenceItem(
                id: "qq_vs_ako",
                group: "其他高频翻前全下",
                heroHand: "QQ",
                villainHand: "AKo",
                tag: "经典跑马（偏优）",
                heroEquity: 0.5680,
                villainEquity: 0.4320
            ),
            MatchupReferenceItem(
                id: "qq_vs_aks",
                group: "其他高频翻前全下",
                heroHand: "QQ",
                villainHand: "AKs",
                tag: "标准五五开跑马",
                heroEquity: 0.5390,
                villainEquity: 0.4610
            ),
            MatchupReferenceItem(
                id: "ak_vs_aq",
                group: "其他高频翻前全下",
                heroHand: "AKo",
                villainHand: "AQo",
                tag: "踢脚压制（Dominated）",
                heroEquity: 0.7450,
                villainEquity: 0.2550
            ),
            MatchupReferenceItem(
                id: "aks_vs_jts",
                group: "其他高频翻前全下",
                heroHand: "AKs",
                villainHand: "JTs",
                tag: "双高同花 vs 低同花连张",
                heroEquity: 0.6220,
                villainEquity: 0.3780
            )
        ]
    }

    nonisolated static var potSizingBenchmarks: [(label: String, multiplier: Double)] {
        [
            ("1/4 池", 0.25),
            ("1/3 池", 1.0 / 3.0),
            ("1/2 池", 0.5),
            ("2/3 池", 2.0 / 3.0),
            ("3/4 池", 0.75),
            ("满池", 1.0),
            ("1.5x 超池", 1.5),
            ("2x 超池", 2.0)
        ]
    }
}
