import AuthenticationServices
import SwiftUI

/// Connexion ou création de compte, avec Apple ou par e-mail.
struct SignInView: View {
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
    @FocusState private var focus: Field?
    @ScaledMetric private var appleHeight: CGFloat = 48

    private var canSend: Bool {
        email.contains("@") && !password.isEmpty && !submission.isSending
            && (mode == .signIn || Handle.problem(Handle.normalize(handle)) == nil)
    }
    private var actionTitle: String { mode == .signIn ? "Me connecter" : "Créer mon compte" }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                VStack(alignment: .leading, spacing: 8) {
                    Text("Collessio").textStyle(.screenTitle).accessibilityAddTraits(.isHeader)
                    Text("Tes jeux, tes envies et les sorties à venir, au même endroit.")
                        .textStyle(.body, color: .textSecondary)
                }
                .padding(.top, 40)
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
                FormField(label: "E-mail") {
                    TextField("", text: $email)
                        .emailField()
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
                }
                Button(actionTitle, action: send)
                    .buttonStyle(FilledButtonStyle())
                    .disabled(!canSend)
                if mode == .signIn {
                    Button("Mot de passe oublié") { showsReset = true }
                        .buttonStyle(LinkButtonStyle())
                        .frame(maxWidth: .infinity)
                }
            }
            .padding(Spacing.gutter)
        }
        .scrollDismissesKeyboard(.interactively)
        .flatScroll()
        .coversStatusBar()
        .onChange(of: mode) { submission.error = nil }
        .sheet(isPresented: $showsReset) { PasswordResetView(email: email) }
    }

    private func send() {
        guard canSend else { return }
        submission.run {
            switch mode {
            case .signIn: try await session.signIn(email: email, password: password)
            case .register:
                try await session.register(email: email, password: password, handle: Handle.normalize(handle))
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
