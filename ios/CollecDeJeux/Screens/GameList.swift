import SwiftUI

/// Lignes d'une liste paginée, avec chargement, erreur et liste vide.
struct GameList: View {
    let pager: GamePager
    let emptyTitle: String
    let emptyMessage: String

    var body: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 0) {
                ForEach(pager.games) { game in
                    NavigationLink(value: game) {
                        GameRow(game: game)
                            .padding(.vertical, 14)
                            .overlay(alignment: .bottom) {
                                if game.id != pager.games.last?.id {
                                    Rectangle().fill(Color.separatorLine).frame(height: 1)
                                }
                            }
                            .contentShape(.rect)
                    }
                    .buttonStyle(.plain)
                    // Tâche détachée de la ligne : défiler vite n'annule pas le chargement.
                    .onAppear { Task { await pager.loadMoreIfNeeded(after: game) } }
                }
                footer
            }
            .padding(.horizontal, Spacing.gutter)
            .padding(.bottom, Spacing.gutter)
        }
        .scrollDismissesKeyboard(.immediately)
    }

    @ViewBuilder private var footer: some View {
        if let error = pager.error {
            LoadFailure(message: error) { Task { await pager.loadMore() } }
        } else if pager.isLoading {
            ProgressView().tint(.textSecondary).frame(maxWidth: .infinity).padding(24)
        } else if pager.hasLoaded, pager.games.isEmpty {
            EmptyState(icon: "magnifyingglass", title: emptyTitle, message: emptyMessage)
        }
    }
}
