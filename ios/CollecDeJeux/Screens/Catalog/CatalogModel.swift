import Foundation
import Observation

/// Jeux d'un studio ou d'une licence, avec la sélection.
@Observable
final class CatalogModel {
    private nonisolated struct Answer: Decodable, Sendable {
        let developer: Bool?
        let publisher: Bool?
        let games: [Game]
    }

    private(set) var games: [Game] = []
    /// « Développeur et éditeur ». Nil pour une licence.
    private(set) var role: String?
    private(set) var hasLoaded = false
    private(set) var error: String?
    var selection: Set<Int> = []
    private let api: APIClient
    private let path: String

    init(api: APIClient, path: String) {
        self.api = api
        self.path = path
    }

    func load() async {
        error = nil
        do {
            let answer: Answer = try await api.get(path)
            games = answer.games
            role = switch (answer.developer ?? false, answer.publisher ?? false) {
            case (true, true): "Développeur et éditeur"
            case (true, false): "Développeur"
            case (false, true): "Éditeur"
            case (false, false): nil
            }
            hasLoaded = true
        } catch {
            if !(error is CancellationError) { self.error = error.localizedDescription }
        }
    }

    var selectedGames: [Game] { games.filter { selection.contains($0.id) } }

    func toggle(_ game: Game) {
        if selection.remove(game.id) == nil { selection.insert(game.id) }
    }

    /// Laisse de côté les jeux déjà possédés : on peut toujours les cocher un par un.
    func selectAll(except owned: Set<Int>) {
        selection.formUnion(games.map(\.id).filter { !owned.contains($0) })
    }
}
