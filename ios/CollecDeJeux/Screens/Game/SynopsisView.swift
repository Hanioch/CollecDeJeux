import SwiftData
import SwiftUI
import Translation

/// Synopsis en français, traduit sur l'iPhone. Sans traduction, rien ne s'affiche : jamais d'anglais.
struct SynopsisView: View {
    let gameID: Int
    let source: String

    @State private var synopsis = Synopsis()

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            if let text = synopsis.text {
                Text("Synopsis").textStyle(.title).accessibilityAddTraits(.isHeader)
                Text(text).textStyle(.body).lineSpacing(4).textSelection(.enabled)
            } else if synopsis.needsDownload {
                Text("Le synopsis peut être traduit en français sur ton iPhone.")
                    .textStyle(.body, color: .textSecondary)
                Button("Télécharger la traduction") { synopsis.translate() }
                    .font(TextStyle.button.font)
                    .foregroundStyle(Color.collection)
                    .frame(minHeight: Spacing.touchTarget)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .translating($synopsis, gameID: gameID, source: source)
    }
}

struct Synopsis {
    var text: String?
    var needsDownload = false
    fileprivate var configuration: TranslationSession.Configuration?

    fileprivate static let english = Locale.Language(identifier: "en")
    fileprivate static let french = Locale.Language(identifier: "fr")

    mutating func translate() {
        if configuration == nil {
            configuration = .init(source: Self.english, target: Self.french)
        } else {
            configuration?.invalidate()
        }
    }
}

extension View {
    /// Remplit `synopsis` : texte déjà traduit, sinon traduction si la langue est installée.
    func translating(_ synopsis: Binding<Synopsis>, gameID: Int, source: String) -> some View {
        modifier(SynopsisTranslation(synopsis: synopsis, gameID: gameID, source: source))
    }
}

private struct SynopsisTranslation: ViewModifier {
    @Binding var synopsis: Synopsis
    let gameID: Int
    let source: String
    @Environment(\.modelContext) private var context

    func body(content: Content) -> some View {
        content
            .task(id: source) { await prepare() }
            .translationTask(synopsis.configuration) { session in
                // La session ne sert qu'ici, le temps de cette tâche.
                nonisolated(unsafe) let session = session
                // iOS propose lui-même le téléchargement si le modèle manque.
                guard let result = try? await session.translate(source).targetText, !result.isEmpty else { return }
                synopsis.text = result
                synopsis.needsDownload = false
                TranslatedSummary.store(result, gameID: gameID, source: source, in: context)
            }
    }

    private func prepare() async {
        guard !source.isEmpty else { return }
        synopsis.text = TranslatedSummary.cached(gameID: gameID, source: source, in: context)
        guard synopsis.text == nil else { return }
        switch await LanguageAvailability().status(from: Synopsis.english, to: Synopsis.french) {
        case .installed: synopsis.translate()
        case .supported: synopsis.needsDownload = true
        default: break
        }
    }
}
