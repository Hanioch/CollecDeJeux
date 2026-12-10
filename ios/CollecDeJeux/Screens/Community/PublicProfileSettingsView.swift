import SwiftUI

/// Réglages du profil public : pseudo, visibilité, partage et comptes bloqués.
struct PublicProfileSettingsView: View {
    @Environment(Profile.self) private var profile
    @State private var draft = Profile.Visibility()
    @State private var editsHandle = false
    @State private var showsRules = false
    @State private var submission = Submission()

    var body: some View {
        Screen("Profil et confidentialité", isPushed: true) {
            ScrollView {
                VStack(alignment: .leading, spacing: 24) {
                    handleSection
                    if profile.publicSuspended {
                        Text("Ton profil public a été suspendu par la modération. Pour en savoir plus, écris à l'assistance.")
                            .textStyle(.body, color: .wish)
                    } else {
                        visibilitySection
                    }
                    if let error = submission.error { Text(error).textStyle(.body, color: .wish) }
                    if profile.visibility.isPublic, !profile.publicSuspended, let handle = profile.handle {
                        shareSection(handle)
                    }
                    VStack(alignment: .leading, spacing: 0) {
                        row("Comptes bloqués", .blocked)
                        if let rules = Site.url?.appending(path: "regles") {
                            Link("Règles de la communauté", destination: rules)
                                .buttonStyle(LinkButtonStyle())
                                .padding(.top, 8)
                        }
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, Spacing.gutter)
                .padding(.vertical, 12)
            }
        }
        .task {
            await profile.load()
            draft = profile.visibility
        }
        .onChange(of: profile.visibility) { draft = profile.visibility }
        .sheet(isPresented: $editsHandle) {
            HandleForm(
                profile: profile, title: "Changer de pseudo",
                message: "Ton ancien lien de profil ne fonctionnera plus, et tu ne pourras plus changer de pseudo pendant 30 jours.",
                actionTitle: "Enregistrer"
            ) { editsHandle = false }
            .presentationBackground(Color.background)
            .presentationDragIndicator(.visible)
        }
        .sheet(isPresented: $showsRules) { RulesSheet { save(publishing: true) } }
    }

    private var handleSection: some View {
        HStack {
            VStack(alignment: .leading, spacing: 2) {
                Text("Pseudo").textStyle(.caption, color: .textSecondary)
                Text(profile.handle.map { "@\($0)" } ?? "Aucun").textStyle(.headline)
                if let date = profile.handleChangeAvailableAt {
                    Text("Modifiable à partir du \(date.formatted(.dateTime.day().month(.wide)))")
                        .textStyle(.caption, color: .textSecondary)
                }
            }
            .accessibilityElement(children: .combine)
            Spacer()
            if profile.handleChangeAvailableAt == nil {
                Button("Modifier") { editsHandle = true }.buttonStyle(LinkButtonStyle())
            }
        }
    }

    private var visibilitySection: some View {
        VStack(alignment: .leading, spacing: 4) {
            Toggle(isOn: Binding { draft.isPublic } set: { setPublic($0) }) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Rendre mon profil public").textStyle(.headline)
                    Text("Toute personne qui a ton lien peut le voir, même sans l'app.")
                        .textStyle(.caption, color: .textSecondary)
                }
            }
            .padding(.bottom, 12)
            Text("Ce que ton profil montre").textStyle(.caption, color: .textSecondary).padding(.top, 8)
            toggle("Mes avis et mon Top", \.showReviews)
            toggle("Mes tier lists", \.showTierLists)
            toggle("Ma collection", \.showCollection)
        }
        .tint(.collection)
        .disabled(submission.isSending || profile.handle == nil)
    }

    private func toggle(_ title: String, _ key: WritableKeyPath<Profile.Visibility, Bool>) -> some View {
        Toggle(title, isOn: Binding {
            draft[keyPath: key]
        } set: {
            draft[keyPath: key] = $0
            save(publishing: false)
        })
        .textStyle(.headline)
        .frame(minHeight: Spacing.touchTarget)
    }

    private func shareSection(_ handle: String) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            if let url = Site.profile(handle) {
                ShareLink(item: url) {
                    Label("Partager mon profil", systemImage: "square.and.arrow.up").frame(maxWidth: .infinity)
                }
                .buttonStyle(FilledButtonStyle())
                Text(url.absoluteString).textStyle(.caption, color: .textSecondary).textSelection(.enabled)
            }
            NavigationLink("Voir mon profil", value: AppRoute.user(handle)).buttonStyle(LinkButtonStyle())
        }
    }

    private func row(_ title: String, _ route: AppRoute) -> some View {
        NavigationLink(value: route) {
            HStack {
                Text(title).textStyle(.headline)
                Spacer()
                Image(systemName: "chevron.right").foregroundStyle(Color.textSecondary).accessibilityHidden(true)
            }
            .frame(minHeight: 52)
            .contentShape(.rect)
            .overlay(alignment: .bottom) { Rectangle().fill(Color.separatorLine).frame(height: 1) }
        }
        .buttonStyle(.plain)
    }

    private func setPublic(_ isOn: Bool) {
        if isOn, !profile.rulesAccepted {
            showsRules = true
            return
        }
        draft.isPublic = isOn
        save(publishing: false)
    }

    private func save(publishing: Bool) {
        var change = draft
        if publishing {
            change.isPublic = true
            change.acceptRules = true
        }
        submission.run {
            do {
                try await profile.saveVisibility(change)
            } catch {
                draft = profile.visibility
                throw error
            }
        }
    }
}

