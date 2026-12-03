import Foundation

/// Date de sortie sans heure ni fuseau : le 19 mai reste le 19 mai partout.
nonisolated struct Day: Hashable, Comparable, Codable, Sendable {
    let year: Int
    let month: Int
    let day: Int

    init(year: Int, month: Int, day: Int) {
        self.year = year
        self.month = month
        self.day = day
    }

    init?(_ text: String) {
        let parts = text.split(separator: "-").compactMap { Int($0) }
        guard parts.count == 3, (1...12).contains(parts[1]), (1...31).contains(parts[2]) else { return nil }
        self.init(year: parts[0], month: parts[1], day: parts[2])
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        guard let day = Day(try container.decode(String.self)) else {
            throw DecodingError.dataCorruptedError(in: container, debugDescription: "Date attendue : AAAA-MM-JJ")
        }
        self = day
    }

    func encode(to encoder: Encoder) throws {
        var container = encoder.singleValueContainer()
        try container.encode(String(format: "%04d-%02d-%02d", year, month, day))
    }

    static func < (a: Day, b: Day) -> Bool {
        (a.year, a.month, a.day) < (b.year, b.month, b.day)
    }

    /// « 19 mai 2015 », « mai 2015 », « 2e trimestre 2015 », « 2015 ».
    func label(_ precision: DatePrecision = .day) -> String {
        let months = [
            "janvier", "février", "mars", "avril", "mai", "juin",
            "juillet", "août", "septembre", "octobre", "novembre", "décembre",
        ]
        switch precision {
        case .day: return "\(day == 1 ? "1er" : String(day)) \(months[month - 1]) \(year)"
        case .month: return "\(months[month - 1]) \(year)"
        case .q1: return "1er trimestre \(year)"
        case .q2: return "2e trimestre \(year)"
        case .q3: return "3e trimestre \(year)"
        case .q4: return "4e trimestre \(year)"
        case .year: return String(year)
        case .tbd: return "Date à confirmer"
        }
    }
}

nonisolated enum DatePrecision: String, Codable, Sendable {
    case day, month, year, q1, q2, q3, q4, tbd
}
