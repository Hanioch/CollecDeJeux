import Foundation

/// Tier list de jeux choisis dans la collection : cinq rangs, du meilleur au moins bon, renommables.
/// Les jeux choisis mais pas encore placés sont « à classer ».
nonisolated struct TierList: Codable, Hashable, Identifiable, Sendable {
    nonisolated struct Tier: Codable, Hashable, Sendable {
        var name: String
        var games: [Game] = []
    }

    static let defaultNames = ["S", "A", "B", "C", "D"]
    static let maxNameLength = 30
    static let maxTitleLength = 100

    var id = UUID()
    var title: String
    var tiers: [Tier] = defaultNames.map { Tier(name: $0) }
    var unranked: [Game] = []
    var addedAt = Date.now
    var modifiedAt = Date.now

    /// Jeux placés dans un rang.
    var rankedCount: Int { tiers.reduce(0) { $0 + $1.games.count } }
    /// Tous les jeux choisis, placés ou non.
    var games: [Game] { tiers.flatMap(\.games) + unranked }

    /// Rang du jeu, ou nil s'il est à classer ou absent de la liste.
    func tier(of gameID: Int) -> Int? {
        tiers.firstIndex { $0.games.contains { $0.id == gameID } }
    }

    /// Place le jeu dans un rang (nil : à classer), avant `before` s'il y est, sinon à la fin.
    mutating func move(_ game: Game, to tier: Int?, before: Int? = nil) {
        guard game.id != before else { return }
        remove(game.id)
        if let tier, tiers.indices.contains(tier) {
            let position = before.flatMap { id in tiers[tier].games.firstIndex { $0.id == id } } ?? tiers[tier].games.endIndex
            tiers[tier].games.insert(game, at: position)
        } else {
            let position = before.flatMap { id in unranked.firstIndex { $0.id == id } } ?? unranked.endIndex
            unranked.insert(game, at: position)
        }
    }

    /// Sort le jeu de la liste.
    mutating func remove(_ gameID: Int) {
        for index in tiers.indices { tiers[index].games.removeAll { $0.id == gameID } }
        unranked.removeAll { $0.id == gameID }
    }

    /// Garde exactement ces jeux : les nouveaux arrivent à classer, les autres gardent leur place.
    mutating func select(_ chosen: [Game]) {
        let ids = Set(chosen.map(\.id))
        let present = Set(games.map(\.id))
        for game in games where !ids.contains(game.id) { remove(game.id) }
        unranked += chosen.filter { !present.contains($0.id) }
    }

    /// Retire les jeux qui ne sont plus dans la collection.
    func keeping(_ owned: Set<Int>) -> TierList {
        var copy = self
        for index in copy.tiers.indices { copy.tiers[index].games.removeAll { !owned.contains($0.id) } }
        copy.unranked.removeAll { !owned.contains($0.id) }
        return copy
    }
}

/// Ce que le serveur attend : les jeux par identifiant.
nonisolated struct TierListUpload: Encodable, Sendable {
    nonisolated struct Tier: Encodable, Sendable {
        let name: String
        let gameIds: [Int]
    }

    let id: UUID
    let title: String
    let tiers: [Tier]
    let unrankedIds: [Int]
    let addedAt: Date
    let modifiedAt: Date

    init(_ list: TierList) {
        id = list.id
        title = list.title
        tiers = list.tiers.map { Tier(name: $0.name, gameIds: $0.games.map(\.id)) }
        unrankedIds = list.unranked.map(\.id)
        addedAt = list.addedAt
        modifiedAt = list.modifiedAt
    }
}

nonisolated struct TierListBatch: Encodable, Sendable {
    let items: [TierListUpload]
}
