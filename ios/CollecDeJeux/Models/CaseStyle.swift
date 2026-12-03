import Foundation

/// Boîte d'un jeu selon sa console : taille en millimètres, couleurs, disque ou cartouche.
/// Le nom de la console est écrit avec la police de l'app : les logos sont des marques déposées.
nonisolated struct CaseStyle: Equatable, Sendable {
    enum Media: Equatable, Sendable {
        case disc(diameter: Double)
        case cartridge(width: Double, height: Double)
    }

    var name: String?
    var width = 135.0
    var height = 190.0
    var depth = 14.0
    var plastic: UInt32 = 0x23272E
    var band: UInt32 = 0x23272E
    var bandText: UInt32 = 0xFFFFFF
    var media = Media.disc(diameter: 120)

    /// Haut de la face avant.
    var bandHeight: Double { height * 0.07 }

    /// Par identifiant IGDB. Les autres consoles ont un boîtier gris neutre.
    static func of(_ platform: Platform) -> CaseStyle { known[platform.id] ?? CaseStyle() }

    func label(for platform: Platform) -> String { name ?? platform.name }

    private static let known: [Int: CaseStyle] = [
        // PlayStation. Boîtes Blu-ray un peu plus hautes qu'en vrai, pour ne pas couper les jaquettes.
        7: cardCase(0x1B1B1D, band: 0x1B1B1D, media: .disc(diameter: 120)),
        8: CaseStyle(plastic: 0x17181B, band: 0x17181B),
        9: CaseStyle(height: 180, plastic: 0xB9BEC6, band: 0x17181B),
        48: CaseStyle(height: 180, plastic: 0x1F4FB5, band: 0x00439C),
        167: CaseStyle(height: 180, plastic: 0x2A5FC9, band: 0xFFFFFF, bandText: 0x0B0D10),
        38: CaseStyle(name: "PSP", width: 105, height: 178, plastic: 0xB9BEC6, band: 0x17181B, media: .disc(diameter: 60)),
        46: CaseStyle(name: "PS Vita", width: 105, height: 150, plastic: 0x1F5FC4, band: 0x0070D1,
                      media: .cartridge(width: 22, height: 30)),
        // Xbox
        11: CaseStyle(plastic: 0x2E7D32, band: 0x17181B, bandText: 0x9BE564),
        12: CaseStyle(plastic: 0x5FA83A, band: 0xF2F3F5, bandText: 0x2B6A12),
        49: CaseStyle(height: 180, plastic: 0x107C10, band: 0x107C10),
        169: CaseStyle(name: "Xbox Series X|S", height: 180, plastic: 0x107C10, band: 0x17181B),
        // Nintendo
        130: CaseStyle(width: 112, height: 170, depth: 11, plastic: 0xD9DCE1, band: 0xD7000F,
                       media: .cartridge(width: 22, height: 31)),
        508: CaseStyle(width: 112, height: 170, depth: 11, plastic: 0xC4000E, band: 0xD7000F,
                       media: .cartridge(width: 22, height: 31)),
        5: CaseStyle(plastic: 0xF2F3F5, band: 0xF2F3F5, bandText: 0x4A5563),
        41: CaseStyle(plastic: 0x0086B3, band: 0x007AA3),
        21: CaseStyle(name: "GameCube", plastic: 0x17181B, band: 0x4B3F8F, media: .disc(diameter: 80)),
        20: handheld(0x17181B, band: 0x5B6470),
        159: handheld(0x17181B, band: 0x5B6470),
        37: handheld(0xF2F3F5, band: 0xC4000E),
        137: handheld(0xF2F3F5, band: 0xC4000E),
        4: cardCase(0x2B2F86, band: 0x2B2F86, media: .cartridge(width: 100, height: 70)),
        18: cardCase(0x2A2D33, band: 0x2A2D33, media: .cartridge(width: 92, height: 102), name: "NES"),
        19: cardCase(0x3A3D45, band: 0x3A3D45, media: .cartridge(width: 104, height: 68), name: "Super Nintendo"),
        33: cardCase(0x5B6470, band: 0x4A5563, media: .cartridge(width: 57, height: 65)),
        22: cardCase(0x6A3FA0, band: 0x6A3FA0, media: .cartridge(width: 57, height: 65)),
        24: cardCase(0x33348E, band: 0x33348E, media: .cartridge(width: 57, height: 35)),
        // Sega
        29: CaseStyle(name: "Mega Drive", depth: 22, plastic: 0x17181B, band: 0x17181B,
                      media: .cartridge(width: 100, height: 70)),
        64: CaseStyle(name: "Master System", depth: 22, plastic: 0xE4E6EA, band: 0xE4E6EA, bandText: 0xB00020,
                      media: .cartridge(width: 92, height: 72)),
        35: cardCase(0x17181B, band: 0x17181B, media: .cartridge(width: 66, height: 68), name: "Game Gear"),
        32: cardCase(0x17181B, band: 0x17181B, media: .disc(diameter: 120), name: "Saturn"),
        23: cardCase(0xE4E6EA, band: 0xD95F00, media: .disc(diameter: 120)),
        // Ordinateurs
        6: CaseStyle(name: "PC"),
    ]

    /// DS et 3DS : boîtier presque carré.
    private static func handheld(_ plastic: UInt32, band: UInt32) -> CaseStyle {
        CaseStyle(width: 125, height: 137, depth: 13, plastic: plastic, band: band, media: .cartridge(width: 33, height: 35))
    }

    /// CD et cartons : carré.
    private static func cardCase(_ plastic: UInt32, band: UInt32, media: Media, name: String? = nil) -> CaseStyle {
        CaseStyle(name: name, width: 130, height: 136, depth: 16, plastic: plastic, band: band, media: media)
    }
}
