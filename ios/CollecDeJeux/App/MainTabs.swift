import Network
import SwiftUI

enum AppTab: String, CaseIterable, Identifiable {
    case news, planning, collection, search, reviews

    var id: Self { self }

    var title: String {
        switch self {
        case .search: "Recherche"
        case .news: "Nouveautés"
        case .collection: "Collection"
        case .planning: "Planning"
        case .reviews: "Mes avis"
        }
    }

    var icon: String {
        switch self {
        case .search: "magnifyingglass"
        case .news: "gamecontroller"
        case .collection: "books.vertical.fill"
        case .planning: "calendar"
        case .reviews: "star"
        }
    }
}

/// Cinq onglets, chacun avec son historique. La barre système est remplacée :
/// son effet de verre (iOS 26 et plus) sort de la direction visuelle.
struct MainTabs: View {
    @State private var selection: AppTab = .news
    @State private var library: Library
    @State private var follows: Follows
    @State private var profile: Profile
    /// Profil ouvert depuis un lien (`…/u/pseudo`).
    @State private var linkedProfile: UserRoute?
    @Environment(\.scenePhase) private var scenePhase
    @Environment(Session.self) private var session
    private let api: APIClient

    /// Créée à chaque connexion : la collection d'un compte ne reste pas pour le suivant.
    init(api: APIClient, store: OfflineStore) {
        self.api = api
        _library = State(initialValue: Library(api: api, store: store))
        _follows = State(initialValue: Follows(api: api, store: store))
        _profile = State(initialValue: Profile(api: api, store: store))
    }

    var body: some View {
        VStack(spacing: 0) {
            TabView(selection: $selection) {
                ForEach(AppTab.allCases) { tab in
                    Tab(value: tab) {
                        NavigationStack { root(tab) }
                            .toolbarVisibility(.hidden, for: .tabBar)
                    }
                }
            }
            if library.isOffline { OfflineBar(pendingCount: library.pending.count) }
            TabBar(selection: $selection)
        }
        .background(Color.tabBar)
        .ignoresSafeArea(.keyboard, edges: .bottom)
        .environment(library)
        .environment(follows)
        .environment(profile)
        // Au lancement, au retour dans l'app et au retour du réseau.
        .task(id: scenePhase) { if scenePhase == .active { await library.load() } }
        .task {
            for await path in NWPathMonitor() where path.status == .satisfied && library.isOffline {
                await library.load()
            }
        }
        .task { await follows.load() }
        .task(id: scenePhase) { if scenePhase == .active { await profile.load() } }
        // Pseudo obligatoire : comptes Apple, anciens comptes, pseudo retiré par la modération.
        .fullScreenCover(isPresented: Binding { profile.hasLoaded && profile.handle == nil } set: { _ in }) {
            HandleForm(profile: profile).interactiveDismissDisabled()
        }
        .onOpenURL { url in
            if let route = UserRoute(url: url) { linkedProfile = route }
        }
        .sheet(item: $linkedProfile) { route in
            NavigationStack {
                PublicProfileView(handle: route.handle).gameDestinations(api: api)
            }
            .environment(library)
            .environment(follows)
            .environment(profile)
        }
        .sheet(isPresented: Binding { session.signInReason != nil } set: { if !$0 { session.signInReason = nil } }) {
            SignInView(reason: session.signInReason)
        }
        .alert("Action impossible", isPresented: Binding { failure != nil } set: { if !$0 { library.error = nil; follows.error = nil } }) {
            Button("OK") {}
        } message: {
            Text(failure ?? "")
        }
    }

    private var failure: String? { library.error ?? follows.error }

