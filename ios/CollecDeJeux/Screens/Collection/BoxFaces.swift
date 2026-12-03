import SwiftUI

/// Tout ce qui est imprimé sur la boîte. Un millimètre vaut quatre points.
struct BoxFaces {
    static let scale = 4.0

    var box: GameBox
    var cover: UIImage?
    var detail: GameDetail?
    var synopsis: String?

    var style: CaseStyle { .of(platform) }
    private var game: Game { box.game }
    private var platform: Platform { box.platform }
    private var copy: CollectionItem? { box.copy }

    private var width: CGFloat { style.width * Self.scale }
    private var height: CGFloat { style.height * Self.scale }
    private var ink: Color { Color(hex: style.bandText) }

    var front: some View {
        let art = CGSize(width: width, height: height - style.bandHeight * Self.scale)
        return VStack(spacing: 0) {
            ConsoleBand(platform: platform, height: style.bandHeight * Self.scale)
            ZStack {
                Color.surfaceRaised
                if let cover {
                    // Une boîte carrée couperait trop la jaquette : elle y tient en entier.
                    let cut = 1 - (cover.size.width / cover.size.height) / (art.width / art.height)
                    Image(uiImage: cover)
                        .resizable()
                        .aspectRatio(contentMode: abs(cut) < 0.2 ? .fill : .fit)
                } else {
                    text(game.name, size: 40, weight: "Bold").multilineTextAlignment(.center).padding(40)
                }
            }
            .frame(width: art.width, height: art.height)
            .clipped()
        }
        .frame(width: width, height: height)
    }

    var back: some View {
        VStack(alignment: .leading, spacing: 22) {
            text(game.name, size: 34, weight: "Bold").lineLimit(3)
            if let synopsis {
                text(synopsis, size: 20).lineSpacing(5).truncationMode(.tail)
            }
            Spacer(minLength: 0)
            if let detail {
                VStack(alignment: .leading, spacing: 6) {
                    line("Développeur", detail.developers.map(\.name))
                    line("Éditeur", detail.publishers.map(\.name))
                    line("Genres", detail.genres.map(\.name))
                }
                .fixedSize(horizontal: false, vertical: true)
            }
            if let release = game.releaseLabel { text(release, size: 18, color: .textSecondary) }
        }
        .padding(36)
        .frame(width: width, height: height, alignment: .topLeading)
        .background(Color.surfaceRaised)
    }

    /// Lu de haut en bas, comme sur une vraie tranche.
    var spine: some View {
        HStack(spacing: 24) {
            Text(style.label(for: platform)).font(.custom("Manrope-Bold", fixedSize: 22))
                .foregroundStyle(ink)
                .padding(.horizontal, 20)
                .frame(maxHeight: .infinity)
                .background(Color(hex: style.band))
                .fixedSize(horizontal: true, vertical: false)
            text(game.name, size: 26, weight: "Bold").lineLimit(1).minimumScaleFactor(0.6)
            Spacer(minLength: 20)
        }
        .frame(width: height, height: style.depth * Self.scale)
        .background(Color.surfaceRaised)
        .rotationEffect(.degrees(90))
        .frame(width: style.depth * Self.scale, height: height)
    }

    /// Le livret : ce que tu sais de ton exemplaire.
    var booklet: some View {
        VStack(alignment: .leading, spacing: 24) {
            text(game.name, size: 34, weight: "Bold").lineLimit(4)
            if let copy {
                fact("Statut", copy.status.label)
                fact("Édition", copy.edition)
                fact("Format", copy.format.label)
                fact("Ajouté le", copy.addedAt.formatted(
                    .dateTime.day().month(.wide).year().locale(Locale(identifier: "fr_FR"))
                ))
            } else if box.isWished {
                text("Dans tes envies", size: 26, color: .wish)
            } else {
                text("Pas dans ta collection", size: 26, color: .textSecondary)
            }
            Spacer(minLength: 0)
        }
        .padding(36)
        .frame(width: width - 32, height: height - 32, alignment: .topLeading)
        .background(Color.surfaceRaised, in: .rect(cornerRadius: 8))
        .padding(16)
        .background(Color(hex: style.plastic))
    }

    /// Fond de la boîte, avec l'emplacement du disque ou de la cartouche.
    var tray: some View {
        ZStack {
            Color(hex: style.plastic)
            Color.black.opacity(0.18).clipShape(.rect(cornerRadius: 12)).padding(16)
            Group {
                switch style.media {
                case .disc(let diameter):
                    Circle().frame(width: (diameter + 4) * Self.scale)
                case .cartridge(let width, let height):
                    RoundedRectangle(cornerRadius: 10)
                        .frame(width: (width + 4) * Self.scale, height: (height + 4) * Self.scale)
                }
            }
            .foregroundStyle(Color.black.opacity(0.3))
            if !hasMedia {
                text(copy == nil ? "Pas encore à toi" : "Version digitale", size: 26, weight: "Bold")
                    .padding(.horizontal, 24)
                    .padding(.vertical, 14)
                    .background(Color.background, in: .rect(cornerRadius: 12))
            }
        }
        .frame(width: width, height: height)
    }

    /// Rien dans la boîte d'un jeu digital ou qu'on n'a pas.
    var hasMedia: Bool { copy?.format == .physical }

    var media: some View {
        let size = switch style.media {
        case .disc(let diameter): CGSize(width: diameter, height: diameter)
        case .cartridge(let width, let height): CGSize(width: width, height: height)
        }
        let points = CGSize(width: size.width * Self.scale, height: size.height * Self.scale)
        return ZStack {
            Color.surfaceRaised
            if let cover { Image(uiImage: cover).resizable().scaledToFill() }
        }
        .frame(width: points.width, height: points.height)
        .clipped()
        .overlay(alignment: .top) {
            if case .cartridge = style.media { ConsoleBand(platform: platform, height: points.height * 0.16) }
        }
        .overlay {
            if case .disc = style.media {
                ZStack {
                    Circle().strokeBorder(Color(hex: 0xC9CED6), lineWidth: 6)
                    Circle().fill(Color(hex: 0xC9CED6)).frame(width: points.width * 0.3)
                    Circle().fill(Color(hex: style.plastic)).frame(width: points.width * 0.125)
                }
            }
        }
    }

    private func text(_ string: String, size: CGFloat, weight: String = "Medium", color: Color = .textPrimary) -> Text {
        Text(string).font(.custom("Manrope-\(weight)", fixedSize: size)).foregroundStyle(color)
    }

    private func fact(_ label: String, _ value: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            text(label, size: 19, color: .textSecondary)
            text(value, size: 26, weight: "SemiBold")
        }
    }

    @ViewBuilder private func line(_ label: String, _ values: [String]) -> some View {
        if !values.isEmpty {
            text("\(label) : \(values.joined(separator: ", "))", size: 18, color: .textSecondary).lineLimit(2)
        }
    }
}
