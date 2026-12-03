import Foundation

nonisolated enum GameStatus: String, Codable, CaseIterable, Sendable {
    case done = "fini"
    case playing = "en_cours"
    case todo = "a_faire"

    /// Libellé de l'onglet Collection.
    var label: String {
        switch self {
        case .done: "Fini"
        case .playing: "En cours"
        case .todo: "À faire"
        }
    }

    /// Sur la fiche jeu, le même statut « à faire » se dit « Pas commencé ».
    var gameLabel: String { self == .todo ? "Pas commencé" : label }

    var icon: String {
        switch self {
        case .done: "checkmark"
        case .playing: "play"
        case .todo: "circle.dashed"
        }
    }
}

nonisolated enum GameFormat: String, Codable, CaseIterable, Sendable {
    case physical = "physique"
    case digital

    var label: String { self == .physical ? "Physique" : "Digital" }
}

/// Un exemplaire possédé.
nonisolated struct CollectionItem: Codable, Hashable, Identifiable, Sendable {
    static let standardEdition = "Standard"

    var id = UUID()
    let game: Game
    var platform: Platform
    var format: GameFormat
    var edition = standardEdition
    var status: GameStatus
    var addedAt = Date.now
    var modifiedAt = Date.now
}

nonisolated struct WishlistItem: Codable, Hashable, Identifiable, Sendable {
    var id = UUID()
    let game: Game
    let platform: Platform
    var addedAt = Date.now
    var modifiedAt = Date.now
}

/// Ce que le serveur attend pour créer ou modifier une ligne.
nonisolated struct ItemUpload: Encodable, Sendable {
    let id: UUID
    let gameId: Int
    let platformId: Int
    let addedAt: Date
    let modifiedAt: Date
    var format: GameFormat?
    var edition: String?
    var status: GameStatus?

    init(_ item: CollectionItem) {
        id = item.id
        gameId = item.game.id
        platformId = item.platform.id
        addedAt = item.addedAt
        modifiedAt = item.modifiedAt
        format = item.format
        edition = item.edition
        status = item.status
    }

    init(_ wish: WishlistItem) {
        id = wish.id
        gameId = wish.game.id
        platformId = wish.platform.id
        addedAt = wish.addedAt
        modifiedAt = wish.modifiedAt
    }
}

nonisolated struct ItemBatch: Encodable, Sendable {
    let items: [ItemUpload]
}
