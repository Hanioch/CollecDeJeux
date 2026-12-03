import SwiftData
import SwiftUI
import Translation

/// Synopsis en français, traduit sur l'iPhone. Sans traduction, rien ne s'affiche : jamais d'anglais.
struct SynopsisView: View {
    let gameID: Int
    let source: String

    private static let english = Locale.Language(identifier: "en")
    private static let french = Locale.Language(identifier: "fr")

    @Environment(\.modelContext) private var context
    @State private var text: String?
    @State private var needsDownload = false
    @State private var configuration: TranslationSession.Configuration?

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            if let text {
                Text("Synopsis").textStyle(.title).accessibilityAddTraits(.isHeader)
                Text(text).textStyle(.body).lineSpacing(4).textSelection(.enabled)
            } else if needsDownload {
                Text("Le synopsis peut être traduit en français sur ton iPhone.")
                    .textStyle(.body, color: .textSecondary)
                Button("Télécharger la traduction", action: translate)
                    .font(TextStyle.button.font)
                    .foregroundStyle(Color.collection)
                    .frame(minHeight: Spacing.touchTarget)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .task(id: source) { await prepare() }
        .translationTask(configuration) { session in
            // La session ne sert qu'ici, le temps de cette tâche.
            nonisolated(unsafe) let session = session
            // iOS propose lui-même le téléchargement si le modèle manque.
            guard let result = try? await session.translate(source).targetText, !result.isEmpty else { return }
            text = result
            needsDownload = false
            TranslatedSummary.store(result, gameID: gameID, source: source, in: context)
        }
    }

    private func prepare() async {
        guard !source.isEmpty else { return }
        text = TranslatedSummary.cached(gameID: gameID, source: source, in: context)
        guard text == nil else { return }
        switch await LanguageAvailability().status(from: Self.english, to: Self.french) {
        case .installed: translate()
        case .supported: needsDownload = true
        default: break
        }
    }

    private func translate() {
        if configuration == nil {
            configuration = .init(source: Self.english, target: Self.french)
        } else {
            configuration?.invalidate()
        }
    }
}