    @ViewBuilder private func root(_ tab: AppTab) -> some View {
        switch tab {
        case .search: SearchView(api: api)
        case .news: NewsView(api: api)
        case .collection:
            AccountOnly(tab.title, icon: tab.icon, api: api, message: "Range tes jeux comme sur une étagère, avec tes envies et tes statistiques.") {
                CollectionView(api: api)
            }
        case .planning:
            AccountOnly(tab.title, icon: tab.icon, api: api, message: "Suis tes consoles et tes studios préférés pour voir leurs prochaines sorties ici.") {
                PlanningView(api: api)
            }
        case .reviews:
            AccountOnly(tab.title, icon: tab.icon, api: api, message: "Note tes jeux, range ton Top 10 et crée tes tier lists.") {
                ReviewsView(api: api)
            }
        }
    }
}

/// Dit que les données affichées sont celles de l'iPhone, et ce qui reste à envoyer.
private struct OfflineBar: View {
    let pendingCount: Int

    var body: some View {
        Label(
            pendingCount == 0
                ? "Hors ligne. Ta collection reste consultable."
                : "Hors ligne. \(counted(pendingCount, "modification", "modifications")) à envoyer.",
            systemImage: "wifi.slash"
        )
        .textStyle(.caption)
        .padding(.horizontal, Spacing.gutter)
        .padding(.vertical, 8)
        .frame(maxWidth: .infinity)
        .background(Color.surfaceRaised)
        .accessibilityElement(children: .combine)
    }
}

struct TabBar: View {
    @Binding var selection: AppTab

    /// Hauteur dont le rond de Collection dépasse au-dessus de la barre.
    private static let bump: CGFloat = 26

    var body: some View {
        HStack(spacing: 0) {
            ForEach(AppTab.allCases) { tab in
                Button { selection = tab } label: {
                    VStack(spacing: 4) {
                        if tab == .collection {
                            // L'onglet principal, au centre : un rond qui dépasse de la barre,
                            // plein seulement quand il est sélectionné.
                            let isOn = selection == tab
                            Image(systemName: tab.icon)
                                .font(.system(size: 26, weight: .semibold))
                                .foregroundStyle(isOn ? Color.onAccent : .textSecondary)
                                .frame(width: 60, height: 60)
                                .background(isOn ? Color.collection : .surfaceRaised, in: .circle)
                                .overlay {
                                    Circle().strokeBorder(Color.tabBar, lineWidth: 4)
                                }
                                .shadow(color: .black.opacity(0.35), radius: 6, y: 3)
                                .scaleEffect(isOn ? 1 : 0.92)
                                .frame(height: 24)
                                .offset(y: -14)
                        } else {
                            Image(systemName: tab.icon)
                                .font(.system(size: 20, weight: .medium))
                                .frame(height: 24)
                        }
                        // Taille fixe, comme la barre système : l'appui long l'affiche en grand.
                        Text(tab.title).font(.custom("Manrope-SemiBold", fixedSize: 11))
                    }
                    .foregroundStyle(selection == tab ? Color.collection : .textSecondary)
                    .frame(maxWidth: .infinity, minHeight: 54)
                    // Le rond de Collection dépasse de la barre : sa partie haute doit aussi répondre.
                    .contentShape(RaisedTop(height: tab == .collection ? Self.bump : 0))
                    .animation(.snappy(duration: 0.2), value: selection)
                }
                .buttonStyle(.plain)
                .accessibilityLabel(tab.title)
                .accessibilityAddTraits(selection == tab ? .isSelected : [])
                .accessibilityShowsLargeContentViewer { Label(tab.title, systemImage: tab.icon) }
            }
        }
        .background(alignment: .top) {
            Rectangle().fill(Color.separatorLine).frame(height: 1)
        }
        .background(Color.tabBar, ignoresSafeAreaEdges: .bottom)
        .accessibilityElement(children: .contain)
        .accessibilityAddTraits(.isTabBar)
    }
}

/// Rectangle prolongé vers le haut, pour la zone de toucher d'un bouton qui dépasse.
private nonisolated struct RaisedTop: Shape {
    let height: CGFloat

    func path(in rect: CGRect) -> Path {
        Path(CGRect(x: rect.minX, y: rect.minY - height, width: rect.width, height: rect.height + height))
    }
}
