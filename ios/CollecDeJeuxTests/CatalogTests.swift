import Foundation
import Testing
@testable import CollecDeJeux

extension APIClientTests {
    nonisolated static let pc = Platform(id: 6, name: "PC", abbreviation: "PC", logoImageId: "")

    private nonisolated static func game(_ id: Int, _ platforms: [Platform]) -> Game {
        Game(id: id, name: "Jeu \(id)", coverImageId: "", firstReleaseDate: nil, platforms: platforms)
    }

    @Test func batchAppliesCommonSettingsThenAdjustments() {
        let games = [Self.game(1, [Self.ps5, Self.pc]), Self.game(2, [Self.pc]), Self.game(3, [Self.switchPlatform, Self.pc]), Self.game(4, [])]
        var batch = Batch(games: games, owned: [1: [6]])
        #expect(batch.platform == nil)
        #expect(batch.platforms.map(\.platform.id) == [6, 130, 167] && batch.platforms[0].count == 2)
        batch.platform = Self.ps5
        batch.status = .done
        // 1 : sur PS5. 2 : une seule plateforme. 3 : à choisir. 4 : aucune.
        #expect(batch.missing.map(\.id) == [3, 4])
        #expect(batch.items.map(\.platform.id) == [167, 6])
        batch.adjustments[3] = .init(platform: Self.switchPlatform, format: .digital)
        #expect(batch.items.count == 3 && batch.items[2].format == .digital && batch.items[2].status == .done)
        // Déjà possédé sur PC : la PS5 reste la seule option.
        batch.platform = Self.pc
        #expect(batch.platform(for: games[0])?.id == 167)
    }

    @Test func selectAllSkipsOwnedGames() async {
        let api = client { _ in (200, #"{"id":1,"developer":true,"publisher":false,"games":\#(Self.list([1, 2, 3]))}"#) }
        let model = CatalogModel(api: api, path: "companies/1")
        await model.load()
        #expect(model.role == "Développeur")
        model.selectAll(except: [2])
        #expect(model.selectedGames.map(\.id) == [1, 3])
        model.toggle(model.games[1])
        model.toggle(model.games[0])
        #expect(model.selection == [2, 3])
    }

    @Test func franchiseHasNoRole() async {
        let model = CatalogModel(api: client { _ in (200, #"{"id":1,"name":"X","games":[]}"#) }, path: "franchises/1")
        await model.load()
        #expect(model.hasLoaded && model.role == nil)
    }

    @Test func largeBatchIsSplitAndFailurePartIsReturned() async {
        let sent = MemoryStore(nil)
        let library = Library(api: client { _ in
            defer { sent.save(Tokens(access: "", refresh: "")) }
            return sent.load() == nil ? (200, "[]") : (500, "")
        })
        let items = (1...250).map {
            CollectionItem(game: Self.game($0, [Self.pc]), platform: Self.pc, format: .physical, status: .todo)
        }
        let failed = await library.save(items)
        #expect(paths().count == 2 && failed.count == 50 && library.items.count == 200)
    }

    @Test func followIsUndoneOnFailure() async {
        let follows = Follows(api: client { request in
            request.httpMethod == "GET" ? (200, #"{"companies":[],"platforms":[]}"#) : (503, "{}")
        })
        let company = Company(id: 1012, name: "FromSoftware", logoImageId: "")
        await follows.toggle(company)
        #expect(paths().isEmpty)
        await follows.load()
        await follows.toggle(company)
        #expect(!follows.isFollowing(company) && follows.error != nil)
    }

    private nonisolated static func list(_ ids: [Int]) -> String {
        "[" + ids.map { #"{"id":\#($0),"name":"Jeu","cover_image_id":"","first_release_date":null,"platforms":[]}"# }.joined(separator: ",") + "]"
    }
}
