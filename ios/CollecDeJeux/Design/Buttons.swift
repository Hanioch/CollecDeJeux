import SwiftUI

/// Action principale d'un écran : fond plein, texte foncé.
struct FilledButtonStyle: ButtonStyle {
    var tint = Color.collection
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(TextStyle.button.font)
            .multilineTextAlignment(.center)
            .foregroundStyle(isEnabled ? Color.onAccent : .textSecondary)
            .padding(.horizontal, 16)
            .padding(.vertical, 10)
            .frame(maxWidth: .infinity, minHeight: 48)
            .background(isEnabled ? tint : .surfaceRaised, in: .rect(cornerRadius: Radius.card))
            .opacity(configuration.isPressed ? 0.75 : 1)
    }
}

/// Action secondaire en texte bleu.
struct LinkButtonStyle: ButtonStyle {
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(TextStyle.headline.font)
            .foregroundStyle(isEnabled ? Color.collection : .textSecondary)
            .frame(minHeight: Spacing.touchTarget)
            .contentShape(.rect)
            .opacity(configuration.isPressed ? 0.75 : 1)
    }
}

/// Boutons côte à côte, empilés quand le texte est très grand.
struct ActionRow<Content: View>: View {
    @ViewBuilder let content: Content
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        let layout = typeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(spacing: 12))
            : AnyLayout(HStackLayout(spacing: 12))
        layout { content }
    }
}

/// Bouton à deux états de la fiche jeu : « Collection » et « Envie ».
struct ToggleActionButton: View {
    let title: String
    let icon: String
    let tint: Color
    let isOn: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Label(title, systemImage: isOn ? "\(icon).fill" : icon)
                .font(TextStyle.button.font)
                .foregroundStyle(isOn ? Color.onAccent : tint)
                .padding(.horizontal, 12)
                .padding(.vertical, 10)
                .frame(maxWidth: .infinity, minHeight: 48)
                .background(isOn ? tint : .surfaceRaised, in: .rect(cornerRadius: Radius.card))
                .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isOn ? .isSelected : [])
    }
}
