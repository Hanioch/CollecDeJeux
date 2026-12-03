import Testing
@testable import CollecDeJeux

struct GameBoxTests {
    private let ps5 = Platform(id: 167, name: "PlayStation 5", abbreviation: "PS5", logoImageId: "")
    private let pc = Platform(id: 6, name: "PC", abbreviation: "PC", logoImageId: "")
    private var game: Game { Game(id: 1, name: "Jeu", coverImageId: "", firstReleaseDate: nil, platforms: [ps5, pc]) }

    @Test func unknownGameOffersEveryConsole() {
        let boxes = GameBox.choices(for: game, copies: [], wishes: [])
        #expect(boxes.map(\.platform) == [ps5, pc])
        #expect(boxes.allSatisfy { $0.copy == nil && !$0.isWished })
    }

    @Test func copiesAndWishesComeAlone() {
        let copy = CollectionItem(game: game, platform: ps5, format: .physical, status: .done)
        let owned = GameBox.choices(for: game, copies: [copy], wishes: [])
        #expect(owned.map(\.label) == ["PlayStation 5, Standard"])
        let both = GameBox.choices(for: game, copies: [copy], wishes: [WishlistItem(game: game, platform: pc)])
        #expect(both.map(\.isWished) == [false, true])
    }
}
