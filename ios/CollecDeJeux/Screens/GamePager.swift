import Foundation
import Observation

/// Liste de jeux chargée page par page.
@Observable
final class GamePager {
    private(set) var games: [Game] = []
    private(set) var isLoading = false
    private(set) var error: String?
    private(set) var hasLoaded = false
    private var nextPage: Int? = 1
    /// Change à chaque nouvelle liste : une réponse en retard est ignorée.
    private var generation = 0
    private var fetch: (Int) async throws -> Page<Game>

    init(fetch: @escaping (Int) async throws -> Page<Game> = { _ in Page(results: [], nextPage: nil) }) {
        self.fetch = fetch
    }

    func reset(fetch: ((Int) async throws -> Page<Game>)? = nil) {
        if let fetch { self.fetch = fetch }
        generation += 1
        games = []
        error = nil
        hasLoaded = false
        isLoading = false
        nextPage = 1
    }

    func loadMore() async {
        guard !isLoading, let page = nextPage else { return }
        let current = generation
        isLoading = true
        error = nil
        do {
            let result = try await fetch(page)
            guard current == generation else { return }
            // Le classement peut bouger entre deux pages : pas de doublon.
            let known = Set(games.map(\.id))
            games += result.results.filter { !known.contains($0.id) }
            nextPage = result.nextPage
            hasLoaded = true
        } catch {
            guard current == generation else { return }
            if !(error is CancellationError) { self.error = error.localizedDescription }
        }
        isLoading = false
    }

    /// À appeler quand une ligne apparaît : charge la suite avant la fin.
    func loadMoreIfNeeded(after game: Game) async {
        guard error == nil, games.suffix(8).contains(where: { $0.id == game.id }) else { return }
        await loadMore()
    }
}
