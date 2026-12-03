import Foundation

nonisolated struct PlanningEntry: Decodable, Identifiable, Sendable {
    struct Reason: Decodable, Hashable, Sendable {
        enum Kind: String, Decodable, Sendable { case company, platform }

        let type: Kind
        let id: Int
        let name: String
    }

    let game: Game
    let date: Day?
    let precision: DatePrecision
    let platforms: [Platform]
    let reasons: [Reason]

    var id: String { "\(game.id) \(dateLabel)" }

    var dateLabel: String { date?.label(precision) ?? "Sans date" }

    /// « Studio suivi : FromSoftware », « Consoles suivies : PC, PS5 ».
    var reasonLabels: [String] {
        let companies = reasons.filter { $0.type == .company }.map(\.name).sorted()
        let consoles = reasons.filter { $0.type == .platform }.map(\.name).sorted()
        return [
            companies.isEmpty ? nil : "\(companies.count > 1 ? "Studios suivis" : "Studio suivi") : \(companies.joined(separator: ", "))",
            consoles.isEmpty ? nil : "\(consoles.count > 1 ? "Consoles suivies" : "Console suivie") : \(consoles.joined(separator: ", "))",
        ].compactMap(\.self)
    }
}

/// Sorties du planning, filtrées puis groupées par mois et par date.
nonisolated struct Planning: Decodable, Sendable {
    struct DayGroup: Identifiable {
        let day: Day
        /// Titre du mois, sur la première date du mois seulement.
        let month: String?
        let entries: [PlanningEntry]

        var id: Day { day }
    }

    var dated: [PlanningEntry] = []
    var toConfirm: [PlanningEntry] = []

    /// Studios puis consoles qui ont au moins une sortie.
    var reasons: [PlanningEntry.Reason] {
        Set((dated + toConfirm).flatMap(\.reasons)).sorted {
            $0.type == $1.type
                ? $0.name.localizedStandardCompare($1.name) == .orderedAscending
                : $0.type == .company
        }
    }

    func filtered(by reason: PlanningEntry.Reason?) -> Planning {
        guard let reason else { return self }
        return Planning(
            dated: dated.filter { $0.reasons.contains(reason) },
            toConfirm: toConfirm.filter { $0.reasons.contains(reason) }
        )
    }

    var days: [DayGroup] {
        let groups = Dictionary(grouping: dated.filter { $0.date != nil }) { $0.date! }
        var month = ""
        return groups.keys.sorted().map { day in
            let title = day.label(.month)
            defer { month = title }
            return DayGroup(day: day, month: title == month ? nil : title, entries: groups[day]!)
        }
    }
}

nonisolated extension Day {
    /// « Jeudi 14 », sous un titre de mois.
    var weekdayLabel: String {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = .gmt
        let names = ["Dimanche", "Lundi", "Mardi", "Mercredi", "Jeudi", "Vendredi", "Samedi"]
        let date = calendar.date(from: DateComponents(year: year, month: month, day: day))!
        return "\(names[calendar.component(.weekday, from: date) - 1]) \(day == 1 ? "1er" : String(day))"
    }
}
