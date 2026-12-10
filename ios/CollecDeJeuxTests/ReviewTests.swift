import Foundation
import Testing
@testable import CollecDeJeux

extension APIClientTests {
    private static func game(_ id: Int) -> Game {
        Game(id: id, name: "Jeu \(id)", coverImageId: "", firstReleaseDate: nil, platforms: [])
    }

    @Test func oneReviewPerGameAndScoreStaysOnTwenty() async {
        let library = Library(api: client { _ in (200, "[]") })
        await library.save(Review(game: Self.game(1), score: 14))
        let first = library.reviews[0]
        // Nouvel avis du même jeu, depuis un autre écran : il remplace le premier.
        await library.save(Review(game: Self.game(1), score: 25, text: "Excellent"))
        #expect(library.reviews.count == 1)
        #expect(library.reviews[0].id == first.id && library.reviews[0].score == 20 && library.reviews[0].text == "Excellent")
        await library.delete(library.reviews[0])
        #expect(library.reviews.isEmpty && library.pending.isEmpty)
    }

    @Test func topIsRankedAndSentInOneBatch() async {
        let offline = MemoryStore(nil)
        let api = client { _ in
            guard offline.load() != nil else { throw URLError(.notConnectedToInternet) }
            return (200, "[]")
        }
        let store = OfflineStore.inMemory()
        let library = Library(api: api, store: store)
        for id in 1...3 { await library.save(Review(game: Self.game(id), score: 10 + id)) }
        let byGame = Dictionary(uniqueKeysWithValues: library.reviews.map { ($0.game.id, $0) })
        await library.setTop([byGame[2]!, byGame[3]!])
        #expect(library.top.map(\.game.id) == [2, 3] && library.review(of: Self.game(1))?.topRank == nil)
        await library.setTop([byGame[3]!])
        #expect(library.top.map(\.game.id) == [3])

        let restarted = Library(api: api, store: store)
        #expect(restarted.top.map(\.game.id) == [3] && restarted.reviews.count == 3)
        StubProtocol.requests.withLock { $0 = [] }
        offline.save(Tokens(access: "", refresh: ""))
        await restarted.sync()
        #expect(restarted.pending.isEmpty && paths().map { $0.split(separator: "/").last! } == ["reviews"])
    }

    @Test func tiedScoresShareTheirPlace() {
        let reviews = [18, 15, 15, 12].enumerated().map { Review(game: Self.game($0), score: $1) }
        #expect(ReviewsView.positions(reviews) == [1, 2, 2, 4])
    }
}
