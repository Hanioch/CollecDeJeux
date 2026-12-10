import SwiftUI

/// Après la création du compte : pseudo (connexion Apple), genres favoris, puis consoles à suivre.
struct WelcomeView: View {
    private let api: APIClient
    @Environment(Session.self) private var session
    @State private var profile: Profile
    @State private var follows: Follows
    @State private var genres: Set<Int> = []
    @State private var showsConsoles = false
    @State private var submission = Submission()
    @State private var text = ""

    init(api: APIClient, store: OfflineStore) {
        self.api = api
        _profile = State(initialValue: Profile(api: api, store: store))
        _follows = State(initialValue: Follows(api: api, store: store))
    }

    var body: some View {
        VStack(spacing: 0) {
            if !profile.hasLoaded {
                if let error = profile.loadError {
                    LoadFailure(message: error) { Task { await profile.load() } }.padding(Spacing.gutter)
                } else {
                    ProgressView().tint(.textSecondary).frame(maxWidth: .infinity, maxHeight: .infinity)
                }
            } else if profile.handle == nil {
                HandleForm(profile: profile, actionTitle: "Continuer")
            } else if showsConsoles {
                consoles
            } else {
                genrePage
            }
        }
        .task { await profile.load() }
        .background(Color.background)
        .environment(follows)
        .alert("Action impossible", isPresented: Binding { follows.error != nil } set: { if !$0 { follows.error = nil } }) {
            Button("OK") {}
        } message: {
            Text(follows.error ?? "")
        }
    }

    private var genrePage: some View {
        page(
            "Tes genres favoris", "Les Nouveautés montreront leurs sorties. Tu pourras changer d'avis dans les réglages.",
            action: genres.isEmpty ? "Passer" : "Continuer"
        ) {
            GenrePicker(api: api, selection: $genres)
            if let error = submission.error {
                Text(error).textStyle(.body, color: .wish).padding(.top, 16)
            }
        } next: {
            guard !genres.isEmpty else {
                showsConsoles = true
                return
            }
            submission.run {
                try await profile.saveGenres(genres)
                showsConsoles = true
            }
        }
    }

    private var consoles: some View {
        page(
            "Tes consoles", "Suis-les pour voir leurs prochaines sorties dans le planning. C'est facultatif.",
            action: follows.platforms.isEmpty ? "Passer" : "Terminer"
        ) {
            SearchField(prompt: "Nom d'une console", text: $text)
            PlatformList(api: api, text: text)
        } next: {
            session.finishWelcome()
        }
    }

    private func page(
        _ title: String, _ message: String, action: String,
        @ViewBuilder content: () -> some View, next: @escaping () -> Void
    ) -> some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 0) {
                Text(title).textStyle(.screenTitle).accessibilityAddTraits(.isHeader)
                Text(message).textStyle(.body, color: .textSecondary).padding(.top, 8).padding(.bottom, 20)
                content()
            }
            .padding(.horizontal, Spacing.gutter)
            .padding(.top, 24)
            .padding(.bottom, 24)
        }
        .scrollDismissesKeyboard(.immediately)
        .flatScroll()
        .coversStatusBar()
        .safeAreaInset(edge: .bottom, spacing: 0) {
            Button(action, action: next)
                .buttonStyle(FilledButtonStyle())
                .disabled(submission.isSending)
                .padding(.horizontal, Spacing.gutter)
                .padding(.vertical, 10)
                .background(Color.background)
                .overlay(alignment: .top) { Rectangle().fill(Color.separatorLine).frame(height: 1) }
        }
    }
}
