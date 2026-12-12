import SwiftUI

/// Fiche jeu. Ce que la liste connaît déjà s'affiche tout de suite, le reste arrive ensuite.
struct GameView: View {
    let initial: Game
    let api: APIClient

    private enum Sheet: Identifiable {
        case add, edit(CollectionItem), wish, review

        var id: String {
            switch self {
            case .add: "add"
            case .edit(let item): item.id.uuidString
            case .wish: "wish"
            case .review: "review"
            }
        }
    }

    @Environment(Library.self) private var library
    @Environment(OfflineStore.self) private var store
    @Environment(Session.self) private var session
    @State private var detail: GameDetail?
    @State private var error: String?
    @State private var sheet: Sheet?
    @State private var box: GameBox?
    @State private var asksCollection = false
    @State private var picksDeletion = false

    private var game: Game { detail?.game ?? initial }

    var body: some View {
        Screen("", isPushed: true) {
            ScrollView {
                VStack(spacing: 24) {
                    header
                    actions
                    ForEach(library.copies(of: game)) { copyCard($0) }
                    if !library.copies(of: game).isEmpty { reviewCard }
                    if let detail {
                        facts(detail)
                        SynopsisView(gameID: detail.id, source: detail.summaryEn)
                    } else if let error {
                        LoadFailure(message: error) { Task { await load() } }
                    } else {
                        ProgressView().tint(.textSecondary).padding(24)
                    }
                }
                .padding(.horizontal, Spacing.gutter)
                .padding(.bottom, 32)
            }
        }
        .task { if detail == nil { await load() } }
        .task { if !library.hasLoaded { await library.load() } }
        .showsBox($box, api: api)
        .modifier(CollectionAlerts(
            copies: library.copies(of: game), asks: $asksCollection, picksDeletion: $picksDeletion,
            add: { sheet = .add }, delete: { copy in Task { await library.delete(copy) } }
        ))
        .sheet(item: $sheet) { sheet in
            switch sheet {
            case .add: CopyForm(game: game, editions: detail?.editions ?? [])
            case .edit(let item): CopyForm(game: game, editions: detail?.editions ?? [], existing: item)
            case .wish: WishForm(game: game)
            case .review: ReviewForm(game: game, existing: library.review(of: game))
            }
        }
    }

    private var header: some View {
        VStack(spacing: 14) {
            cover
            Text(game.name)
                .textStyle(.title)
                .multilineTextAlignment(.center)
                .accessibilityAddTraits(.isHeader)
            if let detail {
                VStack(spacing: 0) {
                    if detail.publishers.map(\.id) == detail.developers.map(\.id) {
                        credit("Développeur et éditeur", detail.developers)
                    } else {
                        credit("Développeur", detail.developers)
                        credit("Éditeur", detail.publishers)
                    }
                }
                FlowLayout(isCentered: true) {
                    ForEach(detail.genres) { Pill(text: $0.name) }
                }
            }
        }
    }

