import Foundation
import Observation

/// Compte connecté et genres favoris.
@Observable
final class Profile {
    private nonisolated struct Answer: Decodable, Sendable {
        let email: String
        let favoriteGenreIds: [Int]
    }

    private nonisolated struct Change: Encodable, Sendable {
        let favoriteGenreIds: [Int]
    }

    private(set) var email = ""
    private(set) var genreIDs: Set<Int> = []
    private(set) var hasLoaded = false
    private(set) var loadError: String?
    private let api: APIClient

    init(api: APIClient) {
        self.api = api
    }

    func load() async {
        loadError = nil
        do {
            apply(try await api.get("me"))
        } catch {
            if !(error is CancellationError) { loadError = error.localizedDescription }
        }
    }

    func saveGenres(_ ids: Set<Int>) async throws {
        let data = try await api.send("PATCH", "me", body: Change(favoriteGenreIds: ids.sorted()))
        apply(try APIClient.decode(data))
    }

    private func apply(_ answer: Answer) {
        email = answer.email
        genreIDs = Set(answer.favoriteGenreIds)
        hasLoaded = true
    }
}
