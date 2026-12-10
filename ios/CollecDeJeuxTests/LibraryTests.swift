import Foundation
import SwiftData
import Testing
@testable import CollecDeJeux

extension APIClientTests {
    nonisolated static let switchPlatform = Platform(id: 130, name: "Nintendo Switch", abbreviation: "Switch", logoImageId: "")
    nonisolated static let ps5 = Platform(id: 167, name: "PlayStation 5", abbreviation: "PS5", logoImageId: "")
    nonisolated static let game = Game(
        id: 1, name: "Jeu", coverImageId: "", firstReleaseDate: nil, platforms: [switchPlatform, ps5]
    )

    @Test func owningAGameRemovesTheWishOnThatPlatformOnly() async {
        let library = Library(api: client { _ in (200, "[]") })
        await library.toggleWish(Self.game, on: Self.switchPlatform)
        await library.toggleWish(Self.game, on: Self.ps5)
        await library.save(CollectionItem(game: Self.game, platform: Self.ps5, format: .digital, status: .todo))
        #expect(library.wishes(for: Self.game).map(\.platform.id) == [130])
        #expect(library.copies(of: Self.game).count == 1 && library.error == nil)
    }

    @Test func offlineChangesSurviveARestartAndAreSentInOrder() async {
        let isOnline = MemoryStore(nil)
        let api = client { _ in
            guard isOnline.load() != nil else { throw URLError(.notConnectedToInternet) }
            return (200, "[]")
        }
        let store = OfflineStore.inMemory()
        let library = Library(api: api, store: store)
        let item = CollectionItem(game: Self.game, platform: Self.switchPlatform, format: .physical, status: .todo)
        await library.save(item)
        await library.toggleWish(Self.game, on: Self.ps5)
        var done = library.items[0]
        done.status = .done
        await library.save(done)
        // Deux versions du même exemplaire : seule la dernière attend.
        #expect(library.isOffline && library.pending.count == 2 && library.error == nil)

        let restarted = Library(api: api, store: store)
        #expect(restarted.items.first?.status == .done && restarted.wishes.count == 1)
        #expect(restarted.pending == library.pending)
        StubProtocol.requests.withLock { $0 = [] }
        isOnline.save(Tokens(access: "", refresh: ""))
        await restarted.sync()
        #expect(restarted.pending.isEmpty && !restarted.isOffline)
        #expect(paths().map { $0.split(separator: "/").last! } == ["wishlist", "collection"])
        #expect(Library(api: api, store: store).pending.isEmpty)
    }

    @Test func pendingChangesStayVisibleOverTheServerList() async {
        let refuses = MemoryStore(Tokens(access: "", refresh: ""))
        let library = Library(api: client { request in
            request.httpMethod == "POST" && refuses.load() != nil ? (503, "{}") : (200, "[]")
        })
        await library.toggleWish(Self.game, on: Self.ps5)
        await library.load()
        #expect(library.hasLoaded && library.wishes.count == 1 && library.pending.count == 1)
    }

    @Test func retryHappensByItself() async throws {
        let calls = MemoryStore(nil)
        let library = Library(api: client { _ in
            defer { calls.save(Tokens(access: "", refresh: "")) }
            return calls.load() == nil ? (500, "") : (200, "[]")
        }, retryDelay: .milliseconds(20))
        await library.toggleWish(Self.game, on: Self.ps5)
        #expect(library.pending.count == 1)
        for _ in 0..<100 where !library.pending.isEmpty { try await Task.sleep(for: .milliseconds(20)) }
        #expect(library.pending.isEmpty && library.wishes.count == 1)
    }

