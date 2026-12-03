import Foundation
import Observation

/// Collection et envies. Chaque modification s'affiche et s'enregistre sur l'iPhone tout de suite,
/// puis part au serveur dès que possible. Le serveur garde la plus récente.
@Observable
final class Library {
    /// Modification pas encore confirmée par le serveur.
    nonisolated enum Change: Codable, Equatable, Sendable {
        case saveItem(CollectionItem)
        case saveWish(WishlistItem)
        case deleteItem(UUID, Date)
        case deleteWish(UUID, Date)

        var id: UUID {
            switch self {
            case .saveItem(let item): item.id
            case .saveWish(let wish): wish.id
            case .deleteItem(let id, _), .deleteWish(let id, _): id
            }
        }

        var isItemSave: Bool { if case .saveItem = self { true } else { false } }
    }

    private nonisolated struct Snapshot: Codable {
        var items: [CollectionItem]
        var wishes: [WishlistItem]
        var pending: [Change]
        var hasLoaded: Bool
    }

    private(set) var items: [CollectionItem] = []
    private(set) var wishes: [WishlistItem] = []
    private(set) var pending: [Change] = []
    private(set) var hasLoaded = false
    /// Échec du premier chargement, affiché à la place de la collection.
    private(set) var loadError: String?
    /// Le dernier échange avec le serveur a échoué : ce qui est en file attend.
    private(set) var isOffline = false
    /// Dernier refus du serveur, à montrer puis à effacer.
    var error: String?

    private static let key = "library"
    /// Le serveur limite la taille d'un envoi.
    private static let batchSize = 200
    private let api: APIClient
    private let store: OfflineStore
    private let retryDelay: Duration
    /// Envois confirmés : une liste lue avant l'un d'eux est périmée.
    private var confirmed = 0
    private var isLoading = false
    private var syncing: Task<Void, Never>?
    private var retry: Task<Void, Never>?

    init(api: APIClient, store: OfflineStore = .inMemory(), retryDelay: Duration = .seconds(30)) {
        self.api = api
        self.store = store
        self.retryDelay = retryDelay
        if let data = store.data(Self.key), let saved = try? JSONDecoder().decode(Snapshot.self, from: data) {
            (items, wishes, pending, hasLoaded) = (saved.items, saved.wishes, saved.pending, saved.hasLoaded)
        }
    }

    /// Envoie ce qui attend, puis relit le serveur : un autre appareil a pu modifier la collection.
    func load() async {
        guard !isLoading else { return }
        isLoading = true
        defer { isLoading = false }
        loadError = nil
        await sync()
        do {
            var before: Int
            var server: (items: [CollectionItem], wishes: [WishlistItem])
            repeat {
                before = confirmed
                async let items: [CollectionItem] = api.get("collection")
                async let wishes: [WishlistItem] = api.get("wishlist")
                server = try await (items, wishes)
            } while before != confirmed
            (items, wishes) = server
            pending.forEach(apply)
            hasLoaded = true
            isOffline = false
            persist()
        } catch {
            guard let error = error as? APIError else { return }
            isOffline = error.isTemporary
            if !hasLoaded {
                loadError = error.localizedDescription
            } else if !error.isTemporary {
                self.error = error.localizedDescription
            }
        }
    }

    func copies(of game: Game) -> [CollectionItem] {
        items.filter { $0.game.id == game.id }.sorted { $0.addedAt < $1.addedAt }
    }

    func wishes(for game: Game) -> [WishlistItem] {
        wishes.filter { $0.game.id == game.id }
    }

    // MARK: - Modifications

    /// Ajoute ou remplace des exemplaires. Posséder un jeu retire l'envie sur la même plateforme.
    func save(_ batch: [CollectionItem]) async {
        let known = Dictionary(items.map { ($0.id, $0.modifiedAt) }, uniquingKeysWith: { first, _ in first })
        await record(batch.map { item in
            var item = item
            item.modifiedAt = nextStamp(after: known[item.id])
            return .saveItem(item)
        })
    }

    func save(_ item: CollectionItem) async {
        await save([item])
    }

    func delete(_ item: CollectionItem) async {
        guard let current = items.first(where: { $0.id == item.id }) else { return }
        await record([.deleteItem(current.id, nextStamp(after: current.modifiedAt))])
    }

