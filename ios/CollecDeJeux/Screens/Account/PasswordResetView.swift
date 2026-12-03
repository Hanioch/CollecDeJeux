import SwiftUI

/// Mot de passe oublié : un code par e-mail, puis un nouveau mot de passe.
struct PasswordResetView: View {
    @State var email: String
    @Environment(Session.self) private var session
    @State private var codeSent = false
    @State private var code = ""
    @State private var password = ""
    @State private var submission = Submission()

    private var canSend: Bool {
        !submission.isSending && email.contains("@") && (!codeSent || (code.filter(\.isNumber).count == 8 && !password.isEmpty))
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                Text("Mot de passe oublié").textStyle(.title).accessibilityAddTraits(.isHeader)
                if codeSent {
                    Text("Si un compte existe pour \(email), un code à 8 chiffres vient d'y être envoyé. Il est valable 15 minutes.")
                        .textStyle(.body, color: .textSecondary)
                    FormField(label: "Code reçu") {
                        TextField("", text: $code).keyboardType(.numberPad).textContentType(.oneTimeCode)
                    }
                    FormField(label: "Nouveau mot de passe") {
                        SecureField("", text: $password).textContentType(.newPassword).submitLabel(.go).onSubmit(send)
                    }
                    Text("8 caractères au minimum, pas seulement des chiffres.")
                        .textStyle(.caption, color: .textSecondary)
                } else {
                    Text("Indique l'adresse de ton compte pour recevoir un code.")
                        .textStyle(.body, color: .textSecondary)
                    FormField(label: "Adresse du compte") {
                        TextField("", text: $email).emailField().submitLabel(.send).onSubmit(send)
                    }
                }
                if let error = submission.error {
                    Text(error).textStyle(.body, color: .wish)
                }
                Button(codeSent ? "Changer le mot de passe" : "Envoyer le code", action: send)
                    .buttonStyle(FilledButtonStyle())
                    .disabled(!canSend)
                if codeSent {
                    Button("Utiliser une autre adresse") {
                        codeSent = false
                        code = ""
                        submission.error = nil
                    }
                    .buttonStyle(LinkButtonStyle())
                    .frame(maxWidth: .infinity)
                }
            }
            .padding(Spacing.gutter)
            .padding(.top, 16)
        }
        .scrollDismissesKeyboard(.interactively)
        .flatScroll()
        .presentationBackground(Color.background)
        .presentationDragIndicator(.visible)
    }

    private func send() {
        guard canSend else { return }
        submission.run {
            if codeSent {
                try await session.resetPassword(email: email, code: code, password: password)
            } else {
                try await session.requestPasswordCode(email: email)
                codeSent = true
            }
        }
    }
}