    @Test func refusedItemIsDroppedWithoutBlockingTheOthers() async throws {
        let library = Library(api: client { request in
            guard request.httpMethod == "POST" else { return (200, "[]") }
            let body = request.httpBodyStream.map(Self.read) ?? ""
            return body.contains(#""game_id":13"#) ? (400, #"{"detail":"Refusé."}"#) : (200, "[]")
        })
        let items = [12, 13, 14].map { id in
            CollectionItem(
                game: Game(id: id, name: "", coverImageId: "", firstReleaseDate: nil, platforms: []),
                platform: Self.ps5, format: .physical, status: .todo
            )
        }
        await library.save(items)
        #expect(library.pending.isEmpty && library.error == "Refusé.")
        // Lot, puis un par un.
        #expect(paths().filter { $0.hasSuffix("collection") }.count >= 4)
    }

    private nonisolated static func read(_ stream: InputStream) -> String {
        stream.open()
        defer { stream.close() }
        var data = Data(), buffer = [UInt8](repeating: 0, count: 4096)
        while case let count = stream.read(&buffer, maxLength: buffer.count), count > 0 { data.append(contentsOf: buffer[..<count]) }
        return String(decoding: data, as: UTF8.self)
    }

    @Test func anotherAccountStartsEmpty() async throws {
        let store = OfflineStore.inMemory()
        store.open(for: "1")
        store.write(Data("x".utf8), key: "library")
        store.open(for: "1")
        #expect(store.data("library") != nil)
        store.open(for: "2")
        #expect(store.data("library") == nil)
        let api = client { _ in (200, "") }
        await api.setTokens(Tokens(access: "e30.\(Data(#"{"user_id":"42"}"#.utf8).base64EncodedString().replacingOccurrences(of: "=", with: "")).x", refresh: ""))
        #expect(await api.accountID == "42")
    }

    @Test func lastAnswerIsUsedOffline() async throws {
        let isOffline = MemoryStore(nil)
        let api = client { _ in
            if isOffline.load() != nil { throw URLError(.notConnectedToInternet) }
            return (200, #"[{"id":9,"name":"Réflexion"}]"#)
        }
        let store = OfflineStore.inMemory()
        let first: [CollecDeJeux.Tag] = try await store.get("genres", from: api)
        isOffline.save(Tokens(access: "", refresh: ""))
        #expect(try await store.get("genres", from: api) == first)
        await #expect(throws: APIError.offline) { let _: [CollecDeJeux.Tag] = try await store.get("autre", from: api) }
    }

    @Test func everyChangeIsNewerThanTheLast() async {
        let library = Library(api: client { _ in (200, "[]") })
        var item = CollectionItem(game: Self.game, platform: Self.ps5, format: .physical, status: .todo)
        item.modifiedAt = .now.addingTimeInterval(60)
        await library.save(item)
        let first = library.items[0].modifiedAt
        await library.save(library.items[0])
        #expect(library.items[0].modifiedAt > first)
    }

    @Test func libraryIsDecoded() async {
        let game = #"{"id":1,"name":"Jeu","cover_image_id":"","first_release_date":null,"platforms":[]}"#
        let platform = #"{"id":6,"name":"PC","abbreviation":"PC","logo_image_id":""}"#
        let item = #"{"id":"6f1c1d0e-8a51-4d0b-9c9f-0a6a3c0f8f11","game":\#(game),"platform":\#(platform),"added_at":"2026-12-03T02:00:00.123456+01:00","modified_at":"2026-12-03T02:00:00+01:00""#
        let review = #"{"id":"7f1c1d0e-8a51-4d0b-9c9f-0a6a3c0f8f12","game":\#(game),"score":17,"text":"Top","top_rank":2,"added_at":"2026-12-03T02:00:00+01:00","modified_at":"2026-12-03T02:00:00+01:00"}"#
        let library = Library(api: client { request in
            let path = request.url!.path()
            if path.hasSuffix("reviews") { return (200, "[\(review)]") }
            if path.hasSuffix("tierlists") { return (200, "[]") }
            return (200, path.hasSuffix("wishlist") ? "[\(item)}]" : #"[\#(item),"format":"digital","edition":"Gold","status":"en_cours"}]"#)
        })
        await library.load()
        #expect(library.error == nil && library.hasLoaded)
        #expect(library.items.first?.status == .playing && library.items.first?.format == .digital)
        #expect(library.wishes.first?.platform.id == 6)
        #expect(library.reviews.first?.score == 17 && library.reviews.first?.topRank == 2 && library.top.count == 1)
    }

    @Test func gameDetailIsDecoded() async throws {
        let api = client { _ in
            (200, #"""
            {"id":1,"name":"Jeu","cover_image_id":"","first_release_date":"2015-05-19","platforms":[],"developers":[],
            "publishers":[],"genres":[],"themes":[],"franchise":null,"release":{"date":"2015-05-31","precision":"month"},
            "hours":{"main":38,"complete":162},"editions":["Gold"],"summary_en":"Hello"}
            """#)
        }
        let detail: GameDetail = try await api.get("games/1")
        #expect(detail.release?.date.label(.month) == "mai 2015")
        #expect(detail.hours?.label == "38 h pour l'histoire\n162 h pour tout finir")
        #expect(detail.summaryEn == "Hello")
    }

    @Test func translationIsCachedUntilTheSourceChanges() throws {
        let container = try ModelContainer(
            for: TranslatedSummary.self, configurations: ModelConfiguration(isStoredInMemoryOnly: true)
        )
        let context = container.mainContext
        TranslatedSummary.store("Bonjour", gameID: 1, source: "Hello", in: context)
        #expect(TranslatedSummary.cached(gameID: 1, source: "Hello", in: context) == "Bonjour")
        #expect(TranslatedSummary.cached(gameID: 1, source: "Hi", in: context) == nil)
        TranslatedSummary.store("Salut", gameID: 1, source: "Hi", in: context)
        #expect(TranslatedSummary.cached(gameID: 1, source: "Hi", in: context) == "Salut")
    }
}

extension APIClientTests {
    @Test func changeDuringLoadingIsNotLost() async throws {
        let sent = MemoryStore(nil)
        let platform = #"{"id":167,"name":"PlayStation 5","abbreviation":"PS5","logo_image_id":""}"#
        let game = #"{"id":1,"name":"Jeu","cover_image_id":"","first_release_date":null,"platforms":[]}"#
        let wish = #"[{"id":"6f1c1d0e-8a51-4d0b-9c9f-0a6a3c0f8f11","game":\#(game),"platform":\#(platform),"added_at":"2026-12-03T02:00:00Z","modified_at":"2026-12-03T02:00:00Z"}]"#
        let library = Library(api: client { request in
            if request.httpMethod == "POST" { sent.save(Tokens(access: "", refresh: "")) }
            let isWish = request.url!.path().hasSuffix("wishlist")
            return (200, isWish && sent.load() != nil ? wish : "[]")
        })
        async let loading: Void = library.load()
        async let adding: Void = library.toggleWish(Self.game, on: Self.ps5)
        _ = await (loading, adding)
        #expect(library.hasLoaded && library.wishes.count == 1)
    }

    @Test func firstLoadFailureIsShownInPlace() async {
        let library = Library(api: client { _ in (500, "") })
        await library.load()
        #expect(library.loadError != nil && library.error == nil && !library.hasLoaded)
    }

    @Test func deletedCopyIsRemovedOnTheServer() async throws {
        let library = Library(api: client { _ in (200, "[]") })
        let copy = CollectionItem(game: Self.game, platform: Self.ps5, format: .digital, status: .todo)
        await library.save(copy)
        await library.delete(copy)
        await library.delete(copy)
        #expect(library.items.isEmpty && library.pending.isEmpty)
        let requests = StubProtocol.requests.withLock { $0 }
        #expect(requests.map(\.httpMethod) == ["POST", "DELETE"])
        let url = try #require(requests.last?.url)
        #expect(url.path().hasSuffix("collection/\(copy.id.uuidString.lowercased())"))
        #expect(url.query()?.hasPrefix("modified_at=") == true)
    }
}