    /// Toucher la jaquette montre la boîte. Plusieurs consoles : un menu demande laquelle.
    @ViewBuilder private var cover: some View {
        let boxes = GameBox.choices(for: game, copies: library.copies(of: game), wishes: library.wishes(for: game))
        let image = Cover(imageID: game.coverImageId, title: game.name)
            .frame(width: 190)
            .accessibilityHidden(true)
        let label = image.overlay(alignment: .topTrailing) { BoxBadge() }.contentShape(.rect)
        Group {
            if boxes.count > 1 {
                Menu {
                    ForEach(boxes) { choice in
                        Button(choice.label) { box = choice }
                    }
                } label: { label }
            } else if let only = boxes.first {
                Button { box = only } label: { label }
            } else {
                image
            }
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Boîte 3D, \(game.name)")
    }

    @ViewBuilder private func credit(_ role: String, _ companies: [Company]) -> some View {
        if !companies.isEmpty {
            FlowLayout(spacing: 6, isCentered: true) {
                Text("\(role) :")
                    .textStyle(.body, color: .textSecondary)
                    .frame(minHeight: Spacing.touchTarget)
                ForEach(companies) { company in
                    NavigationLink(company.name, value: company).buttonStyle(LinkButtonStyle())
                }
            }
        }
    }

    private var actions: some View {
        ActionRow {
            ToggleActionButton(
                title: "Collection", icon: "books.vertical", tint: .collection, isOn: !library.copies(of: game).isEmpty
            ) {
                guard session.requireAccount("Connecte-toi pour ajouter ce jeu à ta collection.") else { return }
                if library.copies(of: game).isEmpty { sheet = .add } else { asksCollection = true }
            }
            ToggleActionButton(
                title: "Envie", icon: "heart", tint: .wish, isOn: !library.wishes(for: game).isEmpty, action: wish
            )
        }
    }

    /// Une seule plateforme : pas de question à poser.
    private func wish() {
        guard session.requireAccount("Connecte-toi pour ajouter ce jeu à tes envies.") else { return }
        if game.platforms.count == 1, library.copies(of: game).isEmpty {
            Task { await library.toggleWish(game, on: game.platforms[0]) }
        } else {
            sheet = .wish
        }
    }

    /// Seuls les jeux de la collection se notent.
    @ViewBuilder private var reviewCard: some View {
        if let review = library.review(of: game) {
            Button { sheet = .review } label: {
                VStack(alignment: .leading, spacing: 10) {
                    HStack {
                        Text("Mon avis").textStyle(.headline)
                        if let rank = review.topRank {
                            Text("n° \(rank) de mon Top").textStyle(.caption, color: .review)
                        }
                        Spacer()
                        ScoreBadge(score: review.score)
                    }
                    if !review.text.isEmpty {
                        Text(review.text)
                            .textStyle(.body, color: .textSecondary)
                            .lineLimit(6)
                            .multilineTextAlignment(.leading)
                    }
                }
                .padding(14)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(Color.surface, in: .rect(cornerRadius: Radius.card))
                .contentShape(.rect)
            }
            .buttonStyle(.plain)
            .accessibilityHint("Modifier mon avis")
        } else {
            Button { sheet = .review } label: {
                Label("Noter ce jeu", systemImage: "star")
                    .font(TextStyle.button.font)
                    .foregroundStyle(Color.review)
                    .frame(maxWidth: .infinity, minHeight: 48)
                    .background(Color.surfaceRaised, in: .rect(cornerRadius: Radius.card))
                    .contentShape(.rect)
            }
            .buttonStyle(.plain)
        }
    }

    private func copyCard(_ item: CollectionItem) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text(item.platform.name).textStyle(.headline)
                    Text("\(item.format.label), édition \(item.edition)").textStyle(.caption, color: .textSecondary)
                }
                Spacer()
                Button { sheet = .edit(item) } label: {
                    Image(systemName: "pencil")
                        .font(.system(size: 18, weight: .medium))
                        .foregroundStyle(Color.collection)
                        .frame(width: Spacing.touchTarget, height: Spacing.touchTarget)
                        .contentShape(.rect)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Modifier l'exemplaire \(item.platform.name)")
            }
            SegmentedChoice(
                options: GameStatus.allCases.map { ($0, $0.gameLabel) },
                selection: Binding {
                    item.status
                } set: { status in
                    guard status != item.status else { return }
                    var changed = item
                    changed.status = status
                    Task { await library.save(changed) }
                }
            )
        }
        .padding(14)
        .background(Color.surface, in: .rect(cornerRadius: Radius.card))
    }

    private func facts(_ detail: GameDetail) -> some View {
        VStack(alignment: .leading, spacing: 16) {
            if let franchise = detail.franchise {
                VStack(alignment: .leading, spacing: 0) {
                    Text("Licence").textStyle(.caption, color: .textSecondary)
                    NavigationLink(franchise.name, value: franchise).buttonStyle(LinkButtonStyle())
                }
            }
            if let release = detail.release { fact("Date de sortie", release.date.label(release.precision)) }
            if let hours = detail.hours { fact("Durée de vie", hours.label) }
            if !detail.platforms.isEmpty { fact("Plateformes", detail.platforms.map(\.name).joined(separator: ", ")) }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func fact(_ label: String, _ value: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(label).textStyle(.caption, color: .textSecondary)
            Text(value).textStyle(.body)
        }
        .accessibilityElement(children: .combine)
    }

    private func load() async {
        error = nil
        let path = "games/\(initial.id)"
        // Fiche déjà consultée : visible tout de suite, même sans réseau.
        detail = store.answer(path)
        do {
            detail = try await store.get(path, from: api)
        } catch {
            if !(error is CancellationError), detail == nil { self.error = error.localizedDescription }
        }
    }
}

/// Bouton Collection d'un jeu déjà possédé : supprimer, ou ajouter un autre exemplaire.
private struct CollectionAlerts: ViewModifier {
    let copies: [CollectionItem]
    @Binding var asks: Bool
    @Binding var picksDeletion: Bool
    let add: () -> Void
    let delete: (CollectionItem) -> Void

    func body(content: Content) -> some View {
        content
            .alert(
                copies.count > 1 ? "Tu as \(copies.count) exemplaires" : "Veux-tu le supprimer de ta collection ?",
                isPresented: $asks
            ) {
                if copies.count > 1 {
                    Button("Ajouter un exemplaire", action: add)
                    Button("Supprimer un exemplaire", role: .destructive) { picksDeletion = true }
                } else if let copy = copies.first {
                    Button("Supprimer", role: .destructive) { delete(copy) }
                    Button("Ajouter un autre exemplaire", action: add)
                }
                Button("Annuler", role: .cancel) {}
            } message: {
                if copies.count > 1 {
                    Text("Veux-tu en ajouter un nouveau ou en supprimer un ?")
                } else if let copy = copies.first {
                    Text("\(name(copy)). Son statut et son édition seront perdus.")
                }
            }
            .alert("Lequel supprimer ?", isPresented: $picksDeletion) {
                ForEach(copies) { copy in
                    Button(name(copy), role: .destructive) { delete(copy) }
                }
                Button("Annuler", role: .cancel) {}
            } message: {
                Text("Son statut et son édition seront perdus.")
            }
    }

    private func name(_ copy: CollectionItem) -> String {
        "\(CaseStyle.of(copy.platform).label(for: copy.platform)), \(copy.format.label), \(copy.edition)"
    }
}

nonisolated extension GameDetail.Hours {
    /// Une ligne par mesure connue.
    var label: String {
        [
            main.map { "\($0) h pour l'histoire" },
            normal.map { "\($0) h avec les quêtes annexes" },
            complete.map { "\($0) h pour tout finir" },
        ].compactMap(\.self).joined(separator: "\n")
    }
}

extension View {
    /// Destinations communes à tous les onglets.
    func gameDestinations(api: APIClient) -> some View {
        navigationDestination(for: Game.self) { GameView(initial: $0, api: api) }
            .navigationDestination(for: AppRoute.self) { $0.destination(api: api) }
            .navigationDestination(for: Company.self) { CatalogView(company: $0, api: api) }
            .navigationDestination(for: GameDetail.Franchise.self) { CatalogView(franchise: $0, api: api) }
    }
}
