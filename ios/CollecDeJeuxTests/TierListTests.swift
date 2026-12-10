import Foundation
import Testing
@testable import CollecDeJeux

extension APIClientTests {
    private static func tierGame(_ id: Int) -> Game {
        Game(id: id, name: "Jeu \(id)", coverImageId: "", firstReleaseDate: nil, platforms: [])
    }

    @Test func gamesMoveBetweenTiersWithoutDuplicates() {
        var list = TierList(title: "Test")
        let (a, b, c) = (Self.tierGame(1), Self.tierGame(2), Self.tierGame(3))
        list.move(a, to: 0)
        list.move(b, to: 0)
        list.move(c, to: 0, before: 1)
        #expect(list.tiers[0].games.map(\.id) == [3, 1, 2])
        list.move(a, to: 2)
        #expect(list.tiers[0].games.map(\.id) == [3, 2] && list.tier(of: 1) == 2)
        // Déposé sur lui-même : rien ne bouge.
        list.move(b, to: 0, before: 2)
        #expect(list.tiers[0].games.map(\.id) == [3, 2])
        list.move(c, to: nil)
        #expect(list.tier(of: 3) == nil && list.rankedCount == 2 && list.unranked.map(\.id) == [3])
        #expect(list.keeping([2]).games.map(\.id) == [2])
        list.remove(3)
        #expect(list.games.count == 2)
    }

    @Test func selectingGamesKeepsTheirPlace() {
        var list = TierList(title: "Nintendo")
        list.select([Self.tierGame(1), Self.tierGame(2)])
        #expect(list.unranked.map(\.id) == [1, 2] && list.rankedCount == 0)
        list.move(Self.tierGame(1), to: 0)
        list.select([Self.tierGame(1), Self.tierGame(3)])
        #expect(list.tiers[0].games.map(\.id) == [1] && list.unranked.map(\.id) == [3])
    }

    @Test func tierListIsSentAndSurvivesARestart() async {
        let offline = MemoryStore(nil)
        let api = client { _ in
            guard offline.load() != nil else { throw URLError(.notConnectedToInternet) }
            return (200, "[]")
        }
        let store = OfflineStore.inMemory()
        let library = Library(api: api, store: store)
        await library.save(CollectionItem(game: Self.tierGame(1), platform: Self.ps5, format: .digital, status: .done))
        var list = TierList(title: "Mes RPG")
        list.move(Self.tierGame(1), to: 0)
        await library.save(list)
        list.tiers[0].name = "Chef-d'œuvre"
        await library.save(list)
        #expect(library.tierList(list.id)?.tiers[0].name == "Chef-d'œuvre" && library.pending.count == 2)

        let restarted = Library(api: api, store: store)
        #expect(restarted.tierList(list.id)?.tiers[0].games.map(\.id) == [1])
        StubProtocol.requests.withLock { $0 = [] }
        offline.save(Tokens(access: "", refresh: ""))
        await restarted.sync()
        #expect(restarted.pending.isEmpty && paths().map { $0.split(separator: "/").last! } == ["collection", "tierlists"])
        await restarted.delete(restarted.tierLists[0])
        #expect(restarted.tierLists.isEmpty && restarted.pending.isEmpty)
    }
}
