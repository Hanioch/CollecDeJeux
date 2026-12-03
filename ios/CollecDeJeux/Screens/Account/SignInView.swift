import SwiftUI

/// Connexion ou création de compte par e-mail. Apple et le mot de passe oublié arrivent avec l'onboarding.
struct SignInView: View {
    private enum Mode: Hashable { case signIn, register }
    private enum Field { case email, password }

    @Environment(Session.self) private var session
    @State private var mode = Mode.signIn
    @State private var email = ""
    @State private var password = ""
    @State private var error: String?
    @State private var isSending = false
    @FocusState private var focus: Field?

    private var canSend: Bool { email.contains("@") && !password.isEmpty && !isSending }
    private var actionTitle: String { mode == .signIn ? "Me connecter" : "Créer mon compte" }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                VStack(alignment: .leading, spacing: 8) {
                    Text("CollecDeJeux").textStyle(.screenTitle).accessibilityAddTraits(.isHeader)
                    Text("Tes jeux, tes envies et les sorties à venir, au même endroit.")
                        .textStyle(.body, color: .textSecondary)
                }
                .padding(.top, 48)
                .padding(.bottom, 12)

                SegmentedChoice(
                    options: [(Mode.signIn, "Connexion"), (.register, "Inscription")], selection: $mode
                )
                field("E-mail") {
                    TextField("", text: $email)
                        .keyboardType(.emailAddress)
                        .textContentType(.username)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .focused($focus, equals: .email)
                        .submitLabel(.next)
                        .onSubmit { focus = .password }
                        .accessibilityLabel("E-mail")
                }
                field("Mot de passe") {
                    SecureField("", text: $password)
                        .textContentType(mode == .signIn ? .password : .newPassword)
                        .focused($focus, equals: .password)
                        .submitLabel(.go)
                        .onSubmit { send() }
                        .accessibilityLabel("Mot de passe")
                }
                if mode == .register {
                    Text("8 caractères au minimum, pas seulement des chiffres.")
                        .textStyle(.caption, color: .textSecondary)
                }
                if let error {
                    Text(error).textStyle(.body, color: .wish)
                }
                Button(actionTitle, action: send)
                    .buttonStyle(FilledButtonStyle())
                    .disabled(!canSend)
            }
            .padding(Spacing.gutter)
        }
        .scrollDismissesKeyboard(.interactively)
        .flatScroll()
        .onChange(of: mode) { error = nil }
    }

    private func field(_ label: String, @ViewBuilder content: () -> some View) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(label).textStyle(.caption, color: .textSecondary).accessibilityHidden(true)
            content()
                .textStyle(.body)
                .padding(.horizontal, 14)
                .frame(minHeight: 48)
                .background(Color.surfaceRaised, in: .rect(cornerRadius: Radius.card))
        }
    }

    private func send() {
        guard canSend else { return }
        isSending = true
        error = nil
        Task {
            defer { isSending = false }
            do {
                switch mode {
                case .signIn: try await session.signIn(email: email, password: password)
                case .register: try await session.register(email: email, password: password)
                }
            } catch {
                self.error = error.localizedDescription
                AccessibilityNotification.Announcement(error.localizedDescription).post()
            }
        }
    }
}
