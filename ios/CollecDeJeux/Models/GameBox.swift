import Foundation

/// Une boîte à montrer en 3D : un exemplaire, une envie, ou un jeu qu'on n'a pas.
nonisolated struct GameBox: Identifiable, Hashable, Sendable {
    let game: Game
    let platform: Platform
    var copy: CollectionItem?
    var isWished = false

    var id: String { "\(game.id)-\(platform.id)-\(copy?.id.uuidString ?? "")" }

    /// Dans le menu : l'édition distingue deux exemplaires de la même console.
    var label: String { copy.map { "\(platform.name), \($0.edition)" } ?? platform.name }

    /// Les exemplaires et les envies. Sans rien, toutes les consoles du jeu.
    static func choices(for game: Game, copies: [CollectionItem], wishes: [WishlistItem]) -> [GameBox] {
        let mine = copies.map { GameBox(game: game, platform: $0.platform, copy: $0) }
            + wishes.map { GameBox(game: game, platform: $0.platform, isWished: true) }
        return mine.isEmpty ? game.platforms.map { GameBox(game: game, platform: $0) } : mine
    }
}
