import AuthenticationServices
import SwiftUI

/// Connexion ou création de compte, avec Apple ou par e-mail. S'ouvre par-dessus l'app du visiteur.
struct SignInView: View {
    /// Ce que le visiteur voulait faire ; vide quand il a demandé lui-même à se connecter.
    var reason: String? = nil
    private enum Mode: Hashable { case signIn, register }
    private enum Field { case email, password }

    @Environment(Session.self) private var session
    @State private var mode = Mode.signIn
    @State private var email = ""
    @State private var password = ""
    @State private var handle = ""
    @State private var submission = Submission()
    @State private var nonce = ""
    @State private var showsReset = false
    /// Message après un nouveau mot de passe.
    @State private var notice: String?
    /// Adresse à confirmer : l'écran demande alors le code reçu par e-mail.
    @State private var verifying: String?
    @FocusState private var focus: Field?
    @ScaledMetric private var appleHeight: CGFloat = 48

    private var canSend: Bool {
        // Connexion : e-mail ou pseudo. Inscription : une vraie adresse.
        (mode == .signIn ? email.trimmingCharacters(in: .whitespaces).count >= 3 : email.contains("@"))
            && !password.isEmpty && !submission.isSending
            && (mode == .signIn || Handle.problem(Handle.normalize(handle)) == nil)
    }
    private var actionTitle: String { mode == .signIn ? "Me connecter" : "Créer mon compte" }

    var body: some View {
        Group {
            if let verifying {
                VerifyEmailView(email: verifying) { self.verifying = nil }
            } else {
                form
            }
        }
        .presentationBackground(Color.background)
        .presentationDragIndicator(.visible)
    }

    private var form: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                VStack(alignment: .leading, spacing: 8) {
                    Text("Collessio").textStyle(.screenTitle).accessibilityAddTraits(.isHeader)
                    Text(reason.flatMap { $0.isEmpty ? nil : $0 } ?? "Tes jeux, tes envies et les sorties à venir, au même endroit.")
                        .textStyle(.body, color: .textSecondary)
                }
                .padding(.top, 28)
                .padding(.bottom, 8)

                SignInWithAppleButton(.continue, onRequest: prepareApple, onCompletion: finishApple)
                    .signInWithAppleButtonStyle(.white)
                    .frame(height: min(appleHeight, 64))
                    .clipShape(.rect(cornerRadius: Radius.card))
                    .disabled(submission.isSending)
                Text("ou avec ton e-mail")
                    .textStyle(.caption, color: .textSecondary)
                    .frame(maxWidth: .infinity)

