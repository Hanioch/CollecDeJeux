import Foundation
import Observation

private nonisolated struct CompanyResults: Decodable, Sendable {
    let results: [Company]
}

@Observable
final class SearchModel {
    enum Mode: String, CaseIterable { case games = "Jeux", genres = "Genre", companies = "Studio", profiles = "Profil" }

    var mode = Mode.games
    /// Chaque mode garde son texte : « zelda » n'a pas de sens parmi les genres.
    var text: String {
        get { texts[mode, default: ""] }
        set { texts[mode] = newValue }
    }
    let pager = GamePager()
    private(set) var companies: [Company] = []
    private(set) var genres: [Tag] = []
    private(set) var isLoading = false
    private(set) var hasSearchedCompanies = false
    private(set) var error: String?
    private var texts: [Mode: String] = [:]
    private let api: APIClient
    private let delay: Duration
    private var lastGameQuery = ""

    init(api: APIClient, delay: Duration = .milliseconds(350)) {
        self.api = api
        self.delay = delay
    }

    /// Ce qui déclenche une nouvelle recherche. Les genres sont filtrés sur l'iPhone.
    var trigger: String { mode == .genres || mode == .profiles ? mode.rawValue : "\(mode.rawValue) \(query)" }
    var query: String { text.trimmingCharacters(in: .whitespacesAndNewlines) }

    var filteredGenres: [Tag] {
        query.isEmpty ? genres : genres.filter { $0.name.localizedStandardContains(query) }
    }

    /// Attend une pause dans la frappe. La vue annule l'appel précédent.
    func search() async {
        error = nil
        isLoading = false
        if mode == .genres { return await loadGenres() }
        // Pas de recherche côté serveur : un profil s'ouvre par son pseudo exact.
        if mode == .profiles { return }
        guard !query.isEmpty else {
            lastGameQuery = ""
            pager.reset()
            companies = []
            hasSearchedCompanies = false
            return
        }
        do { try await Task.sleep(for: delay) } catch { return }
        if mode == .games {
            await searchGames()
        } else {
            await searchCompanies()
        }
    }

    private func searchGames() async {
        // Retour depuis un autre onglet ou mode : les résultats sont déjà là.
        guard query != lastGameQuery || pager.error != nil else { return }
        lastGameQuery = query
        pager.reset { [api, query] page in
            try await api.get("search/games", query: ["q": query, "page": String(page)])
        }
        await pager.loadMore()
        if !pager.hasLoaded, pager.error == nil { lastGameQuery = "" }
    }

    private func searchCompanies() async {
        await load {
            let answer: CompanyResults = try await self.api.get("search/companies", query: ["q": self.query])
            self.companies = answer.results
            self.hasSearchedCompanies = true
        }
    }

    private func loadGenres() async {
        guard genres.isEmpty else { return }
        await load { self.genres = try await self.api.get("genres") }
    }

    private func load(_ action: () async throws -> Void) async {
        isLoading = true
        do {
            try await action()
            isLoading = false
        } catch {
            // Annulé : la recherche suivante a déjà repris la main.
            guard !(error is CancellationError) else { return }
            isLoading = false
            self.error = error.localizedDescription
        }
    }
}