/// Les règles, à accepter avant la première publication du profil.
private struct RulesSheet: View {
    let onAccept: () -> Void
    @Environment(\.dismiss) private var dismiss

    private let rules = [
        "Pas d'insultes, de harcèlement ni de menaces.",
        "Pas de propos haineux ou discriminatoires.",
        "Pas de contenu sexuel ou violent.",
        "Pas de spam ni de publicité.",
        "Ne te fais pas passer pour quelqu'un d'autre.",
    ]

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                Text("Règles de la communauté").textStyle(.title).accessibilityAddTraits(.isHeader)
                Text("Ton pseudo et ce que tu choisis de montrer seront visibles par toute personne qui a ton lien.")
                    .textStyle(.body, color: .textSecondary)
                VStack(alignment: .leading, spacing: 10) {
                    ForEach(rules, id: \.self) { rule in
                        Label(rule, systemImage: "xmark.circle").textStyle(.body)
                    }
                }
                Text("Aucune tolérance pour ces contenus. Tout signalement est examiné sous 24 heures ; un contenu peut être retiré, un pseudo libéré, un profil suspendu ou un compte fermé.")
                    .textStyle(.body, color: .textSecondary)
                if let url = Site.url?.appending(path: "regles") {
                    Link("Lire les règles complètes", destination: url).buttonStyle(LinkButtonStyle())
                }
            }
            .padding(Spacing.gutter)
            .padding(.top, 12)
        }
        .safeAreaInset(edge: .bottom) {
            VStack(spacing: 4) {
                Button("J'accepte et je rends mon profil public") {
                    onAccept()
                    dismiss()
                }
                .buttonStyle(FilledButtonStyle())
                Button("Annuler") { dismiss() }.buttonStyle(LinkButtonStyle())
            }
            .padding(.horizontal, Spacing.gutter)
            .padding(.vertical, 12)
            .background(Color.background)
        }
        .presentationBackground(Color.background)
        .presentationDragIndicator(.visible)
    }
}

/// Comptes bloqués, à débloquer.
struct BlockedAccountsView: View {
    @Environment(Session.self) private var session
    @State private var accounts: [BlockedAccount]?
    @State private var error: String?

    var body: some View {
        Screen("Comptes bloqués", isPushed: true) {
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    if let error {
                        LoadFailure(message: error) { Task { await load() } }
                    } else if let accounts {
                        if accounts.isEmpty {
                            EmptyState(
                                icon: "hand.raised", title: "Personne n'est bloqué",
                                message: "Bloque quelqu'un depuis le bouton ⋯ de son profil."
                            )
                        }
                        ForEach(accounts) { account in
                            HStack {
                                Text("@\(account.handle)").textStyle(.headline)
                                Spacer()
                                Button("Débloquer") { Task { await unblock(account) } }.buttonStyle(LinkButtonStyle())
                            }
                            .frame(minHeight: 52)
                            .overlay(alignment: .bottom) { Rectangle().fill(Color.separatorLine).frame(height: 1) }
                        }
                    } else {
                        ProgressView().tint(.textSecondary).frame(maxWidth: .infinity).padding(24)
                    }
                }
                .padding(.horizontal, Spacing.gutter)
            }
        }
        .task { await load() }
    }

    private func load() async {
        error = nil
        do { accounts = try await session.api.blockedAccounts() } catch { self.error = error.localizedDescription }
    }

    private func unblock(_ account: BlockedAccount) async {
        do {
            try await session.api.unblock(account.handle)
            accounts?.removeAll { $0 == account }
        } catch {
            self.error = error.localizedDescription
        }
    }
}
