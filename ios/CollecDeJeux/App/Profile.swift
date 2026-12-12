import Foundation
import Observation

/// Compte connecté : pseudo, genres favoris et réglages du profil public.
@Observable
final class Profile {
    private nonisolated struct Answer: Decodable, Sendable {
        let email: String
        let handle: String?
        let handleChangeAvailableAt: Date?
        let favoriteGenreIds: [Int]
        let isPublic: Bool?
        let showReviews: Bool?
        let showTierLists: Bool?
        let showCollection: Bool?
        let rulesAccepted: Bool?
        let publicSuspended: Bool?
    }

    private nonisolated struct GenresChange: Encodable, Sendable {
        let favoriteGenreIds: [Int]
    }

    private nonisolated struct HandleChange: Encodable, Sendable {
        let handle: String
    }

    /// Ce que le profil public montre.
    nonisolated struct Visibility: Codable, Equatable, Sendable {
        var isPublic = false
        var showReviews = true
        var showTierLists = true
        var showCollection = false
        /// Envoyé une fois, quand l'utilisateur rend son profil public après avoir lu les règles.
        var acceptRules: Bool?
    }

    private(set) var email = ""
    /// Nil tant qu'aucun pseudo n'est choisi, ou après un retrait par la modération.
    private(set) var handle: String?
    /// Nil quand le pseudo peut être changé tout de suite (un changement tous les 30 jours).
    private(set) var handleChangeAvailableAt: Date?
    private(set) var genreIDs: Set<Int> = []
    private(set) var visibility = Visibility()
    private(set) var rulesAccepted = false
    private(set) var publicSuspended = false
    private(set) var hasLoaded = false
    private(set) var loadError: String?
    private let api: APIClient
    private let store: OfflineStore

    init(api: APIClient, store: OfflineStore = .inMemory()) {
        self.api = api
        self.store = store
    }

    func load() async {
        guard await api.isSignedIn else { return }
        loadError = nil
        do {
            apply(try await store.get("me", from: api))
        } catch {
            if !(error is CancellationError) { loadError = error.localizedDescription }
        }
    }

    func saveGenres(_ ids: Set<Int>) async throws {
        try await update(GenresChange(favoriteGenreIds: ids.sorted()))
    }

    func saveHandle(_ handle: String) async throws {
        try await update(HandleChange(handle: handle))
    }

    func saveVisibility(_ visibility: Visibility) async throws {
        try await update(visibility)
    }

    private func update(_ change: some Encodable & Sendable) async throws {
        let data = try await api.send("PATCH", "me", body: change)
        apply(try APIClient.decode(data))
        store.write(data, key: "me")
    }

    private func apply(_ answer: Answer) {
        email = answer.email
        handle = answer.handle
        handleChangeAvailableAt = answer.handleChangeAvailableAt.flatMap { $0 > .now ? $0 : nil }
        genreIDs = Set(answer.favoriteGenreIds)
        visibility = Visibility(
            isPublic: answer.isPublic ?? false,
            showReviews: answer.showReviews ?? true,
            showTierLists: answer.showTierLists ?? true,
            showCollection: answer.showCollection ?? false
        )
        rulesAccepted = answer.rulesAccepted ?? false
        publicSuspended = answer.publicSuspended ?? false
        hasLoaded = true
    }
}