                SegmentedChoice(
                    options: [(Mode.signIn, "Connexion"), (.register, "Inscription")], selection: $mode
                )
                FormField(label: mode == .signIn ? "E-mail ou pseudo" : "E-mail") {
                    TextField("", text: $email)
                        .emailField()
                        .keyboardType(mode == .signIn ? .default : .emailAddress)
                        .focused($focus, equals: .email)
                        .submitLabel(.next)
                        .onSubmit { focus = .password }
                }
                FormField(label: "Mot de passe") {
                    SecureField("", text: $password)
                        .textContentType(mode == .signIn ? .password : .newPassword)
                        .focused($focus, equals: .password)
                        .submitLabel(.go)
                        .onSubmit(send)
                }
                if mode == .register {
                    Text("8 caractères au minimum, pas seulement des chiffres.")
                        .textStyle(.caption, color: .textSecondary)
                    HandleField(text: $handle, onSubmit: send)
                }
                if let error = submission.error {
                    Text(error).textStyle(.body, color: .wish)
                } else if let notice, mode == .signIn {
                    Text(notice).textStyle(.body, color: .collection)
                }
                Button(actionTitle, action: send)
                    .buttonStyle(FilledButtonStyle())
                    .disabled(!canSend)
                if mode == .signIn {
                    Button("Mot de passe oublié") { showsReset = true }
                        .buttonStyle(LinkButtonStyle())
                        .frame(maxWidth: .infinity)
                }
                Button("Continuer sans compte") { session.signInReason = nil }
                    .buttonStyle(LinkButtonStyle())
                    .frame(maxWidth: .infinity)
            }
            .padding(Spacing.gutter)
        }
        .scrollDismissesKeyboard(.interactively)
        .flatScroll()
        .onChange(of: mode) { submission.error = nil }
        .sheet(isPresented: $showsReset) {
            // Adresse déjà tapée (pas un pseudo) : on la reprend.
            PasswordResetView(email: email.contains("@") ? email : "") { address in
                // Pas de connexion automatique : l'adresse est pré-remplie, il reste le mot de passe.
                email = address
                password = ""
                mode = .signIn
                submission.error = nil
                notice = "Mot de passe changé. Connecte-toi avec le nouveau."
                focus = .password
            }
        }
    }

    private func send() {
        guard canSend else { return }
        submission.run {
            do {
                switch mode {
                case .signIn: try await session.signIn(email: email, password: password)
                case .register:
                    try await session.register(email: email, password: password, handle: Handle.normalize(handle))
                    verifying = session.clean(email)
                }
            } catch APIError.emailUnverified(let address) {
                // Bon mot de passe, adresse jamais confirmée : un code vient de partir.
                // Le serveur donne l'adresse, la personne a pu taper son pseudo.
                verifying = address.isEmpty ? session.clean(email) : address
            }
        }
    }

    private func prepareApple(_ request: ASAuthorizationAppleIDRequest) {
        nonce = UUID().uuidString + UUID().uuidString
        request.requestedScopes = [.email]
        request.nonce = Session.hash(nonce)
    }

    private func finishApple(_ result: Result<ASAuthorization, any Error>) {
        submission.run { [nonce] in
            switch result {
            case .success(let authorization):
                guard let credential = authorization.credential as? ASAuthorizationAppleIDCredential,
                      let token = credential.identityToken else { throw Self.appleFailure }
                try await session.signInWithApple(
                    token: String(decoding: token, as: UTF8.self), nonce: nonce,
                    code: credential.authorizationCode.map { String(decoding: $0, as: UTF8.self) }
                )
            case .failure(let error):
                // Fenêtre refermée : rien à signaler.
                if (error as? ASAuthorizationError)?.code != .canceled { throw Self.appleFailure }
            }
        }
    }

    private static let appleFailure = APIError.rejected(
        "La connexion avec Apple n'a pas abouti. Vérifie ton compte Apple dans Réglages, ou utilise ton e-mail."
    )
}

/// Code reçu par e-mail à l'inscription : il confirme l'adresse et ouvre la session.
private struct VerifyEmailView: View {
    let email: String
    let back: () -> Void
    @Environment(Session.self) private var session
    @State private var code = ""
    /// Un code vient de partir à l'ouverture : pas de nouvel envoi avant une minute.
    @State private var sentAt: Date? = .now
    @State private var notice: String?
    @State private var submission = Submission()

    private var canSend: Bool { !submission.isSending && code.filter(\.isNumber).count == 8 }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                Text("Confirme ton adresse").textStyle(.title).accessibilityAddTraits(.isHeader)
                Text("On t'a envoyé un code à 8 chiffres à \(email). Il est valable 15 minutes. Pense à regarder dans les indésirables.")
                    .textStyle(.body, color: .textSecondary)
                FormField(label: "Code reçu") {
                    TextField("", text: $code)
                        .keyboardType(.numberPad)
                        .textContentType(.oneTimeCode)
                        .submitLabel(.go)
                        .onSubmit(send)
                }
                if let error = submission.error {
                    Text(error).textStyle(.body, color: .wish)
                } else if let notice {
                    Text(notice).textStyle(.caption, color: .textSecondary)
                }
                Button("Confirmer", action: send)
                    .buttonStyle(FilledButtonStyle())
                    .disabled(!canSend)
                ResendButton(sentAt: sentAt, isSending: submission.isSending) {
                    submission.run {
                        try await session.resendVerification(email: email)
                        sentAt = .now
                        code = ""
                        notice = "Un nouveau code vient de partir."
                    }
                }
                Button("Retour", action: back)
                    .buttonStyle(LinkButtonStyle())
                    .frame(maxWidth: .infinity)
            }
            .padding(Spacing.gutter)
            .padding(.top, 28)
        }
        .scrollDismissesKeyboard(.interactively)
        .flatScroll()
    }

    private func send() {
        guard canSend else { return }
        submission.run { try await session.verify(email: email, code: code) }
    }
}
