import Foundation

struct SessionsPayloadDTO: Codable, Sendable, Equatable {
    let schemaVersion: Int
    let source: String
    let currency: String
    let generatedAt: String
    let sessions: [SessionDTO]

    enum CodingKeys: String, CodingKey {
        case schemaVersion = "schema_version"
        case source
        case currency
        case generatedAt = "generated_at"
        case sessions
    }
}

struct SessionDTO: Codable, Sendable, Equatable {
    let id: UUID
    let date: String
    let sequence: Int?
    let blinds: String
    let durationHours: Double
    let netProfit: Double
    let buyIn: Double?
    let cashOut: Double?
    let location: String
    let notes: String?

    enum CodingKeys: String, CodingKey {
        case id
        case date
        case sequence
        case blinds
        case durationHours = "duration_hours"
        case netProfit = "net_profit"
        case buyIn = "buy_in"
        case cashOut = "cash_out"
        case location
        case notes
    }
}

enum InitialSeedError: Error, LocalizedError {
    case bundledResourceMissing
    case invalidDateFormat(String)

    var errorDescription: String? {
        switch self {
        case .bundledResourceMissing:
            return "未找到内置初始数据文件 initial_sessions.json。"
        case .invalidDateFormat(let raw):
            return "战绩日期格式无效：\(raw)"
        }
    }
}

enum InitialSeedData {
    static let hasSeededKey = "poker.hasSeededInitialSessions"
    static let bundledResourceName = "initial_sessions"
    static let bundledResourceExtension = "json"

    static var hasBundledSeedFile: Bool {
        Bundle.main.url(
            forResource: bundledResourceName,
            withExtension: bundledResourceExtension
        ) != nil
    }

    static var records: [SessionRecord] {
        (try? loadBundledRecords()) ?? []
    }

    static func loadBundledRecords(bundle: Bundle = .main) throws -> [SessionRecord] {
        guard let url = bundle.url(
            forResource: bundledResourceName,
            withExtension: bundledResourceExtension
        ) else {
            throw InitialSeedError.bundledResourceMissing
        }
        let data = try Data(contentsOf: url)
        return try decodeRecords(from: data)
    }

    static func decodePayload(from data: Data) throws -> SessionsPayloadDTO {
        try JSONDecoder().decode(SessionsPayloadDTO.self, from: data)
    }

    static func decodeRecords(from data: Data) throws -> [SessionRecord] {
        let payload = try decodePayload(from: data)
        return try convert(payload.sessions)
    }

    static func convert(_ dtos: [SessionDTO]) throws -> [SessionRecord] {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone.current
        let baseCreatedAt = Date(timeIntervalSince1970: 1_780_000_000)

        return try dtos.enumerated().map { index, dto in
            let parts = dto.date.split(separator: "-").compactMap { Int($0) }
            guard parts.count == 3,
                  let date = calendar.date(from: DateComponents(
                    year: parts[0],
                    month: parts[1],
                    day: parts[2],
                    hour: 12
                  )) else {
                throw InitialSeedError.invalidDateFormat(dto.date)
            }
            let orderOffset = Double(dto.sequence ?? (index + 1)) * 60
            return SessionRecord(
                id: dto.id,
                date: date,
                createdAt: baseCreatedAt.addingTimeInterval(orderOffset),
                blinds: dto.blinds,
                durationHours: dto.durationHours,
                netProfit: dto.netProfit,
                buyIn: dto.buyIn,
                cashOut: dto.cashOut,
                location: dto.location,
                notes: dto.notes ?? ""
            )
        }
    }
}
