import Foundation
import Testing
@testable import CollecDeJeux

extension APIClientTests {
    @Test func newsShowOnlyWhatIsKnownOfTheDate() async throws {
        let api = client { _ in
            (200, #"""
            {"results":[{"id":1,"name":"A","cover_image_id":"","first_release_date":"2026-12-31","platforms":[],"release_precision":"year"},
            {"id":2,"name":"B","cover_image_id":"","first_release_date":"2026-12-03","platforms":[],"release_precision":"day"},
            {"id":3,"name":"C","cover_image_id":"","first_release_date":"2026-12-03","platforms":[]}],"next_page":null}
            """#)
        }
        let page: Page<Game> = try await api.get("news")
        #expect(page.results.map(\.releaseLabel) == ["2026", "3 décembre 2026", "2026"])
    }

    @Test func favoriteGenresAreSaved() async throws {
        let profile = Profile(api: client { request in
            (200, #"{"email":"a@b.c","favorite_genre_ids":\#(request.httpMethod == "PATCH" ? "[12,31]" : "[]")}"#)
        })
        await profile.load()
        #expect(profile.hasLoaded && profile.genreIDs.isEmpty && profile.email == "a@b.c")
        try await profile.saveGenres([31, 12])
        #expect(profile.genreIDs == [12, 31])
    }

    @Test func refusedGenresKeepTheOldOnes() async {
        let profile = Profile(api: client { request in
            request.httpMethod == "PATCH"
                ? (400, #"{"favorite_genre_ids":["Genre inconnu."]}"#)
                : (200, #"{"email":"a@b.c","favorite_genre_ids":[12]}"#)
        })
        await profile.load()
        await #expect(throws: APIError.rejected("Genre inconnu.")) { try await profile.saveGenres([99]) }
        #expect(profile.genreIDs == [12])
    }

    @Test func profileAndFollowsExplainAFailedFirstLoad() async {
        let api = client { _ in throw URLError(.notConnectedToInternet) }
        let profile = Profile(api: api)
        let follows = Follows(api: api)
        await profile.load()
        await follows.load()
        #expect(!profile.hasLoaded && profile.loadError == APIError.offline.localizedDescription)
        #expect(!follows.hasLoaded && follows.loadError == APIError.offline.localizedDescription)
        // Sans la liste du serveur, on ne sait pas s'il faut suivre ou ne plus suivre.
        await follows.toggle(Self.switchPlatform)
        #expect(follows.isEmpty && paths().count == 2)
    }
}
