import SwiftUI

private nonisolated struct GenreStats: Decodable, Sendable {
    let byGenre: [StatLine]
}

/// Statut et console viennent de la bibliothèque. Les genres sont comptés par le serveur.
struct StatsView: View {
    let api: APIClient
    @Environment(Library.self) private var library
    @Environment(OfflineStore.self) private var store
    @State private var genres: [StatLine]?
    @State private var error: String?

    var body: some View {
        let shelf = Shelf(items: library.items, wishes: [])
        Screen("Statistiques", isPushed: true) {
            ScrollView {
                if library.items.isEmpty {
                    EmptyState(icon: "chart.bar", title: "Pas encore de statistiques", message: "Ajoute un jeu à ta collection.")
                } else {
                    VStack(alignment: .leading, spacing: 32) {
                        StatSection(title: "Par statut", lines: shelf.byStatus)
                        StatSection(title: "Par console", lines: shelf.byPlatform)
                        if let genres {
                            StatSection(title: "Par genre", note: "Un jeu peut compter dans plusieurs genres.", lines: genres)
                        } else if let error {
                            LoadFailure(message: error) { Task { await load() } }
                        } else {
                            ProgressView().tint(.textSecondary).frame(maxWidth: .infinity)
                        }
                    }
                    .padding(.horizontal, Spacing.gutter)
                    .padding(.vertical, 12)
                }
            }
        }
        .task { await load() }
    }

    private func load() async {
        error = nil
        do {
            let stats: GenreStats = try await store.get("stats", from: api)
            genres = stats.byGenre
        } catch {
            if !(error is CancellationError), genres == nil { self.error = error.localizedDescription }
        }
    }
}

private struct StatSection: View {
    let title: String
    var note: String?
    let lines: [StatLine]

    var body: some View {
        let longest = max(1, lines.map(\.count).max() ?? 1)
        if !lines.isEmpty {
            VStack(alignment: .leading, spacing: 14) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(title).textStyle(.title).accessibilityAddTraits(.isHeader)
                    if let note { Text(note).textStyle(.caption, color: .textSecondary) }
                }
                ForEach(lines) { line in
                    VStack(spacing: 6) {
                        HStack(alignment: .firstTextBaseline) {
                            Text(line.name).textStyle(.body)
                            Spacer()
                            Text(String(line.count)).textStyle(.headline).monospacedDigit()
                        }
                        GeometryReader { area in
                            Capsule().fill(Color.surfaceRaised)
                            Capsule().fill(Color.collection)
                                .frame(width: area.size.width * CGFloat(line.count) / CGFloat(longest))
                        }
                        .frame(height: 6)
                        .accessibilityHidden(true)
                    }
                    .accessibilityElement(children: .combine)
                }
            }
        }
    }
}
