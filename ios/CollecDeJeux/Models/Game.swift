import Foundation

nonisolated struct Platform: Codable, Hashable, Identifiable, Sendable {
    let id: Int
    let name: String
    let abbreviation: String
    let logoImageId: String

    var shortName: String { abbreviation.isEmpty ? name : abbreviation }

    /// Identifiants IGDB : Switch 2, Switch, PS5, PS4, Xbox Series, Xbox One, PC.
    static let current = [508, 130, 167, 48, 169, 49, 6]
}

/// Jeu tel qu'il apparaît dans une liste.
nonisolated struct Game: Codable, Hashable, Identifiable, Sendable {
    let id: Int
    let name: String
    let coverImageId: String
    let firstReleaseDate: Day?
    let platforms: [Platform]
    /// Seulement dans les Nouveautés, où la date exacte compte.
    var releasePrecision: DatePrecision?

    /// « 19 mai 2015 » dans les Nouveautés, « 2015 » ailleurs.
    var releaseLabel: String? { firstReleaseDate?.label(releasePrecision ?? .year) }
}

nonisolated struct Page<Item: Decodable & Sendable>: Decodable, Sendable {
    let results: [Item]
    let nextPage: Int?
}

/// Genre ou thème, déjà en français.
nonisolated struct Tag: Codable, Hashable, Identifiable, Sendable {
    let id: Int
    let name: String
}

nonisolated struct Company: Codable, Hashable, Identifiable, Sendable {
    let id: Int
    let name: String
    let logoImageId: String
}

/// Fiche complète.
nonisolated struct GameDetail: Decodable, Sendable {
    struct Release: Decodable, Sendable {
        let date: Day
        let precision: DatePrecision
    }

    struct Hours: Decodable, Sendable {
        let main: Int?
        let normal: Int?
        let complete: Int?
    }

    struct Franchise: Decodable, Hashable, Sendable {
        let id: Int
        let name: String
    }

    let id: Int
    let name: String
    let coverImageId: String
    let firstReleaseDate: Day?
    let platforms: [Platform]
    let developers: [Company]
    let publishers: [Company]
    let genres: [Tag]
    let franchise: Franchise?
    let release: Release?
    let hours: Hours?
    let editions: [String]
    let summaryEn: String

    var game: Game {
        Game(id: id, name: name, coverImageId: coverImageId, firstReleaseDate: firstReleaseDate, platforms: platforms)
    }
}
