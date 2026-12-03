import SwiftUI

/// Pastille de genre.
struct Pill: View {
    let text: String

    var body: some View {
        Text(text)
            .textStyle(.caption)
            .padding(.horizontal, 12)
            .padding(.vertical, 6)
            .background(Color.surfaceRaised, in: .capsule)
    }
}

nonisolated enum GameStatus: String, Codable, CaseIterable, Sendable {
    case done = "fini"
    case playing = "en_cours"
    case todo = "a_faire"

    var label: String {
        switch self {
        case .done: "Fini"
        case .playing: "En cours"
        case .todo: "À faire"
        }
    }

    var icon: String {
        switch self {
        case .done: "checkmark"
        case .playing: "play"
        case .todo: "circle.dashed"
        }
    }
}

/// Statut posé sur une jaquette : la forme de l'icône suffit, sans la couleur.
struct StatusBadge: View {
    let status: GameStatus
    @ScaledMetric(relativeTo: .footnote) private var scaled = 26
    /// Plafonnée : au-delà, elle cacherait la jaquette.
    private var size: CGFloat { min(scaled, 36) }

    var body: some View {
        Image(systemName: status.icon)
            .font(.system(size: size * 0.46, weight: .bold))
            .foregroundStyle(status == .done ? Color.onAccent : .collection)
            .frame(width: size, height: size)
            .background(status == .done ? Color.collection : .background, in: .circle)
            .accessibilityLabel(status.label)
    }
}

/// Écran vide : dit quoi faire.
struct EmptyState: View {
    let icon: String
    let title: String
    let message: String

    var body: some View {
        VStack(spacing: 12) {
            Image(systemName: icon)
                .font(.system(.largeTitle))
                .foregroundStyle(Color.textSecondary)
                .accessibilityHidden(true)
            Text(title).textStyle(.title)
            Text(message).textStyle(.body, color: .textSecondary)
        }
        .multilineTextAlignment(.center)
        .padding(32)
        .frame(maxWidth: .infinity)
    }
}

/// Jeu dans une liste de résultats.
struct GameRow: View {
    let game: Game

    var body: some View {
        HStack(spacing: 14) {
            Cover(imageID: game.coverImageId, title: game.name)
                .frame(width: 56)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 4) {
                Text(game.name).textStyle(.headline)
                if let year = game.firstReleaseDate?.year {
                    Text(String(year)).textStyle(.caption, color: .textSecondary)
                }
                if !game.platforms.isEmpty {
                    Text(game.platforms.map(\.shortName).joined(separator: ", "))
                        .textStyle(.caption, color: .textSecondary)
                        .lineLimit(2)
                }
            }
            Spacer(minLength: 0)
        }
        .frame(minHeight: Spacing.touchTarget)
        .contentShape(.rect)
        .accessibilityElement(children: .combine)
    }
}
