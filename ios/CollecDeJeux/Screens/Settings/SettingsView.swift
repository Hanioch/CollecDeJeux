import SwiftUI

/// Pages accessibles depuis tous les onglets.
enum AppRoute: Hashable { case settings, genres, follows, about, fontLicense, publicProfile, blocked, user(String) }

extension AppRoute {
    @ViewBuilder func destination(api: APIClient) -> some View {
        switch self {
        case .settings: SettingsView()
        case .genres: GenresView(api: api)
        case .follows: FollowsView(api: api)
        case .about: AboutView()
        case .fontLicense: FontLicenseView()
        case .publicProfile: PublicProfileSettingsView()
        case .blocked: BlockedAccountsView()
        case .user(let handle): PublicProfileView(handle: handle)
        }
    }
}

struct SettingsView: View {
    @Environment(Session.self) private var session
    @Environment(Profile.self) private var profile
    @Environment(Library.self) private var library
    @State private var submission = Submission()
    @State private var confirmsSignOut = false
    @State private var confirmsDeletion = false

    var body: some View {
        Screen("Réglages", isPushed: true) {
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    if session.isGuest {
                        VStack(alignment: .leading, spacing: 12) {
                            Text("Compte").textStyle(.caption, color: .textSecondary)
                            Text("Tu navigues sans compte. Connecte-toi pour garder ta collection, tes envies et tes avis.")
                                .textStyle(.body, color: .textSecondary)
                            Button("Se connecter ou créer un compte") { session.signInReason = "" }
                                .buttonStyle(FilledButtonStyle())
                        }
                        .padding(.bottom, 16)
                        link("À propos", .about)
                    } else {
                        account
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, Spacing.gutter)
                .padding(.vertical, 12)
            }
        }
        .task { if !profile.hasLoaded { await profile.load() } }
        .alert("Te déconnecter ?", isPresented: $confirmsSignOut) {
            Button("Me déconnecter") { Task { await session.signOut() } }
            Button("Annuler", role: .cancel) {}
        } message: {
            let waiting = library.pending.count
            Text(waiting == 0
                ? "Ta collection reste enregistrée sur ton compte."
                : "Pas encore envoyé : \(counted(waiting, "modification", "modifications")). En te déconnectant maintenant, tu les perds.")
        }
        .alert("Supprimer ton compte ?", isPresented: $confirmsDeletion) {
            Button("Supprimer", role: .destructive) { submission.run { try await session.deleteAccount() } }
            Button("Annuler", role: .cancel) {}
        } message: {
            Text("Ta collection, tes envies, tes avis, tes tier lists et ton profil public seront effacés définitivement.")
        }
    }

    @ViewBuilder private var account: some View {
            if !profile.email.isEmpty {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Compte").textStyle(.caption, color: .textSecondary)
                    Text(profile.email).textStyle(.headline)
                    if let handle = profile.handle {
                        Text("@\(handle)").textStyle(.body, color: .textSecondary)
                    }
                }
                .padding(.bottom, 16)
                .accessibilityElement(children: .combine)
            }
            link("Profil et confidentialité", .publicProfile)
            link("Genres favoris", .genres)
            link("Studios et consoles suivis", .follows)
            link("À propos", .about)
            VStack(alignment: .leading, spacing: 4) {
                Button("Me déconnecter") { confirmsSignOut = true }
                    .buttonStyle(LinkButtonStyle())
                Button("Supprimer mon compte") { confirmsDeletion = true }
                    .font(TextStyle.headline.font)
                    .foregroundStyle(Color.wish)
                    .frame(minHeight: Spacing.touchTarget)
                if let error = submission.error { Text(error).textStyle(.body, color: .wish) }
            }
            .buttonStyle(.plain)
            .disabled(submission.isSending)
            .padding(.top, 24)
    }

    private func link(_ title: String, _ route: AppRoute) -> some View {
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
}

private struct AboutView: View {
    private static let site = Site.url

    private var version: String {
        Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? ""
    }

    var body: some View {
        Screen("À propos", isPushed: true) {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    Text("Collessio \(version)").textStyle(.headline)
                    Text("Application gratuite, sans publicité et sans usage commercial.").textStyle(.body)
                    Link("Données : IGDB.com", destination: URL(string: "https://www.igdb.com")!)
                        .buttonStyle(LinkButtonStyle())
                    if let site = Self.site {
                        Link("Confidentialité", destination: site.appending(path: "confidentialite"))
                            .buttonStyle(LinkButtonStyle())
                        Link("Assistance", destination: site.appending(path: "assistance"))
                            .buttonStyle(LinkButtonStyle())
                        Link("Règles de la communauté", destination: site.appending(path: "regles"))
                            .buttonStyle(LinkButtonStyle())
                    }
                    Text("Les synopsis sont traduits sur ton iPhone.").textStyle(.body)
                    NavigationLink("Licence de la police Manrope", value: AppRoute.fontLicense)
                        .buttonStyle(LinkButtonStyle())
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, Spacing.gutter)
                .padding(.vertical, 12)
            }
        }
    }
}

private struct FontLicenseView: View {
    private let text = Bundle.main.url(forResource: "Manrope-OFL", withExtension: "txt")
        .flatMap { try? String(contentsOf: $0, encoding: .utf8) } ?? "SIL Open Font License 1.1"

    var body: some View {
        Screen("Police Manrope", isPushed: true) {
            ScrollView {
                Text(text).textStyle(.caption).padding(.horizontal, Spacing.gutter).padding(.bottom, 24)
            }
        }
    }
}
