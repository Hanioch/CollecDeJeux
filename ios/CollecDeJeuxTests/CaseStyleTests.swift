import Testing
@testable import CollecDeJeux

struct CaseStyleTests {
    private func platform(_ id: Int, _ name: String) -> Platform {
        Platform(id: id, name: name, abbreviation: "", logoImageId: "")
    }

    @Test func eachConsoleHasItsBox() {
        let ps5 = platform(167, "PlayStation 5"), switchConsole = platform(130, "Nintendo Switch")
        #expect(CaseStyle.of(ps5).media == .disc(diameter: 120))
        #expect(CaseStyle.of(switchConsole).media == .cartridge(width: 22, height: 31))
        #expect(CaseStyle.of(ps5).label(for: ps5) == "PlayStation 5")
        let pc = platform(6, "PC (Microsoft Windows)")
        #expect(CaseStyle.of(pc).label(for: pc) == "PC")
    }

    @Test func unknownConsoleKeepsItsName() {
        let other = platform(99999, "Console rare")
        #expect(CaseStyle.of(other) == CaseStyle())
        #expect(CaseStyle.of(other).label(for: other) == "Console rare")
    }

    @Test func mediaFitsInEveryBox() {
        for id in 1...600 {
            let style = CaseStyle.of(platform(id, ""))
            switch style.media {
            case .disc(let diameter): #expect(diameter < style.width && diameter < style.height)
            case .cartridge(let width, let height): #expect(width < style.width && height < style.height)
            }
        }
    }
}
