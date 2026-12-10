import Foundation
import Testing
@testable import CollecDeJeux

struct ShelfTests {
    private let ps5 = Platform(id: 167, name: "PlayStation 5", abbreviation: "PS5", logoImageId: "")
    private let pc = Platform(id: 6, name: "PC", abbreviation: "", logoImageId: "")

    private func item(_ id: Int, _ name: String, _ platform: Platform, _ status: GameStatus, released: String?, day: Double) -> CollectionItem {
        let game = Game(id: id, name: name, coverImageId: "", firstReleaseDate: released.flatMap { Day($0) }, platforms: [])
        return CollectionItem(game: game, platform: platform, format: .physical, status: status, addedAt: Date(timeIntervalSince1970: day))
    }

    private var shelf: Shelf {
        Shelf(
            items: [
                item(1, "Zelda", ps5, .done, released: "2017-03-03", day: 3),
                item(2, "élan", pc, .todo, released: nil, day: 1),
                item(3, "Final Fantasy 10", ps5, .done, released: "2001-07-19", day: 2),
                item(4, "Final Fantasy 9", pc, .playing, released: "2000-07-07", day: 4),
            ],
            wishes: [WishlistItem(game: Game(id: 5, name: "Envie", coverImageId: "", firstReleaseDate: nil, platforms: []), platform: pc)]
        )
    }

    @Test func sectionsAndCounts() {
        #expect(Shelf.Section.allCases.map(shelf.count) == [4, 2, 1, 1, 1])
        var filtered = shelf
        filtered.platformID = 6
        #expect(Shelf.Section.allCases.map(filtered.count) == [2, 0, 1, 1, 1])
        #expect(shelf.platforms.map(\.id) == [6, 167])
    }

    @Test func sorts() {
        #expect(shelf.entries(.all, sort: .title).map(\.game.id) == [2, 4, 3, 1])
        #expect(shelf.entries(.all, sort: .added).map(\.game.id) == [4, 1, 3, 2])
        #expect(shelf.entries(.all, sort: .release).map(\.game.id) == [1, 3, 4, 2])
        #expect(shelf.entries(.wishes, sort: .title).map(\.status) == [nil])
        var rated = shelf
        rated.scores = [3: 18, 1: 12, 4: 18]
        // Égalité de note : par titre. Sans avis : à la fin.
        #expect(rated.entries(.all, sort: .score).map(\.game.id) == [4, 3, 1, 2])
        // PC avant PlayStation 5, puis par titre dans chaque console.
        #expect(shelf.entries(.all, sort: .platform).map(\.game.id) == [2, 4, 3, 1])
    }

    @Test func stats() {
        #expect(shelf.donePercent == 50 && Shelf(items: [], wishes: []).donePercent == 0)
        #expect(shelf.byStatus.map(\.count) == [2, 1, 1])
        #expect(shelf.byPlatform.map(\.name) == ["PC", "PlayStation 5"])
        #expect(counted(1, "jeu", "jeux") == "1 jeu" && counted(0, "envie", "envies") == "0 envie")
    }
}
