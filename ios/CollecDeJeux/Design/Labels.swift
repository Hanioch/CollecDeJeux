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

/// Rond posé sur une jaquette qui s'ouvre en 3D.
struct BoxBadge: View {
    @ScaledMetric(relativeTo: .footnote) private var scaled = 26
    /// Plafonnée : au-delà, il cacherait la jaquette.
    private var size: CGFloat { min(scaled, 36) }

    var body: some View {
        Image(systemName: "play")
            .font(.system(size: size * 0.46, weight: .bold))
            .foregroundStyle(Color.collection)
            .frame(width: size, height: size)
            .background(Color.background, in: .circle)
            .padding(6)
    }
}

struct BoxButton: View {
    let title: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            BoxBadge()
                // Zone à toucher plus grande que le rond.
                .frame(minWidth: Spacing.touchTarget, minHeight: Spacing.touchTarget, alignment: .topTrailing)
                .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Boîte 3D, \(title)")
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
                if let release = game.releaseLabel {
                    Text(release).textStyle(.caption, color: .textSecondary)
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
