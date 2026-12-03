import Foundation

nonisolated struct Platform: Codable, Hashable, Identifiable, Sendable {
    let id: Int
    let name: String
    let abbreviation: String
    let logoImageId: String

    var shortName: String { abbreviation.isEmpty ? name : abbreviation }
}

/// Jeu tel qu'il apparaît dans une liste.
nonisolated struct Game: Codable, Hashable, Identifiable, Sendable {
    let id: Int
    let name: String
    let coverImageId: String
    let firstReleaseDate: Day?
    let platforms: [Platform]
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