    func toggleWish(_ game: Game, on platform: Platform) async {
        if let wish = wishes.first(where: { $0.game.id == game.id && $0.platform.id == platform.id }) {
            await record([.deleteWish(wish.id, nextStamp(after: wish.modifiedAt))])
        } else {
            await record([.saveWish(WishlistItem(game: game, platform: platform))])
        }
    }

    private func record(_ changes: [Change]) async {
        changes.forEach(apply)
        // Seule la dernière version d'une ligne compte. L'ordre reste celui des gestes.
        let ids = Set(changes.map(\.id))
        pending.removeAll { ids.contains($0.id) }
        pending += changes
        persist()
        await sync()
    }

    private func apply(_ change: Change) {
        switch change {
        case .saveItem(let item):
            if let index = items.firstIndex(where: { $0.id == item.id }) { items[index] = item } else { items.append(item) }
            wishes.removeAll { $0.game.id == item.game.id && $0.platform.id == item.platform.id }
        case .saveWish(let wish):
            if !wishes.contains(where: { $0.id == wish.id }) { wishes.append(wish) }
        case .deleteItem(let id, _):
            items.removeAll { $0.id == id }
        case .deleteWish(let id, _):
            wishes.removeAll { $0.id == id }
        }
    }

    private func persist() {
        let snapshot = Snapshot(items: items, wishes: wishes, pending: pending, hasLoaded: hasLoaded)
        if let data = try? JSONEncoder().encode(snapshot) { store.write(data, key: Self.key) }
    }

    // MARK: - Synchronisation

    /// Vide la file. Un seul envoi à la fois, que la fermeture d'un écran n'interrompt pas.
    func sync() async {
        if syncing == nil, !pending.isEmpty {
            syncing = Task {
                await drain()
                syncing = nil
            }
        }
        await syncing?.value
    }

    private func drain() async {
        retry?.cancel()
        var singles = 0
        var wasRefused = false
        while !pending.isEmpty {
            // Les exemplaires qui se suivent partent ensemble ; le reste, un par un.
            let run = pending.prefix(while: \.isItemSave).prefix(singles > 0 ? 1 : Self.batchSize)
            let part = run.isEmpty ? Array(pending.prefix(1)) : Array(run)
            do {
                try await send(part)
                // Modifiée pendant l'envoi : la nouvelle version reste en file.
                let sent = Dictionary(part.map { ($0.id, $0) }, uniquingKeysWith: { $1 })
                pending.removeAll { sent[$0.id] == $0 }
                confirmed += 1
                singles = max(0, singles - 1)
                isOffline = false
                persist()
            } catch let error as APIError where error.isFinal {
                // Un seul élément refusé fait échouer le lot : on isole le coupable.
                if part.count > 1 {
                    singles = part.count
                    continue
                }
                pending.removeAll { $0 == part[0] }
                singles = max(0, singles - 1)
                wasRefused = true
                self.error = error.localizedDescription
                persist()
            } catch {
                isOffline = true
                scheduleRetry()
                break
            }
        }
        // L'écran montre encore ce que le serveur a refusé : on repart de sa version.
        if wasRefused, !isLoading { Task { await load() } }
    }

    private func send(_ part: [Change]) async throws {
        switch part[0] {
        case .saveItem:
            let items = part.compactMap { if case .saveItem(let item) = $0 { ItemUpload(item) } else { nil } }
            try await api.send("POST", "collection", body: ItemBatch(items: items))
        case .saveWish(let wish):
            try await api.send("POST", "wishlist", body: ItemBatch(items: [ItemUpload(wish)]))
        case .deleteItem(let id, let date):
            try await delete("collection", id, date)
        case .deleteWish(let id, let date):
            try await delete("wishlist", id, date)
        }
    }

    private func delete(_ path: String, _ id: UUID, _ date: Date) async throws {
        let stamp = date.formatted(Date.ISO8601FormatStyle(includingFractionalSeconds: true))
        try await api.send("DELETE", "\(path)/\(id.uuidString.lowercased())", query: ["modified_at": stamp])
    }

    private func scheduleRetry() {
        retry = Task { [weak self, retryDelay] in
            try? await Task.sleep(for: retryDelay)
            if !Task.isCancelled { await self?.sync() }
        }
    }

    /// Toujours après la version précédente, même si l'horloge a reculé : sinon le serveur ignorerait l'envoi.
    private func nextStamp(after date: Date?) -> Date {
        max(.now, (date ?? .distantPast).addingTimeInterval(0.002))
    }
}
