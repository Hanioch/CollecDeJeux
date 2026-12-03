import Foundation
import Observation

/// Studios et consoles suivis : ils alimentent le planning.
@Observable
final class Follows {
    private nonisolated struct Answer: Decodable, Sendable {
        let companies: [Company]
        let platforms: [Platform]
    }

    private(set) var companies: [Company] = []
    private(set) var platforms: [Platform] = []
    private(set) var hasLoaded = false
    /// Dernier échec, à montrer puis à effacer.
    var error: String?
    private let api: APIClient
    private var sending: Set<Int> = []

    init(api: APIClient) {
        self.api = api
    }

    func load() async {
        do {
            let answer: Answer = try await api.get("follows")
            guard sending.isEmpty else { return }
            companies = answer.companies
            platforms = answer.platforms
            hasLoaded = true
        } catch {
            // Sans réponse, le bouton Suivre reste inactif et chaque page réessaie.
        }
    }

    func isFollowing(_ company: Company) -> Bool {
        companies.contains { $0.id == company.id }
    }

    /// Un appui pendant l'envoi est ignoré : les deux requêtes pourraient arriver dans le désordre.
    func toggle(_ company: Company) async {
        guard hasLoaded, sending.insert(company.id).inserted else { return }
        defer { sending.remove(company.id) }
        let wasFollowing = isFollowing(company)
        set(company, followed: !wasFollowing)
        do {
            try await api.send(wasFollowing ? "DELETE" : "PUT", "follows/companies/\(company.id)")
        } catch {
            set(company, followed: wasFollowing)
            self.error = error.localizedDescription
        }
    }

    private func set(_ company: Company, followed: Bool) {
        companies.removeAll { $0.id == company.id }
        if followed { companies.append(company) }
    }
}
