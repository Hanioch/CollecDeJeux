import Foundation
import Observation

/// Studios et consoles suivis : ils alimentent le planning.
@Observable
final class Follows {
    private nonisolated struct Answer: Codable, Sendable {
        let companies: [Company]
        let platforms: [Platform]
    }

    private(set) var companies: [Company] = []
    private(set) var platforms: [Platform] = []
    private(set) var hasLoaded = false
    /// Échec du chargement, affiché à la place de la liste.
    private(set) var loadError: String?
    /// Change quand le serveur a enregistré un suivi : le planning se recharge.
    private(set) var revision = 0
    /// Dernier échec, à montrer puis à effacer.
    var error: String?
    private let api: APIClient
    private let store: OfflineStore
    private var sending: Set<String> = []

    init(api: APIClient, store: OfflineStore = .inMemory()) {
        self.api = api
        self.store = store
    }

    var isEmpty: Bool { companies.isEmpty && platforms.isEmpty }

    func load() async {
        guard await api.isSignedIn else { return }
        loadError = nil
        let before = revision
        do {
            let answer: Answer = try await store.get("follows", from: api)
            guard sending.isEmpty, before == revision else { return }
            companies = answer.companies
            platforms = answer.platforms
            hasLoaded = true
        } catch {
            if !(error is CancellationError) { loadError = error.localizedDescription }
        }
    }

    func isFollowing(_ company: Company) -> Bool { companies.contains { $0.id == company.id } }
    func isFollowing(_ platform: Platform) -> Bool { platforms.contains { $0.id == platform.id } }

    func toggle(_ company: Company) async {
        await toggle(company, in: \.companies, path: "follows/companies/\(company.id)")
    }

    func toggle(_ platform: Platform) async {
        await toggle(platform, in: \.platforms, path: "follows/platforms/\(platform.id)")
    }

    /// Un appui pendant l'envoi est ignoré : les deux requêtes pourraient arriver dans le désordre.
    private func toggle<Item: Identifiable>(
        _ item: Item, in list: ReferenceWritableKeyPath<Follows, [Item]>, path: String
    ) async {
        guard hasLoaded, sending.insert(path).inserted else { return }
        defer { sending.remove(path) }
        let wasFollowing = self[keyPath: list].contains { $0.id == item.id }
        func set(_ followed: Bool) {
            self[keyPath: list].removeAll { $0.id == item.id }
            if followed { self[keyPath: list].append(item) }
        }
        set(!wasFollowing)
        do {
            try await api.send(wasFollowing ? "DELETE" : "PUT", path)
            revision += 1
            let answer = Answer(companies: companies, platforms: platforms)
            if let data = try? APIClient.encoder.encode(answer) { store.write(data, key: "follows") }
        } catch {
            set(wasFollowing)
            self.error = error.localizedDescription
        }
    }
}
