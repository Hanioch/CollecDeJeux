#if DEBUG
import SwiftUI

/// Tous les composants sur un écran. Lancer l'app avec l'argument « -gallery ».
struct GalleryView: View {
    @State private var owned = true
    @State private var wished = false

    private let games = [
        Game(id: 1942, name: "The Witcher 3: Wild Hunt", coverImageId: "coaarl", firstReleaseDate: Day("2015-05-19"),
             platforms: [
                 Platform(id: 130, name: "Nintendo Switch", abbreviation: "Switch", logoImageId: ""),
                 Platform(id: 167, name: "PlayStation 5", abbreviation: "PS5", logoImageId: ""),
             ]),
        Game(id: 2, name: "Jeu sans jaquette", coverImageId: "", firstReleaseDate: nil, platforms: []),
    ]

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 28) {
                VStack(alignment: .leading, spacing: 20) {
                    Text("Étagère").textStyle(.screenTitle)
                    Text("Titre de section").textStyle(.title)
                    Text("Texte courant, lisible et sans effet.").textStyle(.body)
                    Text("Texte secondaire").textStyle(.caption, color: .textSecondary)
                    HStack { Pill(text: "Aventure"); Pill(text: "Jeu de rôle") }
                    ActionRow {
                        ToggleActionButton(title: "Collection", icon: "shippingbox", tint: .collection, isOn: owned) {
                            owned.toggle()
                        }
                        ToggleActionButton(title: "Envie", icon: "heart", tint: .wish, isOn: wished) {
                            wished.toggle()
                        }
                    }
                    Button("Ajouter 3 jeux à ma collection") {}.buttonStyle(FilledButtonStyle())
                    Button("Indisponible") {}.buttonStyle(FilledButtonStyle()).disabled(true)
                    ForEach(games) { GameRow(game: $0) }
                }
                .padding(.horizontal, Spacing.gutter)
                ShelfRow(items: games) { game in
                    Cover(imageID: game.coverImageId, title: game.name)
                        .overlay(alignment: .topTrailing) {
                            StatusBadge(status: game.id == 2 ? .playing : .done).padding(6)
                        }
                } label: { _ in
                    Text("PS5").textStyle(.caption, color: .textSecondary)
                }
            }
            .padding(.vertical, Spacing.gutter)
        }
        .flatScroll()
    }
}
#endif
