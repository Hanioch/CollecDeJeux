import SwiftUI

/// Champ du pseudo, avec la règle à respecter sous le champ.
struct HandleField: View {
    @Binding var text: String
    var onSubmit: () -> Void = {}

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            FormField(label: "Pseudo") {
                HStack(spacing: 2) {
                    Text("@").foregroundStyle(Color.textSecondary).accessibilityHidden(true)
                    TextField("", text: $text, prompt: Text("ton_pseudo").foregroundStyle(Color.textSecondary))
                        .textContentType(.username)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .submitLabel(.done)
                        .onSubmit(onSubmit)
                        .onChange(of: text) { text = String(text.prefix(Handle.maxLength + 1)) }
                }
            }
            Text(hint).textStyle(.caption, color: isWrong ? .wish : .textSecondary)
        }
    }

    private var isWrong: Bool {
        let handle = Handle.normalize(text)
        return !handle.isEmpty && Handle.problem(handle) != nil
    }

    private var hint: String {
        let handle = Handle.normalize(text)
        if !handle.isEmpty, let problem = Handle.problem(handle) { return problem }
        return "Unique. \(Handle.minLength) à \(Handle.maxLength) caractères : lettres, chiffres, « _ » et « . »."
    }
}

/// Choix du pseudo : obligatoire pour les comptes qui n'en ont pas encore (connexion Apple, anciens comptes,
/// pseudo retiré par la modération), et modifiable depuis les réglages.
struct HandleForm: View {
    let profile: Profile
    var title = "Choisis ton pseudo"
    var message = "Il est unique et sert à partager ton profil public, si tu le souhaites. Tu pourras le changer dans les réglages."
    var actionTitle = "Valider"
    var onSaved: () -> Void = {}
    @State private var text: String
    @State private var submission = Submission()

    init(
        profile: Profile, title: String? = nil, message: String? = nil, actionTitle: String? = nil,
        onSaved: @escaping () -> Void = {}
    ) {
        self.profile = profile
        if let title { self.title = title }
        if let message { self.message = message }
        if let actionTitle { self.actionTitle = actionTitle }
        self.onSaved = onSaved
        _text = State(initialValue: profile.handle ?? "")
    }

    private var handle: String { Handle.normalize(text) }
    private var canSend: Bool { Handle.problem(handle) == nil && handle != profile.handle && !submission.isSending }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                VStack(alignment: .leading, spacing: 8) {
                    Text(title).textStyle(.screenTitle).accessibilityAddTraits(.isHeader)
                    Text(message).textStyle(.body, color: .textSecondary)
                }
                HandleField(text: $text, onSubmit: send)
                if let error = submission.error {
                    Text(error).textStyle(.body, color: .wish)
                }
                Button(actionTitle, action: send)
                    .buttonStyle(FilledButtonStyle())
                    .disabled(!canSend)
            }
            .padding(Spacing.gutter)
            .padding(.top, 24)
        }
        .scrollDismissesKeyboard(.interactively)
        .flatScroll()
        .background(Color.background)
    }

    private func send() {
        guard canSend else { return }
        submission.run {
            try await profile.saveHandle(handle)
            onSaved()
        }
    }
}
