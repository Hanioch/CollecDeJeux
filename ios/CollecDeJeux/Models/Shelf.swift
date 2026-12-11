import Foundation

/// Ce que l'onglet Collection affiche : sous-onglet, console et tri appliqués à la bibliothèque.
nonisolated struct Shelf {
    enum Section: CaseIterable, Identifiable {
        case all, done, playing, todo, wishes

        var id: Self { self }

        var title: String {
            switch self {
            case .all: "Tout"
            case .done: "Finis"
            case .playing: "En cours"
            case .todo: "À faire"
            case .wishes: "Envies"
            }
        }

        var status: GameStatus? {
            switch self {
            case .done: .done
            case .playing: .playing
            case .todo: .todo
            case .all, .wishes: nil
            }
        }
    }

    enum Sort: String, CaseIterable {
        case title, added, release, score, platform

        var label: String {
            switch self {
            case .title: "Titre"
            case .added: "Date d'ajout"
            case .release: "Date de sortie"
            case .score: "Note"
            case .platform: "Console"
            }
        }
    }

    /// Un exemplaire ou une envie. Sans statut, c'est une envie.
    struct Entry: Identifiable, Hashable {
        let id: UUID
        let game: Game
        let platform: Platform
        let status: GameStatus?
        let addedAt: Date
    }

    var items: [CollectionItem]
    var wishes: [WishlistItem]
    var platformID: Int?
    /// Note de chaque jeu, par identifiant, pour le tri par note.
    var scores: [Int: Int] = [:]

    /// Consoles présentes dans la collection ou les envies.
    var platforms: [Platform] {
        let all = items.map(\.platform) + wishes.map(\.platform)
        return Dictionary(all.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first }).values
            .sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
    }

    func count(_ section: Section) -> Int { unsorted(section).count }

    func entries(_ section: Section, sort: Sort) -> [Entry] {
        unsorted(section).sorted { a, b in
            switch sort {
            case .added where a.addedAt != b.addedAt:
                return a.addedAt > b.addedAt
            case .release where a.game.firstReleaseDate != b.game.firstReleaseDate:
                // Les plus récents d'abord, les jeux sans date à la fin.
                guard let first = a.game.firstReleaseDate else { return false }
                guard let second = b.game.firstReleaseDate else { return true }
                return first > second
            case .score where scores[a.game.id] != scores[b.game.id]:
                // Les mieux notés d'abord, les jeux sans avis à la fin.
                guard let first = scores[a.game.id] else { return false }
                guard let second = scores[b.game.id] else { return true }
                return first > second
            case .platform where a.platform.id != b.platform.id:
                // Les jeux d'une même console côte à côte, consoles par ordre alphabétique.
                return a.platform.name.localizedStandardCompare(b.platform.name) == .orderedAscending
            default:
                let order = a.game.name.localizedStandardCompare(b.game.name)
                if order != .orderedSame { return order == .orderedAscending }
                if a.platform.id != b.platform.id { return a.platform.id < b.platform.id }
                return a.id.uuidString < b.id.uuidString
            }
        }
    }

    private func unsorted(_ section: Section) -> [Entry] {
        let entries = section == .wishes
            ? wishes.map { Entry(id: $0.id, game: $0.game, platform: $0.platform, status: nil, addedAt: $0.addedAt) }
            : items.filter { section.status == nil || $0.status == section.status }.map {
                Entry(id: $0.id, game: $0.game, platform: $0.platform, status: $0.status, addedAt: $0.addedAt)
            }
        return entries.filter { platformID == nil || $0.platform.id == platformID }
    }
}

/// Une barre de l'écran Statistiques.
nonisolated struct StatLine: Decodable, Hashable, Identifiable, Sendable {
    let id: Int
    let name: String
    let count: Int
}

nonisolated extension Shelf {
    var donePercent: Int {
        items.isEmpty ? 0 : Int((100 * Double(items.count { $0.status == .done }) / Double(items.count)).rounded())
    }

    var byStatus: [StatLine] {
        GameStatus.allCases.enumerated().map { index, status in
            StatLine(id: index, name: status.label, count: items.count { $0.status == status })
        }
    }

    var byPlatform: [StatLine] {
        Dictionary(grouping: items, by: \.platform.id).values
            .map { StatLine(id: $0[0].platform.id, name: $0[0].platform.name, count: $0.count) }
            .sorted { $0.count == $1.count ? $0.name < $1.name : $0.count > $1.count }
    }
}

/// « 1 jeu », « 12 jeux ».
nonisolated func counted(_ count: Int, _ singular: String, _ plural: String) -> String {
    "\(count) \(count > 1 ? plural : singular)"
}
