import Foundation

enum CSVExporter {
    static func generateCSV(from sessions: [SessionRecord]) -> String {
        let series = PokerAnalyticsEngine.cumulativeSeries(for: sessions)
        var lines: [String] = [
            "日期,月份,底分档位,时长(小时),单场净积分,总初始分,总结算分,地点,备注,时均得分,累计净积分,累计时长(小时),累计时均,胜负"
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
            .appendingPathComponent("EVPlus战绩导出-\(dateStamp).csv")
        try csv.write(to: url, atomically: true, encoding: .utf8)
        return url
    }

    nonisolated private static func formatNumber(_ value: Double) -> String {
        if abs(value.rounded() - value) < 0.001 {
            return "\(Int(value.rounded()))"
        }
        return String(format: "%.2f", value)
    }

    nonisolated private static func escapeCSV(_ value: String) -> String {
        if value.contains(",") || value.contains("\"") || value.contains("\n") {
            let escaped = value.replacingOccurrences(of: "\"", with: "\"\"")
            return "\"\(escaped)\""
        }
        return value
    }
}
