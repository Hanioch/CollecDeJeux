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

    @Test func failureRestoresThePreviousState() async {
        let fails = MemoryStore(nil)
        let library = Library(api: client { _ in fails.load() == nil ? (200, "[]") : (500, "") })
        await library.toggleWish(Self.game, on: Self.ps5)
        let owned = CollectionItem(game: Self.game, platform: Self.switchPlatform, format: .physical, status: .todo)
        await library.save(owned)
        fails.save(Tokens(access: "", refresh: ""))

        var changed = library.items[0]
        changed.status = .done
        await library.save(changed)
        #expect(library.items[0].status == .todo)
        await library.delete(owned)
        #expect(library.items.count == 1)
        await library.save(CollectionItem(game: Self.game, platform: Self.ps5, format: .physical, status: .todo))
        #expect(library.items.count == 1 && library.wishes.count == 1)
        await library.toggleWish(Self.game, on: Self.ps5)
        #expect(library.wishes.count == 1)
        #expect(library.error == APIError.server.localizedDescription)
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
        let library = Library(api: client { request in
            let isWish = request.url!.path().hasSuffix("wishlist")
            return (200, isWish ? "[\(item)}]" : #"[\#(item),"format":"digital","edition":"Gold","status":"en_cours"}]"#)
        })
        await library.load()
        #expect(library.error == nil && library.hasLoaded)
        #expect(library.items.first?.status == .playing && library.items.first?.format == .digital)
        #expect(library.wishes.first?.platform.id == 6)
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
}
