import SwiftUI

/// La collection rangée comme sur une vraie étagère : seulement les tranches, debout.
/// Toucher une tranche la tire de la rangée, puis la boîte s'ouvre en 3D.
struct SpineShelf: View {
    let entries: [Shelf.Entry]
    /// Le jeu tiré de la rangée, nil quand tout est rangé.
    let pulled: UUID?
    let onPull: (Shelf.Entry) -> Void

    @State private var width: CGFloat = 0

    /// Un millimètre de boîte vaut ce nombre de points.
    static let scale: CGFloat = 0.86
    private static let gap: CGFloat = 2

    var body: some View {
        VStack(spacing: 26) {
            ForEach(Array(rows.enumerated()), id: \.offset) { _, row in
                VStack(spacing: 0) {
                    HStack(alignment: .bottom, spacing: Self.gap) {
                        ForEach(row) { entry in
                            Button { onPull(entry) } label: {
                                Spine(game: entry.game, platform: entry.platform)
                            }
                            .buttonStyle(SpineStyle())
                            .offset(y: pulled == entry.id ? -34 : 0)
                            .scaleEffect(pulled == entry.id ? 1.06 : 1, anchor: .bottom)
                            .zIndex(pulled == entry.id ? 1 : 0)
                            .contextMenu {
                                NavigationLink(value: entry.game) {
                                    Label("Voir la fiche", systemImage: "info.circle")
                                }
                            }
                            .accessibilityLabel([entry.game.name, entry.platform.name, entry.status?.label]
                                .compactMap(\.self).joined(separator: ", "))
                            .accessibilityHint("Sort la boîte en 3D")
                        }
                        Spacer(minLength: 0)
                    }
                    .padding(.horizontal, 10)
                    Plank()
                }
            }
        }
        .padding(.horizontal, Spacing.gutter)
        .frame(maxWidth: .infinity)
        .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { width = $0 }
        .animation(.spring(duration: 0.35, bounce: 0.3), value: pulled)
    }

    /// Les tranches remplissent chaque planche de gauche à droite, à l'épaisseur de leur boîte.
    private var rows: [[Shelf.Entry]] {
        let room = max(width - Spacing.gutter * 2 - 20, 120)
        var rows: [[Shelf.Entry]] = [[]]
        var used: CGFloat = 0
        for entry in entries {
            let thickness = Spine.thickness(CaseStyle.of(entry.platform))
            if used + thickness > room, !rows[rows.count - 1].isEmpty {
                rows.append([])
                used = 0
            }
            rows[rows.count - 1].append(entry)
            used += thickness + Self.gap
        }
        return rows
    }
}

/// Tranche d'une boîte : bandeau de la console en haut, titre lu de haut en bas.
struct Spine: View {
    let game: Game
    let platform: Platform

    static func thickness(_ style: CaseStyle) -> CGFloat {
        // Les boîtes fines restent assez larges pour lire le titre.
        max(style.depth * 2.3, 26)
    }

    var body: some View {
        let style = CaseStyle.of(platform)
        let thickness = Self.thickness(style)
        let height = style.height * SpineShelf.scale
        let ink = Color(hex: Self.readable(on: style.plastic))
        HStack(spacing: 8) {
            // Nom court : la tranche est étroite, le titre du jeu passe avant.
            Text(style.name ?? platform.shortName)
                .font(.custom("Manrope-Bold", fixedSize: 9))
                .foregroundStyle(Color(hex: style.bandText))
                .lineLimit(1)
                .padding(.horizontal, 6)
                .frame(maxHeight: .infinity)
                .background(Color(hex: style.band))
                .fixedSize(horizontal: true, vertical: false)
            Text(game.name)
                .font(.custom("Manrope-Bold", fixedSize: min(13, thickness * 0.42)))
                .foregroundStyle(ink)
                .lineLimit(1)
                .minimumScaleFactor(0.55)
            Spacer(minLength: 6)
        }
        .frame(width: height, height: thickness)
        .background(Color(hex: style.plastic))
        .rotationEffect(.degrees(90))
        .frame(width: thickness, height: height)
        // Le relief du plastique : un reflet à gauche, une ombre à droite.
        .overlay {
            LinearGradient(
                stops: [
                    .init(color: .white.opacity(0.22), location: 0),
                    .init(color: .white.opacity(0.04), location: 0.25),
                    .init(color: .clear, location: 0.6),
                    .init(color: .black.opacity(0.35), location: 1),
                ],
                startPoint: .leading, endPoint: .trailing
            )
            .allowsHitTesting(false)
        }
        .clipShape(.rect(cornerRadius: 2))
        .shadow(color: .black.opacity(0.4), radius: 2, x: 1, y: 0)
    }

    /// Texte sombre sur plastique clair, blanc sinon.
    static func readable(on plastic: UInt32) -> UInt32 {
        let r = Double((plastic >> 16) & 0xFF), g = Double((plastic >> 8) & 0xFF), b = Double(plastic & 0xFF)
        return (0.299 * r + 0.587 * g + 0.114 * b) > 150 ? 0x16181C : 0xF2F3F5
    }
}

/// La planche sous une rangée.
private struct Plank: View {
    var body: some View {
        VStack(spacing: 0) {
            Rectangle().fill(Color.separatorLine.mix(with: .white, by: 0.12)).frame(height: 5)
            Rectangle().fill(Color.separatorLine).frame(height: 9)
        }
        .clipShape(.rect(cornerRadius: 2))
        .shadow(color: .black.opacity(0.45), radius: 6, y: 5)
        .accessibilityHidden(true)
    }
}

/// Appuyer enfonce un peu la tranche, comme un doigt qui l'accroche.
private struct SpineStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .brightness(configuration.isPressed ? 0.08 : 0)
            .offset(y: configuration.isPressed ? -4 : 0)
            .animation(.snappy(duration: 0.15), value: configuration.isPressed)
    }
}
