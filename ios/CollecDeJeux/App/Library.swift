import Foundation
import Observation

/// Collection, envies, avis et tier lists. Chaque modification s'affiche et s'enregistre sur l'iPhone tout de suite,
/// puis part au serveur dès que possible. Le serveur garde la plus récente.
@Observable
final class Library {
    /// Modification pas encore confirmée par le serveur.
    nonisolated enum Change: Codable, Equatable, Sendable {
        case saveItem(CollectionItem)
        case saveWish(WishlistItem)
        case deleteItem(UUID, Date)
        case deleteWish(UUID, Date)
        case saveReview(Review)
        case deleteReview(UUID, Date)
        case saveTierList(TierList)
        case deleteTierList(UUID, Date)

        var id: UUID {
            switch self {
            case .saveItem(let item): item.id
            case .saveWish(let wish): wish.id
            case .saveReview(let review): review.id
            case .saveTierList(let list): list.id
            case .deleteItem(let id, _), .deleteWish(let id, _), .deleteReview(let id, _), .deleteTierList(let id, _): id
            }
        }

        /// Les enregistrements de même sorte qui se suivent partent dans un seul envoi.
        var batchKind: String? {
            switch self {
            case .saveItem: "collection"
            case .saveReview: "reviews"
            case .saveTierList: "tierlists"
            default: nil
            }
        }
    }

    private nonisolated struct Snapshot: Codable {
        var items: [CollectionItem]
        var wishes: [WishlistItem]
        /// Absent des sauvegardes d'avant les avis.
        var reviews: [Review]?
        var tierLists: [TierList]?
        var pending: [Change]
        var hasLoaded: Bool
    }

    private(set) var items: [CollectionItem] = []
    private(set) var wishes: [WishlistItem] = []
    private(set) var reviews: [Review] = []
    private(set) var tierLists: [TierList] = []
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
            reviews = saved.reviews ?? []
            tierLists = saved.tierLists ?? []
        }
    }

    /// Envoie ce qui attend, puis relit le serveur : un autre appareil a pu modifier la collection.
    func load() async {
        // Visiteur : pas de collection à charger.
        guard !isLoading, await api.isSignedIn else { return }
        isLoading = true
        defer { isLoading = false }
        loadError = nil
        await sync()
        do {
            var before: Int
            var server: (items: [CollectionItem], wishes: [WishlistItem], reviews: [Review], tierLists: [TierList])
            repeat {
                before = confirmed
                async let items: [CollectionItem] = api.get("collection")
                async let wishes: [WishlistItem] = api.get("wishlist")
                async let reviews: [Review] = api.get("reviews")
                async let tierLists: [TierList] = api.get("tierlists")
                server = try await (items, wishes, reviews, tierLists)
            } while before != confirmed
            (items, wishes, reviews, tierLists) = server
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

    func review(of game: Game) -> Review? {
        reviews.first { $0.game.id == game.id }
    }

    /// Avis rangés dans le Top, du préféré au dixième.
    var top: [Review] {
        reviews.filter { $0.topRank != nil }.sorted { ($0.topRank ?? 0, $0.modifiedAt) < ($1.topRank ?? 0, $1.modifiedAt) }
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

    /// Retire plusieurs envies d'un coup, depuis la sélection de la Collection.
    func deleteWishes(_ ids: Set<UUID>) async {
        let changes = wishes.filter { ids.contains($0.id) }.map { Change.deleteWish($0.id, nextStamp(after: $0.modifiedAt)) }
        if !changes.isEmpty { await record(changes) }
    }

    /// Crée ou modifie l'avis d'un jeu. Un seul avis par jeu : celui qui existe est remplacé.
    func save(_ review: Review) async {
        var review = review
        let current = reviews.first { $0.id == review.id || $0.game.id == review.game.id }
        if let current {
            review.id = current.id
            review.addedAt = current.addedAt
        }
        review.score = min(max(review.score, 0), Review.maxScore)
        review.modifiedAt = nextStamp(after: current?.modifiedAt)
        await record([.saveReview(review)])
    }

    func delete(_ review: Review) async {
        guard let current = reviews.first(where: { $0.id == review.id }) else { return }
        await record([.deleteReview(current.id, nextStamp(after: current.modifiedAt))])
    }

    /// Range le Top dans cet ordre. Les avis absents de la liste en sortent.
    func setTop(_ ordered: [Review]) async {
        let ranks = Dictionary(
            ordered.prefix(Review.topSize).enumerated().map { ($1.id, $0 + 1) }, uniquingKeysWith: { first, _ in first }
        )
        let changed = reviews.compactMap { review -> Change? in
            guard review.topRank != ranks[review.id] else { return nil }
            var review = review
            review.topRank = ranks[review.id]
            review.modifiedAt = nextStamp(after: review.modifiedAt)
            return .saveReview(review)
        }
        if !changed.isEmpty { await record(changed) }
    }

    /// Jeux de la collection, un par jeu, dans l'ordre d'ajout.
    var ownedGames: [Game] {
        var seen = Set<Int>()
        return items.sorted { $0.addedAt < $1.addedAt }.map(\.game).filter { seen.insert($0.id).inserted }
    }

    /// La liste telle qu'affichée : sans les jeux sortis de la collection depuis.
    func tierList(_ id: UUID) -> TierList? {
        tierLists.first { $0.id == id }?.keeping(Set(items.map(\.game.id)))
    }

    func save(_ list: TierList) async {
        var list = list
        let current = tierLists.first { $0.id == list.id }
        if let current { list.addedAt = current.addedAt }
        list.title = String(list.title.prefix(TierList.maxTitleLength))
        list.modifiedAt = nextStamp(after: current?.modifiedAt)
        await record([.saveTierList(list)])
    }

    func delete(_ list: TierList) async {
        guard let current = tierLists.first(where: { $0.id == list.id }) else { return }
        await record([.deleteTierList(current.id, nextStamp(after: current.modifiedAt))])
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
        case .saveReview(let review):
            reviews.removeAll { $0.game.id == review.game.id && $0.id != review.id }
            if let index = reviews.firstIndex(where: { $0.id == review.id }) {
                reviews[index] = review
            } else {
                reviews.append(review)
            }
        case .deleteReview(let id, _):
            reviews.removeAll { $0.id == id }
        case .saveTierList(let list):
            if let index = tierLists.firstIndex(where: { $0.id == list.id }) {
                tierLists[index] = list
            } else {
                tierLists.insert(list, at: 0)
            }
        case .deleteTierList(let id, _):
            tierLists.removeAll { $0.id == id }
        }
    }

    private func persist() {
        let snapshot = Snapshot(
            items: items, wishes: wishes, reviews: reviews, tierLists: tierLists, pending: pending, hasLoaded: hasLoaded
        )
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
            // Les exemplaires ou les avis qui se suivent partent ensemble ; le reste, un par un.
            let kind = pending[0].batchKind
            let run = kind == nil ? [] : pending.prefix(while: { $0.batchKind == kind }).prefix(singles > 0 ? 1 : Self.batchSize)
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
        case .saveReview:
            let reviews = part.compactMap { if case .saveReview(let review) = $0 { ReviewUpload(review) } else { nil } }
            try await api.send("POST", "reviews", body: ReviewBatch(items: reviews))
        case .deleteReview(let id, let date):
            try await delete("reviews", id, date)
        case .saveTierList:
            let lists = part.compactMap { if case .saveTierList(let list) = $0 { TierListUpload(list) } else { nil } }
            try await api.send("POST", "tierlists", body: TierListBatch(items: lists))
        case .deleteTierList(let id, let date):
            try await delete("tierlists", id, date)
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
