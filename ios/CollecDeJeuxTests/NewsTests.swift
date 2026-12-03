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
}
