import Foundation
import Testing
@testable import CollecDeJeux

// Même suite que le client : ces tests partagent le faux réseau.
extension APIClientTests {
    nonisolated static func page(_ ids: [Int], next: Int?) -> String {
        let games = ids.map { #"{"id":\#($0),"name":"Jeu \#($0)","cover_image_id":"","first_release_date":null,"platforms":[]}"# }
        return #"{"results":[\#(games.joined(separator: ","))],"next_page":\#(next.map(String.init) ?? "null")}"#
    }

    @Test func pagerFollowsPagesWithoutDuplicates() async {
        let api = client { request in
            request.url!.query()!.contains("page=2") ? (200, Self.page([2, 3], next: nil)) : (200, Self.page([1, 2], next: 2))
        }
        let pager = GamePager { try await api.get("x", query: ["page": String($0)]) }
        await pager.loadMore()
        await pager.loadMoreIfNeeded(after: pager.games[0])
        await pager.loadMore()
        #expect(pager.games.map(\.id) == [1, 2, 3])
        #expect(paths().count == 2)
    }

    @Test func pagerKeepsGamesAfterErrorAndRetries() async {
        let fails = MemoryStore(nil)
        let api = client { _ in fails.load() == nil ? (503, "{}") : (200, Self.page([1], next: nil)) }
        let pager = GamePager { _ in try await api.get("x") }
        await pager.loadMore()
        #expect(pager.error == APIError.catalogUnavailable.localizedDescription)
        fails.save(Tokens(access: "", refresh: ""))
        await pager.loadMore()
        #expect(pager.error == nil && pager.games.count == 1)
    }

    @Test func lateAnswerIsIgnored() async {
        let pager = GamePager { _ in
            try? await Task.sleep(for: .milliseconds(100))
            return Page(results: [Game(id: 1, name: "Ancien", coverImageId: "", firstReleaseDate: nil, platforms: [])], nextPage: nil)
        }
        async let old: Void = pager.loadMore()
        try? await Task.sleep(for: .milliseconds(20))
        pager.reset { _ in Page(results: [], nextPage: nil) }
        await pager.loadMore()
        await old
        #expect(pager.games.isEmpty && pager.hasLoaded && !pager.isLoading)
    }

    @Test func searchIgnoresSpacesAndDoesNotRepeat() async {
        let api = client { _ in (200, Self.page([1], next: nil)) }
        let model = SearchModel(api: api, delay: .zero)
        model.text = "   "
        await model.search()
        #expect(paths().isEmpty)
        model.text = " zelda "
        await model.search()
        await model.search()
        #expect(paths().count == 1 && model.pager.games.count == 1)
        model.text = ""
        await model.search()
        #expect(model.pager.games.isEmpty)
    }

    @Test func typingCancelsThePreviousSearch() async {
        let api = client { _ in (200, Self.page([1], next: nil)) }
        let model = SearchModel(api: api, delay: .milliseconds(200))
        model.text = "z"
        let first = Task { await model.search() }
        try? await Task.sleep(for: .milliseconds(20))
        first.cancel()
        await first.value
        #expect(paths().isEmpty)
    }

    @Test func genresAreFilteredWithoutAccents() async {
        let api = client { _ in (200, #"[{"id":9,"name":"Réflexion"},{"id":14,"name":"Sport"}]"#) }
        let model = SearchModel(api: api, delay: .zero)
        model.mode = .genres
        await model.search()
        model.text = "reflex"
        #expect(model.filteredGenres.map(\.id) == [9])
        model.mode = .games
        #expect(model.text.isEmpty)
    }

    @Test func signInSavesTokensAndExplainsRefusal() async throws {
        let refused = Session(api: client { _ in (401, "{}") })
        await #expect(throws: APIError.rejected("E-mail, pseudo ou mot de passe incorrect.")) {
            try await refused.signIn(email: "a@b.c", password: "x")
        }
        let session = Session(api: client { _ in (200, #"{"access":"a","refresh":"b"}"#) })
        try await session.signIn(email: " a@b.c ", password: "x")
        #expect(session.state == .signedIn && store.load() == Tokens(access: "a", refresh: "b"))
    }

    @Test func companySearchRecoversFromAnError() async {
        let fails = MemoryStore(nil)
        let api = client { _ in
            fails.load() == nil ? (503, "{}") : (200, #"{"results":[{"id":7,"name":"Studio","logo_image_id":""}]}"#)
        }
        let model = SearchModel(api: api, delay: .zero)
        model.mode = .companies
        model.text = "studio"
        await model.search()
        #expect(model.error == APIError.catalogUnavailable.localizedDescription && !model.hasSearchedCompanies && !model.isLoading)
        fails.save(Tokens(access: "", refresh: ""))
        await model.search()
        #expect(model.error == nil && model.companies.map(\.id) == [7] && model.hasSearchedCompanies)
        model.text = ""
        await model.search()
        #expect(model.companies.isEmpty && !model.hasSearchedCompanies && paths().count == 2)
    }
}
