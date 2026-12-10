import Foundation

/// Avis sur un jeu de la collection : note sur 20, texte libre, place éventuelle dans le Top.
nonisolated struct Review: Codable, Hashable, Identifiable, Sendable {
    static let maxScore = 20
    /// Le Top se range à la main et compte au plus dix jeux.
    static let topSize = 10

    var id = UUID()
    let game: Game
    var score: Int
    var text = ""
    /// 1 pour le jeu préféré. Nil : hors du Top.
    var topRank: Int?
    var addedAt = Date.now
    var modifiedAt = Date.now

    var scoreLabel: String { "\(score)/\(Self.maxScore)" }

    /// Classement par note : la meilleure d'abord, puis la plus récente, puis le titre.
    static func byScore(_ a: Review, _ b: Review) -> Bool {
        if a.score != b.score { return a.score > b.score }
        if a.modifiedAt != b.modifiedAt { return a.modifiedAt > b.modifiedAt }
        return a.game.name.localizedStandardCompare(b.game.name) == .orderedAscending
    }
}

/// Ce que le serveur attend pour créer ou modifier un avis. Sans `top_rank`, l'avis sort du Top.
nonisolated struct ReviewUpload: Encodable, Sendable {
    let id: UUID
    let gameId: Int
    let score: Int
    let text: String
    let topRank: Int?
    let addedAt: Date
    let modifiedAt: Date

    init(_ review: Review) {
        id = review.id
        gameId = review.game.id
        score = review.score
        text = review.text
        topRank = review.topRank
        addedAt = review.addedAt
        modifiedAt = review.modifiedAt
    }
}

nonisolated struct ReviewBatch: Encodable, Sendable {
    let items: [ReviewUpload]
}
