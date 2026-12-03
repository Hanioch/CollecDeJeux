import Foundation
import Observation
import SwiftData

/// Réponse ou état gardé sur l'iPhone, en JSON.
@Model
final class StoredDocument {
    @Attribute(.unique) var key: String
    var data: Data

    init(key: String, data: Data) {
        self.key = key
        self.data = data
    }
}

/// Données du compte lisibles sans réseau. Vidé quand le compte change.
@Observable
final class OfflineStore {
    /// À garder : le contexte seul ne retient pas son conteneur.
    private let container: ModelContainer
    private var context: ModelContext { container.mainContext }

    init(container: ModelContainer) {
        self.container = container
    }

    static func inMemory() -> OfflineStore {
        OfflineStore(container: try! ModelContainer(
            for: StoredDocument.self, configurations: ModelConfiguration(isStoredInMemoryOnly: true)
        ))
    }

    func data(_ key: String) -> Data? { find(key)?.data }

    func write(_ data: Data, key: String) {
        if let found = find(key) {
            found.data = data
        } else {
            context.insert(StoredDocument(key: key, data: data))
        }
        try? context.save()
    }

    func clear() {
        // Un par un : la suppression groupée laisse en mémoire les objets déjà lus.
        for document in (try? context.fetch(FetchDescriptor<StoredDocument>())) ?? [] { context.delete(document) }
        try? context.save()
    }

    /// Garde les données si le même compte revient, les efface sinon.
    func open(for account: String) {
        if data("account") != Data(account.utf8) {
            clear()
            write(Data(account.utf8), key: "account")
        }
    }

    private func find(_ key: String) -> StoredDocument? {
        try? context.fetch(FetchDescriptor<StoredDocument>(predicate: #Predicate { $0.key == key })).first
    }

    // MARK: - Réponses du serveur

    /// Dernière réponse connue, sans réseau.
    func answer<Value: Decodable>(_ path: String) -> Value? {
        data(path).flatMap { try? APIClient.decode($0) }
    }

    /// Lit le serveur et garde la réponse. S'il ne répond pas, rend la dernière connue.
    func get<Value: Decodable & Sendable>(_ path: String, from api: APIClient) async throws -> Value {
        do {
            let data = try await api.send("GET", path)
            let value: Value = try APIClient.decode(data)
            write(data, key: path)
            return value
        } catch let error as APIError where error.isTemporary {
            guard let value: Value = answer(path) else { throw error }
            return value
        }
    }
}
