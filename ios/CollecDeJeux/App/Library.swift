import Foundation
import Observation

/// Collection et envies. L'écran change tout de suite ; si l'envoi échoue, il revient en arrière.
@Observable
final class Library {
    private(set) var items: [CollectionItem] = []
    private(set) var wishes: [WishlistItem] = []
    private(set) var hasLoaded = false
    /// Dernier échec, à montrer puis à effacer.
    var error: String?
    private let api: APIClient
    /// Échec du premier chargement, affiché à la place de la collection.
    private(set) var loadError: String?
    /// Compte les débuts et fins d'envoi : une réponse lue pendant un envoi est relue.
    private var changes = 0
    private var isSending = 0
    private var isLoading = false

    init(api: APIClient) {
        self.api = api
    }

    func load() async {
        guard !isLoading else { return }
        isLoading = true
        defer { isLoading = false }
        loadError = nil
        do {
            while true {
                let before = changes
                async let items: [CollectionItem] = api.get("collection")
                async let wishes: [WishlistItem] = api.get("wishlist")
                let loaded = try await (items, wishes)
                if before == changes, isSending == 0 {
                    (self.items, self.wishes) = loaded
                    hasLoaded = true
                    return
                }
                try await Task.sleep(for: .milliseconds(300))
            }
        } catch is CancellationError {
        } catch {
            if hasLoaded { self.error = error.localizedDescription } else { loadError = error.localizedDescription }
        }
    }

    func copies(of game: Game) -> [CollectionItem] {
        items.filter { $0.game.id == game.id }.sorted { $0.addedAt < $1.addedAt }
    }

    func wishes(for game: Game) -> [WishlistItem] {
        wishes.filter { $0.game.id == game.id }
    }

    // MARK: - Collection

    /// Ajoute ou remplace un exemplaire. Posséder un jeu retire l'envie sur la même plateforme.
    func save(_ item: CollectionItem) async {
        let previous = items.first { $0.id == item.id }
        var item = item
        item.modifiedAt = nextStamp(after: previous?.modifiedAt)
        let fulfilled = wishes.filter { $0.game.id == item.game.id && $0.platform.id == item.platform.id }
        replace(item.id, with: item)
        wishes.removeAll { fulfilled.contains($0) }
        await send {
            try await self.api.send("POST", "collection", body: ItemBatch(items: [ItemUpload(item)]))
        } undo: {
            // Un changement plus récent a déjà pris le relais : ne pas l'annuler.
            guard self.items.first(where: { $0.id == item.id }) == item else { return }
            self.replace(item.id, with: previous)
            self.wishes += fulfilled
        }
    }

    func delete(_ item: CollectionItem) async {
        guard let current = items.first(where: { $0.id == item.id }) else { return }
        replace(item.id, with: nil)
        await send {
            try await self.delete("collection", current.id, after: current.modifiedAt)
        } undo: {
            self.replace(current.id, with: current)
        }
    }

    // MARK: - Envies

    func toggleWish(_ game: Game, on platform: Platform) async {
        if let wish = wishes.first(where: { $0.game.id == game.id && $0.platform.id == platform.id }) {
            wishes.removeAll { $0.id == wish.id }
            await send {
                try await self.delete("wishlist", wish.id, after: wish.modifiedAt)
            } undo: {
                self.wishes.append(wish)
            }
        } else {
            let wish = WishlistItem(game: game, platform: platform)
            wishes.append(wish)
            await send {
                try await self.api.send("POST", "wishlist", body: ItemBatch(items: [ItemUpload(wish)]))
            } undo: {
                self.wishes.removeAll { $0.id == wish.id }
            }
        }
    }

    // MARK: - Interne

    private func replace(_ id: UUID, with item: CollectionItem?) {
        if let index = items.firstIndex(where: { $0.id == id }) {
            if let item { items[index] = item } else { items.remove(at: index) }
        } else if let item {
            items.append(item)
        }
    }

    private func delete(_ path: String, _ id: UUID, after date: Date) async throws {
        let stamp = nextStamp(after: date).formatted(Date.ISO8601FormatStyle(includingFractionalSeconds: true))
        try await api.send("DELETE", "\(path)/\(id.uuidString.lowercased())", query: ["modified_at": stamp])
    }

    private func send(_ request: () async throws -> Void, undo: () -> Void) async {
        changes += 1
        isSending += 1
        defer {
            changes += 1
            isSending -= 1
        }
        do {
            try await request()
        } catch {
            undo()
            self.error = error.localizedDescription
        }
    }

    /// Toujours après la version précédente, même si l'horloge a reculé : sinon le serveur ignorerait l'envoi.
    private func nextStamp(after date: Date?) -> Date {
        max(.now, (date ?? .distantPast).addingTimeInterval(0.002))
    }
}
