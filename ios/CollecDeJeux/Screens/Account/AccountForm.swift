import SwiftUI

/// Champ d'un formulaire de compte, avec son libellé.
struct FormField<Content: View>: View {
    let label: String
    @ViewBuilder let content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(label).textStyle(.caption, color: .textSecondary).accessibilityHidden(true)
            content
                .textStyle(.body)
                .accessibilityLabel(label)
                .padding(.horizontal, 14)
                .frame(minHeight: 48)
                .background(Color.surfaceRaised, in: .rect(cornerRadius: Radius.card))
        }
    }
}

extension View {
    func emailField() -> some View {
        keyboardType(.emailAddress)
            .textContentType(.username)
            .textInputAutocapitalization(.never)
            .autocorrectionDisabled()
    }
}

/// Envoi d'un formulaire : bloque le bouton et garde l'erreur à montrer.
@Observable
final class Submission {
    private(set) var isSending = false
    var error: String?

    func run(_ action: @escaping () async throws -> Void) {
        guard !isSending else { return }
        isSending = true
        error = nil
        Task {
            defer { isSending = false }
            do {
                try await action()
            } catch {
                self.error = error.localizedDescription
                AccessibilityNotification.Announcement(error.localizedDescription).post()
            }
        }
    }
}
