import SwiftUI

/// Réglages du lot, puis ajustements jeu par jeu.
struct BatchForm: View {
    let add: ([CollectionItem]) -> Void
    @State private var batch: Batch
    @State private var expanded: Int?
    @Environment(\.dismiss) private var dismiss

    init(games: [Game], owned: [Int: Set<Int>], add: @escaping ([CollectionItem]) -> Void) {
        self.add = add
        _batch = State(initialValue: Batch(games: games, owned: owned))
    }

    var body: some View {
        let platforms = batch.platforms
        let missing = batch.missing
        let readyCount = batch.games.count - missing.count
        let isReady = readyCount > 0 && (batch.platform != nil || missing.isEmpty)
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 24) {
                Text("Ajouter \(counted(batch.games.count, "jeu", "jeux"))")
                    .textStyle(.title)
                    .accessibilityAddTraits(.isHeader)
                section("Plateforme") {
                    ChipChoice(
                        options: platforms.map { (Optional($0.platform), "\($0.platform.shortName) (\($0.count))") },
                        selection: $batch.platform
                    )
                }
                section("Format") {
                    SegmentedChoice(options: GameFormat.allCases.map { ($0, $0.label) }, selection: $batch.format)
                }
                section("Statut") {
                    SegmentedChoice(options: GameStatus.allCases.map { ($0, $0.gameLabel) }, selection: $batch.status)
                }
                VStack(alignment: .leading, spacing: 4) {
                    Text("Jeu par jeu").textStyle(.title).accessibilityAddTraits(.isHeader)
                    if batch.platform != nil, !missing.isEmpty {
                        Text("Plateforme à choisir pour \(counted(missing.count, "jeu", "jeux")). Sans ce choix, seuls les autres sont ajoutés.")
                            .textStyle(.body, color: .textSecondary)
                    }
                }
                LazyVStack(spacing: 0) {
                    ForEach(batch.games) { row($0) }
                }
            }
            .padding(Spacing.gutter)
            .padding(.top, 12)
        }
        .flatScroll()
        .safeAreaInset(edge: .bottom, spacing: 0) {
            Button(isReady ? "Ajouter \(counted(readyCount, "jeu", "jeux"))" : "Choisis une plateforme") {
                add(batch.items)
                dismiss()
            }
            .buttonStyle(FilledButtonStyle())
            .disabled(!isReady)
            .padding(.horizontal, Spacing.gutter)
            .padding(.vertical, 10)
            .background(Color.background)
            .overlay(alignment: .top) { Rectangle().fill(Color.separatorLine).frame(height: 1) }
        }
        .presentationBackground(Color.background)
        .presentationDragIndicator(.visible)
    }

    private func section(_ title: String, @ViewBuilder content: () -> some View) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(title).textStyle(.headline).accessibilityAddTraits(.isHeader)
            content()
        }
    }

    private func row(_ game: Game) -> some View {
        let isExpanded = expanded == game.id
        return VStack(alignment: .leading, spacing: 12) {
            Button { expanded = isExpanded ? nil : game.id } label: {
                HStack(spacing: 12) {
                    Cover(imageID: game.coverImageId, title: game.name).frame(width: 40).accessibilityHidden(true)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(game.name).textStyle(.headline)
                        summary(game)
                    }
                    Spacer(minLength: 0)
                    Image(systemName: isExpanded ? "chevron.up" : "chevron.down")
                        .foregroundStyle(Color.textSecondary)
                        .accessibilityHidden(true)
                }
                .contentShape(.rect)
            }
            .buttonStyle(.plain)
            .accessibilityHint(isExpanded ? "Referme les réglages" : "Ouvre les réglages de ce jeu")
            if isExpanded {
                let options = batch.options(for: game)
                if !options.isEmpty {
                    ChipChoice(options: options.map { (Optional($0), $0.shortName) }, selection: Binding {
                        batch.platform(for: game)
                    } set: {
                        batch.adjustments[game.id, default: .init()].platform = $0
                    })
                }
                SegmentedChoice(options: GameFormat.allCases.map { ($0, $0.label) }, selection: Binding {
                    batch.format(for: game)
                } set: {
                    batch.adjustments[game.id, default: .init()].format = $0
                })
                SegmentedChoice(options: GameStatus.allCases.map { ($0, $0.gameLabel) }, selection: Binding {
                    batch.status(for: game)
                } set: {
                    batch.adjustments[game.id, default: .init()].status = $0
                })
            }
        }
        .padding(.vertical, 10)
        .overlay(alignment: .bottom) { Rectangle().fill(Color.separatorLine).frame(height: 1) }
    }

    @ViewBuilder private func summary(_ game: Game) -> some View {
        if let platform = batch.platform(for: game) {
            Text("\(platform.shortName), \(batch.format(for: game).label.lowercased()), \(batch.status(for: game).gameLabel.lowercased())")
                .textStyle(.caption, color: .textSecondary)
        } else if !batch.options(for: game).isEmpty {
            Text("Plateforme à choisir").textStyle(.caption, color: .collection)
        } else {
            Text(game.platforms.isEmpty ? "Aucune plateforme connue" : "Déjà possédé sur toutes ses plateformes")
                .textStyle(.caption, color: .textSecondary)
        }
    }
}
