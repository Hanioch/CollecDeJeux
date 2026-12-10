import SwiftUI

/// Rangée de la recherche vide : les jeux les plus notés d'une console ou d'une catégorie.
struct DiscoverRow: Hashable, Identifiable {
    let title: String
    /// Route paginée du backend, par exemple `platforms/508/games`.
    let path: String

    var id: String { path }

    /// Identifiants IGDB. Xbox Series couvre la Series X et la Series S.
    static let platforms = [
        DiscoverRow(title: "PC", path: "platforms/6/games"),
        DiscoverRow(title: "Switch 2", path: "platforms/508/games"),
        DiscoverRow(title: "PS5", path: "platforms/167/games"),
        DiscoverRow(title: "Xbox Series X", path: "platforms/169/games"),
    ]

    /// « Action », « Horreur » et « Monde ouvert » sont des thèmes IGDB, le reste des genres.
    static let categories = [
        DiscoverRow(title: "Action", path: "themes/1/games"),
        DiscoverRow(title: "Aventure", path: "genres/31/games"),
        DiscoverRow(title: "Jeu de rôle", path: "genres/12/games"),
        DiscoverRow(title: "Tir", path: "genres/5/games"),
        DiscoverRow(title: "Plateforme", path: "genres/8/games"),
        DiscoverRow(title: "Monde ouvert", path: "themes/38/games"),
        DiscoverRow(title: "Combat", path: "genres/4/games"),
        DiscoverRow(title: "Course", path: "genres/10/games"),
        DiscoverRow(title: "Sport", path: "genres/14/games"),
        DiscoverRow(title: "Stratégie", path: "genres/15/games"),
        DiscoverRow(title: "Simulation", path: "genres/13/games"),
        DiscoverRow(title: "Réflexion", path: "genres/9/games"),
        DiscoverRow(title: "Horreur", path: "themes/19/games"),
        DiscoverRow(title: "Indépendant", path: "genres/32/games"),
    ]
}

/// Les listes restent chargées quand on tape une recherche puis qu'on l'efface.
@Observable
final class DiscoverModel {
    private var pagers: [String: GamePager] = [:]
    private let api: APIClient

    init(api: APIClient) { self.api = api }

    func pager(for row: DiscoverRow) -> GamePager {
        if let pager = pagers[row.path] { return pager }
        let pager = GamePager { [api] page in
            try await api.get(row.path, query: ["page": String(page)])
        }
        pagers[row.path] = pager
        return pager
    }
}

struct DiscoverView: View {
    let model: DiscoverModel

    var body: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 28) {
                section("Consoles", rows: DiscoverRow.platforms)
                section("Catégories", rows: DiscoverRow.categories)
            }
            .padding(.vertical, 8)
            .padding(.bottom, Spacing.gutter)
        }
        .scrollDismissesKeyboard(.immediately)
    }

    @ViewBuilder private func section(_ title: String, rows: [DiscoverRow]) -> some View {
        Text(title)
            .textStyle(.title)
            .padding(.horizontal, Spacing.gutter)
            .accessibilityAddTraits(.isHeader)
        ForEach(rows) { row in
            DiscoverShelf(row: row, pager: model.pager(for: row))
        }
    }
}

/// Titre, lien « Tout voir » et jaquettes qui défilent de côté. La suite se charge en approchant du bout.
private struct DiscoverShelf: View {
    let row: DiscoverRow
    let pager: GamePager

    private static let coverWidth: CGFloat = 112

    var body: some View {
        if !(pager.hasLoaded && pager.games.isEmpty) {
            VStack(alignment: .leading, spacing: 10) {
                header
                ScrollView(.horizontal) {
                    LazyHStack(alignment: .top, spacing: 12) {
                        ForEach(pager.games) { game in
                            NavigationLink(value: game) { card(game) }
                                .buttonStyle(.plain)
                                .onAppear { Task { await pager.loadMoreIfNeeded(after: game) } }
                        }
                        trailer
                    }
                    .padding(.horizontal, Spacing.gutter)
                }
                .scrollIndicators(.hidden)
            }
            .task { if !pager.hasLoaded { await pager.loadMore() } }
        }
    }

    private var header: some View {
        HStack(alignment: .firstTextBaseline) {
            Text(row.title).textStyle(.headline).accessibilityAddTraits(.isHeader)
            Spacer()
            NavigationLink(value: row) { Text("Tout voir") }
                .buttonStyle(LinkButtonStyle())
                .accessibilityLabel("Tout voir : \(row.title)")
        }
        .padding(.horizontal, Spacing.gutter)
    }

    private func card(_ game: Game) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Cover(imageID: game.coverImageId, title: game.name)
            Text(game.name)
                .textStyle(.caption, color: .textPrimary)
                .lineLimit(2, reservesSpace: true)
        }
        .frame(width: Self.coverWidth)
        .contentShape(.rect)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(game.name)
    }

    @ViewBuilder private var trailer: some View {
        if pager.error != nil {
            Button { Task { await pager.loadMore() } } label: {
                Label("Réessayer", systemImage: "arrow.clockwise")
            }
            .buttonStyle(LinkButtonStyle())
            .frame(width: Self.coverWidth, height: Self.coverWidth * 374 / 264)
        } else if pager.isLoading {
            ProgressView()
                .tint(.textSecondary)
                .frame(width: pager.games.isEmpty ? Self.coverWidth : 44, height: Self.coverWidth * 374 / 264)
        }
    }
}

/// Liste complète d'une rangée, ouverte par « Tout voir ».
struct DiscoverRowView: View {
    let row: DiscoverRow
    @State private var pager: GamePager

    init(row: DiscoverRow, api: APIClient) {
        self.row = row
        _pager = State(initialValue: GamePager { page in
            try await api.get(row.path, query: ["page": String(page)])
        })
    }

    var body: some View {
        Screen(row.title, isPushed: true) {
            GameList(pager: pager, emptyTitle: "Aucun jeu", emptyMessage: "IGDB n'a pas de jeu noté ici.")
        }
        .task { if !pager.hasLoaded { await pager.loadMore() } }
    }
}
