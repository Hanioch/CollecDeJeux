import SwiftUI

struct NewsView: View {
    let api: APIClient

    private enum Period: String, CaseIterable {
        case recent, upcoming

        var label: String { self == .recent ? "Récentes" : "À venir" }
    }

    /// Ce qui change la liste. Les genres sont lus par le serveur.
    private struct Query: Hashable {
        let period: Period
        let platformID: Int
        let genres: Set<Int>
        /// Le profil est arrivé, ou a échoué : on évite de charger la liste deux fois.
        let isReady: Bool
    }

    @Environment(Profile.self) private var profile
    @Environment(Session.self) private var session
    @State private var period = Period.recent
    /// 0 : toutes les plateformes.
    @AppStorage("newsPlatform") private var platformID = 0
    @AppStorage("newsPlatformName") private var platformName = ""
    @State private var pager = GamePager()
    @State private var loaded: Query?
    @State private var showsFilter = false

    private var query: Query {
        Query(
            period: period, platformID: platformID, genres: profile.genreIDs,
            // Un visiteur n'a pas de profil : toutes les sorties, tout de suite.
            isReady: session.isGuest || profile.hasLoaded || profile.loadError != nil
        )
    }

    var body: some View {
        Screen("Nouveautés") {
            SegmentedChoice(options: Period.allCases.map { ($0, $0.label) }, selection: $period)
            FlowLayout(spacing: 20) {
                if session.isGuest {
                    Button {
                        _ = session.requireAccount("Connecte-toi pour choisir tes genres favoris.")
                    } label: { Label(genresLabel, systemImage: "tag") }
                } else {
                    NavigationLink(value: AppRoute.genres) { Label(genresLabel, systemImage: "tag") }
                }
                Button { showsFilter = true } label: {
                    Label(platformID == 0 ? "Toutes les plateformes" : platformName, systemImage: "line.3.horizontal.decrease")
                }
            }
            .buttonStyle(LinkButtonStyle())
        } content: {
            GameList(
                pager: pager, emptyTitle: "Aucune sortie à afficher",
                emptyMessage: "Ajoute des genres ou choisis une autre plateforme."
            )
            .refreshable { await load(force: true) }
        }
        .task {
            if !profile.hasLoaded { await profile.load() }
        }
        .task(id: query) { await load() }
        .gameDestinations(api: api)
        .sheet(isPresented: $showsFilter) {
            PlatformFilter(api: api, platformID: $platformID, platformName: $platformName)
        }
    }

    private var genresLabel: String {
        profile.genreIDs.isEmpty ? "Tous les genres" : counted(profile.genreIDs.count, "genre", "genres")
    }

    private func load(force: Bool = false) async {
        // Retour depuis une fiche ou un autre onglet : la liste et sa position restent.
        guard query.isReady, force || query != loaded || !pager.hasLoaded else { return }
        loaded = query
        var parameters = ["period": period.rawValue]
        if platformID != 0 { parameters["platform"] = String(platformID) }
        pager.reset { [api, parameters] page in
            try await api.get("news", query: parameters.merging(["page": String(page)]) { $1 })
        }
        await pager.loadMore()
    }
}

private struct PlatformFilter: View {
    let api: APIClient
    @Binding var platformID: Int
    @Binding var platformName: String
    @State private var platforms: [Platform] = []
    @Environment(OfflineStore.self) private var store
    @State private var error: String?
    @Environment(Follows.self) private var follows
    @Environment(\.dismiss) private var dismiss

    /// Plateformes qui reçoivent encore des jeux, plus celles qu'on suit.
    private var choices: [Platform] {
        let ids = Platform.current + [14, 3, 39, 34]
        let current = ids.compactMap { id in platforms.first { $0.id == id } }
        return current + follows.platforms.filter { !ids.contains($0.id) }
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                Text("Plateforme").textStyle(.title).accessibilityAddTraits(.isHeader)
                if !platforms.isEmpty {
                    ChipChoice(
                        options: [(0, "Toutes")] + choices.map { ($0.id, $0.shortName) },
                        selection: Binding { platformID } set: { id in
                            platformID = id
                            platformName = choices.first { $0.id == id }?.shortName ?? ""
                        }
                    )
                } else if let error {
                    LoadFailure(message: error) { Task { await load() } }
                } else {
                    ProgressView().tint(.textSecondary).frame(maxWidth: .infinity).padding(24)
                }
                Button("Terminé") { dismiss() }.buttonStyle(FilledButtonStyle())
            }
            .padding(Spacing.gutter)
            .padding(.top, 16)
        }
        .flatScroll()
        .presentationBackground(Color.background)
        .presentationDetents([.medium, .large])
        .presentationDragIndicator(.visible)
        .task { await load() }
    }

    private func load() async {
        error = nil
        do {
            platforms = try await store.get("platforms", from: api)
        } catch {
            if !(error is CancellationError) { self.error = error.localizedDescription }
        }
    }
}
