import SwiftUI

struct SearchView: View {
    @State private var model: SearchModel
    @State private var discover: DiscoverModel
    private let api: APIClient

    init(api: APIClient) {
        self.api = api
        _model = State(initialValue: SearchModel(api: api))
        _discover = State(initialValue: DiscoverModel(api: api))
    }

    var body: some View {
        Screen("Recherche") {
            SearchField(prompt: prompt, text: $model.text)
            SegmentedChoice(options: SearchModel.Mode.allCases.map { ($0, $0.rawValue) }, selection: $model.mode)
        } content: {
            results
        }
        .task(id: model.trigger) { await model.search() }
        .gameDestinations(api: api)
        .navigationDestination(for: Tag.self) { GenreGamesView(genre: $0, api: api) }
        .navigationDestination(for: DiscoverRow.self) { DiscoverRowView(row: $0, api: api) }
    }

    private var prompt: String {
        switch model.mode {
        case .games: "Titre d'un jeu"
        case .genres: "Filtrer les genres"
        case .companies: "Nom d'un studio"
        case .profiles: "Pseudo exact"
        }
    }

    @ViewBuilder private var results: some View {
        switch model.mode {
        case .games:
            if model.query.isEmpty {
                DiscoverView(model: discover)
            } else {
                GameList(pager: model.pager, emptyTitle: "Aucun jeu trouvé", emptyMessage: "Vérifie l'orthographe ou essaie un mot du titre.")
            }
        case .genres:
            list(model.filteredGenres, emptyTitle: "Aucun genre trouvé") { genre in
                NavigationLink(value: genre) { row(genre.name) }.buttonStyle(.plain)
            }
        case .companies:
            if model.query.isEmpty {
                hint("Trouve un studio", "Tape le nom d'un développeur ou d'un éditeur.")
            } else {
                list(model.companies, emptyTitle: model.hasSearchedCompanies ? "Aucun studio trouvé" : nil) { company in
                    NavigationLink(value: company) { row(company.name) }.buttonStyle(.plain)
                }
            }
        case .profiles:
            profileResult
        }
    }

    @ViewBuilder private var profileResult: some View {
        let handle = Handle.normalize(model.text)
        if handle.isEmpty {
            hint("Trouve un profil", "Tape le pseudo exact d'une personne dont le profil est public.")
        } else {
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    if let problem = Handle.problem(handle) {
                        Text(problem).textStyle(.body, color: .textSecondary).padding(.top, 12)
                    } else {
                        NavigationLink(value: AppRoute.user(handle)) { row("Voir le profil de @\(handle)") }
                            .buttonStyle(.plain)
                    }
                }
                .padding(.horizontal, Spacing.gutter)
            }
            .scrollDismissesKeyboard(.immediately)
        }
    }

    private func hint(_ title: String, _ message: String) -> some View {
        ScrollView { EmptyState(icon: "magnifyingglass", title: title, message: message) }
    }

    private func list<Item: Identifiable>(
        _ items: [Item], emptyTitle: String?, @ViewBuilder content: @escaping (Item) -> some View
    ) -> some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 0) {
                if let error = model.error {
                    LoadFailure(message: error) { Task { await model.search() } }
                } else if model.isLoading, items.isEmpty {
                    ProgressView().tint(.textSecondary).frame(maxWidth: .infinity).padding(24)
                } else if items.isEmpty, let emptyTitle {
                    EmptyState(icon: "magnifyingglass", title: emptyTitle, message: "Essaie un autre nom.")
                } else {
                    ForEach(items, content: content)
                }
            }
            .padding(.horizontal, Spacing.gutter)
        }
        .scrollDismissesKeyboard(.immediately)
    }

    private func row(_ name: String) -> some View {
        HStack {
            Text(name).textStyle(.headline)
            Spacer()
            Image(systemName: "chevron.right").foregroundStyle(Color.textSecondary).accessibilityHidden(true)
        }
        .frame(minHeight: 52)
        .contentShape(.rect)
        .overlay(alignment: .bottom) { Rectangle().fill(Color.separatorLine).frame(height: 1) }
    }
}

struct GenreGamesView: View {
    let genre: Tag
    @State private var pager: GamePager

    init(genre: Tag, api: APIClient) {
        self.genre = genre
        _pager = State(initialValue: GamePager { page in
            try await api.get("genres/\(genre.id)/games", query: ["page": String(page)])
        })
    }

    var body: some View {
        Screen(genre.name, isPushed: true) {
            GameList(pager: pager, emptyTitle: "Aucun jeu", emptyMessage: "IGDB n'a pas de jeu noté dans ce genre.")
        }
        .task { if !pager.hasLoaded { await pager.loadMore() } }
    }
}
