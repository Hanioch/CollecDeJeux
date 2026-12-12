import SwiftUI

/// Onglet réservé aux comptes : un visiteur voit une invitation à se connecter à la place.
struct AccountOnly<Content: View>: View {
    private let title: String
    private let icon: String
    private let message: String
    private let api: APIClient
    private let content: Content
    @Environment(Session.self) private var session

    init(_ title: String, icon: String, api: APIClient, message: String, @ViewBuilder content: () -> Content) {
        self.title = title
        self.icon = icon
        self.message = message
        self.api = api
        self.content = content()
    }

    var body: some View {
        if session.isGuest {
            Screen(title) {
                ScrollView {
                    SignInInvite(icon: icon, title: "Connecte-toi pour continuer", message: message)
                        .padding(Spacing.gutter)
                        .padding(.top, 32)
                }
            }
            .gameDestinations(api: api)
        } else {
            content
        }
    }
}

/// Icône, explication et boutons de connexion, centrés.
struct SignInInvite: View {
    let icon: String
    let title: String
    let message: String
    @Environment(Session.self) private var session

    var body: some View {
        VStack(spacing: 14) {
            Image(systemName: icon)
                .font(.system(size: 28, weight: .semibold))
                .foregroundStyle(Color.collection)
                .frame(width: 64, height: 64)
                .background(Color.collection.opacity(0.14), in: .circle)
                .accessibilityHidden(true)
            Text(title).textStyle(.title).multilineTextAlignment(.center).accessibilityAddTraits(.isHeader)
            Text(message).textStyle(.body, color: .textSecondary).multilineTextAlignment(.center)
            Button("Se connecter ou créer un compte") { session.signInReason = "" }
                .buttonStyle(FilledButtonStyle())
                .padding(.top, 6)
        }
        .frame(maxWidth: 420)
        .frame(maxWidth: .infinity)
    }
}
