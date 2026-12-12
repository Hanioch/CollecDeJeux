import SwiftUI

/// Page studio (avec le bouton Suivre) ou page licence.
struct CatalogView: View {
    private let title: String
    private let company: Company?
    @State private var model: CatalogModel
    @State private var showsBatch = false
    @Environment(Library.self) private var library
    @Environment(Follows.self) private var follows
    @Environment(Session.self) private var session

    init(company: Company, api: APIClient) {
        title = company.name
        self.company = company
        _model = State(initialValue: CatalogModel(api: api, path: "companies/\(company.id)"))
    }

    init(franchise: GameDetail.Franchise, api: APIClient) {
        title = franchise.name
        company = nil
        _model = State(initialValue: CatalogModel(api: api, path: "franchises/\(franchise.id)"))
    }

    var body: some View {
        let owned = Dictionary(grouping: library.items, by: \.game.id)
        let isReady = model.hasLoaded && library.hasLoaded
        Screen(title, isPushed: true) {
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 16) {
                    if let company { header(company) }
                    if isReady {
                        if model.games.isEmpty {
                            EmptyState(icon: "gamecontroller", title: "Aucun jeu", message: "IGDB ne liste pas encore de jeu ici.")
                        } else {
                            selectionBar(owned: Set(owned.keys))
                            ForEach(model.games) { row($0, copies: owned[$0.id] ?? []) }
                        }
                    } else if let error = model.error ?? library.loadError {
                        LoadFailure(message: error) { Task { await load() } }
                    } else {
                        ProgressView().tint(.textSecondary).frame(maxWidth: .infinity).padding(48)
                    }
                }
                .padding(.horizontal, Spacing.gutter)
                .padding(.bottom, 24)
            }
            .safeAreaInset(edge: .bottom, spacing: 0) { if isReady, !model.selection.isEmpty { addBar } }
        }
        .task { await load() }
        .sheet(isPresented: $showsBatch) {
            BatchForm(games: model.selectedGames, owned: owned.mapValues { Set($0.map(\.platform.id)) }, add: add)
        }
    }

    private func load() async {
        async let page: Void = model.hasLoaded ? () : model.load()
        async let items: Void = library.hasLoaded ? () : library.load()
        async let followed: Void = follows.hasLoaded ? () : follows.load()
        _ = await (page, items, followed)
    }

    private func header(_ company: Company) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            if let role = model.role { Text(role).textStyle(.body, color: .textSecondary) }
            let isOn = follows.isFollowing(company)
            Button {
                guard session.requireAccount("Connecte-toi pour suivre \(company.name) et voir ses sorties dans ton Planning.") else { return }
                Task { await follows.toggle(company) }
            } label: {
                Label(isOn ? "Suivi" : "Suivre", systemImage: isOn ? "checkmark" : "plus")
                    .font(TextStyle.button.font)
                    .foregroundStyle(isOn ? Color.onAccent : .collection)
                    .padding(.horizontal, 20)
                    .padding(.vertical, 8)
                    .frame(minHeight: Spacing.touchTarget)
                    .background(isOn ? Color.collection : .surfaceRaised, in: .rect(cornerRadius: Radius.card))
                    .contentShape(.rect)
            }
            .buttonStyle(.plain)
            .disabled(!follows.hasLoaded)
            .accessibilityLabel("Suivre \(company.name)")
            .accessibilityAddTraits(isOn ? .isSelected : [])
        }
    }

    private func selectionBar(owned: Set<Int>) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(counted(model.games.count, "jeu", "jeux")).textStyle(.title).accessibilityAddTraits(.isHeader)
            FlowLayout(spacing: 20) {
                Button("Tout sélectionner") {
                    guard session.requireAccount(Self.addReason) else { return }
                    model.selectAll(except: owned)
                }
                Button("Tout désélectionner") { model.selection = [] }
                    .disabled(model.selection.isEmpty)
            }
            .buttonStyle(LinkButtonStyle())
        }
    }

    private func row(_ game: Game, copies: [CollectionItem]) -> some View {
        let isSelected = model.selection.contains(game.id)
        return HStack(spacing: 4) {
            Button {
                guard session.requireAccount(Self.addReason) else { return }
                model.toggle(game)
            } label: {
                Image(systemName: isSelected ? "checkmark.square.fill" : "square")
                    .font(.system(size: 22))
                    .foregroundStyle(isSelected ? Color.collection : .textSecondary)
                    .frame(width: Spacing.touchTarget, height: 72)
                    .contentShape(.rect)
            }
            .accessibilityLabel("Sélectionner \(game.name)")
            .accessibilityAddTraits(isSelected ? .isSelected : [])
            NavigationLink(value: game) {
                VStack(alignment: .leading, spacing: 6) {
                    GameRow(game: game)
                    if !copies.isEmpty {
                        Label("Dans ta collection : \(platformNames(copies))", systemImage: "books.vertical.fill")
                            .textStyle(.caption, color: .collection)
                    }
                }
            }
        }
        .buttonStyle(.plain)
        .padding(.leading, -11)
    }

    private func platformNames(_ copies: [CollectionItem]) -> String {
        Set(copies.map(\.platform.shortName)).sorted().joined(separator: ", ")
    }

    private var addBar: some View {
        Button("Ajouter \(counted(model.selection.count, "jeu", "jeux")) à ma collection") { showsBatch = true }
            .buttonStyle(FilledButtonStyle())
            .padding(.horizontal, Spacing.gutter)
            .padding(.vertical, 10)
            .background(Color.background)
            .overlay(alignment: .top) { Rectangle().fill(Color.separatorLine).frame(height: 1) }
    }

    private static let addReason = "Connecte-toi pour ajouter ces jeux à ta collection."

    private func add(_ items: [CollectionItem]) {
        model.selection.subtract(items.map(\.game.id))
        Task { await library.save(items) }
    }
}
