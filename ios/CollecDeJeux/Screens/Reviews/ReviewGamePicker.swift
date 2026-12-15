import SwiftUI

/// Choix du jeu à noter depuis Mes avis : ceux pas encore notés d'abord, puis ceux qu'on peut re-noter.
/// Toucher un jeu ferme la liste et ouvre sa fiche de note.
struct ReviewGamePicker: View {
    let onPick: (Game) -> Void
    @Environment(Library.self) private var library
    @Environment(\.dismiss) private var dismiss
    @State private var query = ""

    /// Au-delà, la liste a une recherche.
    static let searchFrom = 10

    private var owned: [Game] {
        library.ownedGames.sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
    }

    private var visible: [Game] {
        let search = query.trimmingCharacters(in: .whitespacesAndNewlines)
        return owned.filter { search.isEmpty || $0.name.localizedStandardContains(search) }
    }

    var body: some View {
        let owned = self.owned
        let visible = self.visible
        let toRate = visible.filter { library.review(of: $0) == nil }
        let rated = visible.filter { library.review(of: $0) != nil }
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                Text("Quel jeu noter ?").textStyle(.title).accessibilityAddTraits(.isHeader)
                if owned.isEmpty {
                    Text("Ajoute d'abord des jeux à ta collection pour pouvoir les noter.")
                        .textStyle(.body, color: .textSecondary)
                } else {
                    if owned.count > Self.searchFrom {
                        SearchField(prompt: "Rechercher dans ma collection", text: $query)
                    }
                    if visible.isEmpty {
                        Text("Aucun jeu ne correspond.")
                            .textStyle(.body, color: .textSecondary)
                            .frame(maxWidth: .infinity)
                    }
                    section("À noter", toRate)
                    section("Déjà notés", rated)
                }
            }
            .padding(Spacing.gutter)
            .padding(.top, 12)
        }
        .scrollDismissesKeyboard(.interactively)
        .flatScroll()
        .presentationBackground(Color.background)
        .presentationDragIndicator(.visible)
    }

    @ViewBuilder private func section(_ title: String, _ games: [Game]) -> some View {
        if !games.isEmpty {
            VStack(alignment: .leading, spacing: 8) {
                Text(title).textStyle(.caption, color: .textSecondary).accessibilityAddTraits(.isHeader)
                VStack(spacing: 0) {
                    ForEach(Array(games.enumerated()), id: \.element.id) { index, game in
                        row(game, isLast: index == games.count - 1)
                    }
                }
                .padding(.horizontal, 12)
                .background(Color.surface, in: .rect(cornerRadius: Radius.card))
            }
        }
    }

    private func row(_ game: Game, isLast: Bool) -> some View {
        let score = library.review(of: game)?.score
        return Button {
            onPick(game)
            dismiss()
        } label: {
            HStack(spacing: 12) {
                Cover(imageID: game.coverImageId, title: game.name)
                    .frame(width: 36)
                    .accessibilityHidden(true)
                Text(game.name).textStyle(.headline).lineLimit(2).multilineTextAlignment(.leading)
                Spacer(minLength: 8)
                if let score { ScoreBadge(score: score) }
            }
            .padding(.vertical, 8)
            .overlay(alignment: .bottom) {
                if !isLast { Rectangle().fill(Color.separatorLine).frame(height: 1) }
            }
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(score.map { "Modifier mon avis sur \(game.name), \($0) sur \(Review.maxScore)" } ?? "Noter \(game.name)")
        .accessibilityAddTraits(.isButton)
    }
}
