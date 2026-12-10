import SwiftUI

/// Note sur 20 et avis libre d'un jeu de la collection.
struct ReviewForm: View {
    let game: Game
    let existing: Review?
    @Environment(Library.self) private var library
    @Environment(\.dismiss) private var dismiss
    @State private var score: Int
    @State private var text: String
    @State private var confirmsDeletion = false

    private static let maxLength = 5000

    init(game: Game, existing: Review?) {
        self.game = game
        self.existing = existing
        _score = State(initialValue: existing?.score ?? 10)
        _text = State(initialValue: existing?.text ?? "")
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 24) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(existing == nil ? "Noter ce jeu" : "Modifier mon avis")
                        .textStyle(.title)
                        .accessibilityAddTraits(.isHeader)
                    Text(game.name).textStyle(.body, color: .textSecondary)
                }
                scorePicker
                VStack(alignment: .leading, spacing: 10) {
                    Text("Mon avis").textStyle(.headline).accessibilityAddTraits(.isHeader)
                    TextField(
                        "", text: $text,
                        prompt: Text("Ce que tu as aimé, ou pas… (facultatif)").foregroundStyle(Color.textSecondary),
                        axis: .vertical
                    )
                    .lineLimit(4...12)
                    .textStyle(.body)
                    .padding(14)
                    .background(Color.surfaceRaised, in: .rect(cornerRadius: Radius.card))
                    .accessibilityLabel("Mon avis")
                    .onChange(of: text) { text = String(text.prefix(Self.maxLength)) }
                }
                Button(existing == nil ? "Enregistrer ma note" : "Enregistrer", action: save)
                    .buttonStyle(FilledButtonStyle(tint: .review))
                if existing != nil {
                    Button("Supprimer mon avis") { confirmsDeletion = true }
                        .font(TextStyle.button.font)
                        .foregroundStyle(Color.wish)
                        .frame(maxWidth: .infinity, minHeight: Spacing.touchTarget)
                }
            }
            .padding(Spacing.gutter)
            .padding(.top, 12)
        }
        .scrollDismissesKeyboard(.interactively)
        .flatScroll()
        .presentationBackground(Color.background)
        .presentationDragIndicator(.visible)
        .alert("Supprimer cet avis ?", isPresented: $confirmsDeletion) {
            Button("Supprimer", role: .destructive, action: delete)
            Button("Annuler", role: .cancel) {}
        } message: {
            Text("Ta note et ton texte seront perdus, et le jeu sortira de ton Top.")
        }
    }

    /// Grande note au centre, curseur pour aller vite, boutons pour ajuster d'un point.
    private var scorePicker: some View {
        VStack(spacing: 12) {
            HStack(spacing: 0) {
                stepButton("minus", label: "Retirer un point", by: -1)
                Spacer()
                HStack(alignment: .firstTextBaseline, spacing: 2) {
                    Text("\(score)")
                        .font(.custom("Manrope-ExtraBold", size: 56, relativeTo: .largeTitle))
                        .foregroundStyle(Color.review)
                        .contentTransition(.numericText(value: Double(score)))
                    Text("/\(Review.maxScore)").textStyle(.title, color: .textSecondary)
                }
                .accessibilityHidden(true)
                Spacer()
                stepButton("plus", label: "Ajouter un point", by: 1)
            }
            Slider(
                value: Binding { Double(score) } set: { score = Int($0.rounded()) },
                in: 0...Double(Review.maxScore), step: 1
            )
            .tint(Color.review)
            .accessibilityLabel("Note")
            .accessibilityValue("\(score) sur \(Review.maxScore)")
        }
        .padding(16)
        .background(Color.surface, in: .rect(cornerRadius: Radius.card))
        .sensoryFeedback(.selection, trigger: score)
        .animation(.snappy, value: score)
    }

    private func stepButton(_ icon: String, label: String, by step: Int) -> some View {
        let next = score + step
        return Button { score = next } label: {
            Image(systemName: icon)
                .font(.system(size: 18, weight: .semibold))
                .foregroundStyle(Color.review)
                .frame(width: Spacing.touchTarget, height: Spacing.touchTarget)
                .background(Color.surfaceRaised, in: .circle)
                .contentShape(.circle)
        }
        .buttonStyle(.plain)
        .disabled(!(0...Review.maxScore).contains(next))
        .opacity((0...Review.maxScore).contains(next) ? 1 : 0.4)
        .accessibilityLabel(label)
    }

    private func save() {
        var review = existing ?? Review(game: game, score: score)
        review.score = score
        review.text = text.trimmingCharacters(in: .whitespacesAndNewlines)
        Task { await library.save(review) }
        dismiss()
    }

    private func delete() {
        guard let existing else { return }
        Task { await library.delete(existing) }
        dismiss()
    }
}

/// Note dans une pastille, à côté d'un jeu.
struct ScoreBadge: View {
    let score: Int

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 1) {
            Text("\(score)").font(.custom("Manrope-ExtraBold", size: 17, relativeTo: .headline))
            Text("/\(Review.maxScore)").font(.custom("Manrope-SemiBold", size: 11, relativeTo: .caption2))
        }
        .foregroundStyle(Color.onAccent)
        .padding(.horizontal, 9)
        .padding(.vertical, 5)
        .background(Color.review, in: .capsule)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(score) sur \(Review.maxScore)")
    }
}
