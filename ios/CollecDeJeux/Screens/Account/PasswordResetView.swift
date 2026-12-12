import SwiftUI

/// Mot de passe oublié, en trois étapes : adresse, code reçu, nouveau mot de passe.
/// Pas de connexion à la fin : `done` reçoit l'adresse pour pré-remplir l'écran de connexion.
struct PasswordResetView: View {
    private enum Step { case email, code, password }

    @State var email: String
    let done: (String) -> Void
    @Environment(Session.self) private var session
    @Environment(\.dismiss) private var dismiss
    @State private var step = Step.email
    @State private var code = ""
    @State private var password = ""
    @State private var sentAt: Date?
    @State private var notice: String?
    @State private var submission = Submission()

    private var canSend: Bool {
        guard !submission.isSending else { return false }
        switch step {
        case .email: return email.contains("@")
        case .code: return code.filter(\.isNumber).count == 8
        case .password: return !password.isEmpty
        }
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                switch step {
                case .email: emailStep
                case .code: codeStep
                case .password: passwordStep
                }
                if let error = submission.error {
                    Text(error).textStyle(.body, color: .wish)
                } else if let notice {
                    Text(notice).textStyle(.caption, color: .textSecondary)
                }
                Button(buttonTitle, action: send)
                    .buttonStyle(FilledButtonStyle())
                    .disabled(!canSend)
                if step == .code {
                    ResendButton(sentAt: sentAt, isSending: submission.isSending, action: resend)
                    Button("Utiliser une autre adresse") {
                        step = .email
                        code = ""
                        notice = nil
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
        .animation(.snappy(duration: 0.2), value: step)
    }

    @ViewBuilder private var emailStep: some View {
        Text("Mot de passe oublié").textStyle(.title).accessibilityAddTraits(.isHeader)
        Text("Indique l'adresse de ton compte pour recevoir un code.").textStyle(.body, color: .textSecondary)
        FormField(label: "Adresse du compte") {
            TextField("", text: $email).emailField().submitLabel(.send).onSubmit(send)
        }
    }

    @ViewBuilder private var codeStep: some View {
        Text("Code reçu").textStyle(.title).accessibilityAddTraits(.isHeader)
        Text("Si un compte existe pour \(email), un code à 8 chiffres vient d'y être envoyé. Il est valable 15 minutes. Pense à regarder dans les indésirables.")
            .textStyle(.body, color: .textSecondary)
        FormField(label: "Code") {
            TextField("", text: $code).keyboardType(.numberPad).textContentType(.oneTimeCode)
        }
    }

    @ViewBuilder private var passwordStep: some View {
        Text("Nouveau mot de passe").textStyle(.title).accessibilityAddTraits(.isHeader)
        Text("Code accepté. Choisis le nouveau mot de passe de \(email).").textStyle(.body, color: .textSecondary)
        FormField(label: "Nouveau mot de passe") {
            SecureField("", text: $password).textContentType(.newPassword).submitLabel(.go).onSubmit(send)
        }
        Text("8 caractères au minimum, pas seulement des chiffres.").textStyle(.caption, color: .textSecondary)
    }

    private var buttonTitle: String {
        switch step {
        case .email: "Envoyer le code"
        case .code: "Suivant"
        case .password: "Changer le mot de passe"
        }
    }

    private func send() {
        guard canSend else { return }
        submission.run {
            switch step {
            case .email:
                try await session.requestPasswordCode(email: email)
                sentAt = .now
                notice = nil
                step = .code
            case .code:
                try await session.checkPasswordCode(email: email, code: code)
                notice = nil
                step = .password
            case .password:
                try await session.resetPassword(email: email, code: code, password: password)
                done(session.clean(email))
                dismiss()
            }
        }
    }

    private func resend() {
        submission.run {
            try await session.requestPasswordCode(email: email)
            sentAt = .now
            code = ""
            notice = "Un nouveau code vient de partir."
        }
    }
}

/// « Renvoyer le code », bloqué une minute après chaque envoi : le serveur n'en envoie pas plus souvent.
struct ResendButton: View {
    static let delay: TimeInterval = 60
    let sentAt: Date?
    var isSending = false
    let action: () -> Void

    var body: some View {
        TimelineView(.periodic(from: .now, by: 1)) { context in
            let left = sentAt.map { Int((Self.delay - context.date.timeIntervalSince($0)).rounded(.up)) } ?? 0
            Button(left > 0 ? "Renvoyer le code (dans \(left) s)" : "Renvoyer le code", action: action)
                .buttonStyle(LinkButtonStyle())
                .disabled(left > 0 || isSending)
                .frame(maxWidth: .infinity)
        }
    }
}
