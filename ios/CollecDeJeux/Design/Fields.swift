import SwiftUI

/// Choix exclusif en segments : modes de recherche, statut d'un jeu.
struct SegmentedChoice<Value: Hashable>: View {
    let options: [(value: Value, label: String)]
    @Binding var selection: Value
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        // En très grand texte, « Pas commencé » ne tient pas sur un tiers de ligne.
        let isStacked = typeSize.isAccessibilitySize && options.contains { $0.label.count > 8 }
        let layout = isStacked ? AnyLayout(VStackLayout(spacing: 4)) : AnyLayout(HStackLayout(spacing: 4))
        layout {
            ForEach(options, id: \.value) { option in
                let isSelected = option.value == selection
                Button { selection = option.value } label: {
                    Text(option.label)
                        .font(TextStyle.headline.font)
                        .lineLimit(1)
                        .minimumScaleFactor(0.5)
                        .foregroundStyle(isSelected ? Color.onAccent : .textSecondary)
                        .padding(.horizontal, 6)
                        .frame(maxWidth: .infinity, minHeight: Spacing.touchTarget)
                        .background(isSelected ? Color.collection : .clear, in: .rect(cornerRadius: Radius.card - 3))
                        .contentShape(.rect)
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(isSelected ? .isSelected : [])
            }
        }
        .padding(3)
        .background(Color.surfaceRaised, in: .rect(cornerRadius: Radius.card))
    }
}

struct SearchField: View {
    let prompt: String
    @Binding var text: String

    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: "magnifyingglass")
                .foregroundStyle(Color.textSecondary)
                .accessibilityHidden(true)
            TextField(prompt, text: $text, prompt: Text(prompt).foregroundStyle(Color.textSecondary))
                .textStyle(.body)
                .autocorrectionDisabled()
                .textInputAutocapitalization(.never)
                .submitLabel(.search)
            if !text.isEmpty {
                Button { text = "" } label: {
                    Image(systemName: "xmark")
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(Color.textSecondary)
                        .frame(width: Spacing.touchTarget, height: Spacing.touchTarget)
                        .contentShape(.rect)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Effacer")
            }
        }
        .padding(.leading, 14)
        .padding(.trailing, text.isEmpty ? 14 : 0)
        .frame(minHeight: 48)
        .background(Color.surfaceRaised, in: .rect(cornerRadius: Radius.card))
    }
}

/// Erreur de chargement, avec le moyen d'en sortir.
struct LoadFailure: View {
    let message: String
    let retry: () -> Void

    var body: some View {
        VStack(spacing: 16) {
            Text(message).textStyle(.body, color: .textSecondary).multilineTextAlignment(.center)
            Button("Réessayer", action: retry).buttonStyle(FilledButtonStyle()).frame(maxWidth: 220)
        }
        .padding(32)
        .frame(maxWidth: .infinity)
    }
}
