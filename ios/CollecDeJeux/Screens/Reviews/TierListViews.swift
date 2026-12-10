import SwiftUI

/// Ouvre une tier list depuis la liste.
struct TierListRoute: Hashable {
    let id: UUID
}

/// Couleurs classiques des rangs, de S à D.
private let tierColors: [Color] = [
    Color(hex: 0xFF7F7F), Color(hex: 0xFFBF7F), Color(hex: 0xFFDF7F), Color(hex: 0xBFFF7F), Color(hex: 0x7FBFFF),
]

/// Mes tier lists, avec de quoi en créer une.
struct TierListsSection: View {
    @Environment(Library.self) private var library
    @Binding var opened: TierListRoute?
    @State private var creates = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                if library.ownedGames.isEmpty {
                    EmptyState(
                        icon: "square.stack.3d.up",
                        title: "Pas encore de jeux à classer",
                        message: "Ajoute des jeux à ta collection pour faire une tier list."
                    )
                } else {
                    Button { creates = true } label: {
                        Label("Nouvelle tier list", systemImage: "plus")
                    }
                    .buttonStyle(FilledButtonStyle(tint: .review))
                    if library.tierLists.isEmpty {
                        Text("Choisis des jeux de ta collection, par licence ou par console, et range-les du rang S au rang D.")
                            .textStyle(.body, color: .textSecondary)
                    }
                    ForEach(library.tierLists) { list in
                        NavigationLink(value: TierListRoute(id: list.id)) {
                            card(library.tierList(list.id) ?? list)
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
            .padding(.horizontal, Spacing.gutter)
            .padding(.bottom, Spacing.gutter)
        }
        .sheet(isPresented: $creates) {
            TierListForm { list in
                Task { await library.save(list) }
                opened = TierListRoute(id: list.id)
            }
        }
    }

    private func card(_ list: TierList) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text(list.title).textStyle(.headline).lineLimit(2)
                Spacer()
                Text("\(list.rankedCount)/\(list.games.count) \(list.rankedCount > 1 ? "classés" : "classé")")
                    .textStyle(.caption, color: .textSecondary)
                Image(systemName: "chevron.right").foregroundStyle(Color.textSecondary).accessibilityHidden(true)
            }
            // Aperçu : un ruban de couleur par rang, avec ses premières jaquettes.
            VStack(spacing: 3) {
                ForEach(Array(list.tiers.enumerated()), id: \.offset) { index, tier in
                    HStack(spacing: 4) {
                        Text(tier.name)
                            .font(.custom("Manrope-ExtraBold", size: 11, relativeTo: .caption2))
                            .foregroundStyle(Color.onAccent)
                            .lineLimit(1)
                            .frame(width: 34, height: 26)
                            .background(tierColors[index % tierColors.count], in: .rect(cornerRadius: 4))
                        ForEach(tier.games.prefix(8), id: \.id) { game in
                            Cover(imageID: game.coverImageId, title: "", radius: 3).frame(width: 19)
                        }
                        Spacer(minLength: 0)
                    }
                }
            }
            .accessibilityHidden(true)
        }
        .padding(14)
        .background(Color.surface, in: .rect(cornerRadius: Radius.card))
        .contentShape(.rect)
    }
}

/// Une tier list : on fait glisser les jaquettes d'un rang à l'autre, ou vers « À classer ».
struct TierListView: View {
    let id: UUID
    @Environment(Library.self) private var library
    @Environment(\.dismiss) private var dismiss
    @State private var renamingTier: Int?
    @State private var renamesTitle = false
    @State private var draft = ""
    @State private var confirmsDeletion = false
    @State private var choosesGames = false
    @State private var target: Int?

    private static let coverWidth: CGFloat = 54
    /// Cible de dépôt de la zone « À classer ».
    private static let unranked = -1

    var body: some View {
        if let list = library.tierList(id) {
            Screen(list.title, isPushed: true) {
                HStack {
                    Text("Maintiens une jaquette puis fais-la glisser.")
                        .textStyle(.caption, color: .textSecondary)
                    Spacer()
                    menu(list)
                }
            } content: {
                ScrollView {
                    if list.games.isEmpty {
                        VStack(spacing: 8) {
                            EmptyState(
                                icon: "square.stack.3d.up",
                                title: "Aucun jeu dans cette tier list",
                                message: "Choisis les jeux de ta collection à classer."
                            )
                            Button("Choisir les jeux") { choosesGames = true }
                                .buttonStyle(FilledButtonStyle(tint: .review))
                        }
                        .padding(.horizontal, Spacing.gutter)
                    } else {
                        VStack(spacing: 6) {
                            ForEach(Array(list.tiers.enumerated()), id: \.offset) { index, tier in
                                tierRow(list, index: index, tier: tier)
                            }
                            unrankedSection(list).padding(.top, 20)
                        }
                        .padding(.horizontal, Spacing.gutter)
                        .padding(.bottom, Spacing.gutter)
                    }
                }
            }
            .sheet(isPresented: $choosesGames) {
                TierListForm(existing: list) { save($0) }
            }
            .alert("Renommer le rang", isPresented: Binding { renamingTier != nil } set: { if !$0 { renamingTier = nil } }) {
                TextField("Nom du rang", text: $draft)
                Button("Renommer") { renameTier(list) }
                Button("Annuler", role: .cancel) {}
            }
            .alert("Renommer la tier list", isPresented: $renamesTitle) {
                TextField("Titre", text: $draft)
                Button("Renommer") { rename(list) }
                Button("Annuler", role: .cancel) {}
            }
            .confirmationDialog("Supprimer « \(list.title) » ?", isPresented: $confirmsDeletion, titleVisibility: .visible) {
                Button("Supprimer la tier list", role: .destructive) {
                    Task { await library.delete(list) }
                    dismiss()
                }
            } message: {
                Text("Tes jeux restent dans ta collection et gardent leurs avis.")
            }
        } else {
            Screen("Tier list", isPushed: true) {
                EmptyState(icon: "square.stack.3d.up", title: "Tier list introuvable", message: "Elle a été supprimée.")
            }
        }
    }

    private func menu(_ list: TierList) -> some View {
        Menu {
            Button("Ajouter ou retirer des jeux", systemImage: "checklist") { choosesGames = true }
            Button("Renommer la tier list", systemImage: "pencil") { draft = list.title; renamesTitle = true }
            Button("Tout remettre à classer", systemImage: "arrow.uturn.down") {
                var copy = list
                copy.unranked = list.games
                for index in copy.tiers.indices { copy.tiers[index].games = [] }
                save(copy)
            }
            Button("Supprimer la tier list", systemImage: "trash", role: .destructive) { confirmsDeletion = true }
        } label: {
            Image(systemName: "ellipsis.circle")
                .font(.system(size: 20, weight: .medium))
                .foregroundStyle(Color.collection)
                .frame(width: Spacing.touchTarget, height: Spacing.touchTarget)
                .contentShape(.rect)
        }
        .accessibilityLabel("Options de la tier list")
    }

    private func tierRow(_ list: TierList, index: Int, tier: TierList.Tier) -> some View {
        HStack(alignment: .top, spacing: 8) {
            Button { draft = tier.name; renamingTier = index } label: {
                Text(tier.name)
                    .font(.custom("Manrope-ExtraBold", size: tier.name.count > 3 ? 13 : 22, relativeTo: .title3))
                    .foregroundStyle(Color.onAccent)
                    .multilineTextAlignment(.center)
                    .minimumScaleFactor(0.6)
                    .padding(4)
                    .frame(width: 64)
                    .frame(minHeight: Self.coverWidth * 374 / 264 + 12, maxHeight: .infinity)
                    .background(tierColors[index % tierColors.count], in: .rect(cornerRadius: 8))
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Rang \(tier.name)")
            .accessibilityHint("Renommer ce rang")
            covers(tier.games, list: list, tier: index)
                .frame(maxWidth: .infinity, minHeight: Self.coverWidth * 374 / 264 + 12, alignment: .topLeading)
                .background(dropBackground(index), in: .rect(cornerRadius: 8))
                .dropDestination(for: String.self) { ids, _ in
                    drop(ids, in: list, to: index, before: nil)
                } isTargeted: { target = $0 ? index : (target == index ? nil : target) }
        }
        .fixedSize(horizontal: false, vertical: true)
    }

    private func unrankedSection(_ list: TierList) -> some View {
        let pool = list.unranked
        return VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text("À classer · \(pool.count)").textStyle(.headline).accessibilityAddTraits(.isHeader)
                Spacer()
                Button { choosesGames = true } label: { Label("Jeux", systemImage: "plus.circle") }
                    .buttonStyle(LinkButtonStyle())
                    .accessibilityLabel("Ajouter ou retirer des jeux")
            }
            covers(pool, list: list, tier: nil)
                .frame(maxWidth: .infinity, minHeight: Self.coverWidth * 374 / 264 + 12, alignment: .topLeading)
                .overlay {
                    if pool.isEmpty {
                        Text("Tous les jeux sont classés.").textStyle(.caption, color: .textSecondary)
                    }
                }
                .background(dropBackground(Self.unranked), in: .rect(cornerRadius: 8))
                .dropDestination(for: String.self) { ids, _ in
                    drop(ids, in: list, to: nil, before: nil)
                } isTargeted: { target = $0 ? Self.unranked : (target == Self.unranked ? nil : target) }
        }
    }

    private func dropBackground(_ zone: Int) -> Color {
        target == zone ? Color.surfaceRaised : Color.surface
    }

    private func covers(_ games: [Game], list: TierList, tier: Int?) -> some View {
        FlowLayout(spacing: 6) {
            ForEach(games, id: \.id) { game in
                Cover(imageID: game.coverImageId, title: game.name, radius: 5)
                    .frame(width: Self.coverWidth)
                    .draggable(String(game.id)) {
                        Cover(imageID: game.coverImageId, title: game.name, radius: 5).frame(width: Self.coverWidth)
                    }
                    // Déposé sur une jaquette : le jeu se place juste avant elle.
                    .dropDestination(for: String.self) { ids, _ in
                        drop(ids, in: list, to: tier, before: game.id)
                    }
                    .contextMenu {
                        Button("Retirer de la tier list", systemImage: "minus.circle", role: .destructive) {
                            var copy = list
                            copy.remove(game.id)
                            save(copy)
                        }
                    }
                    .accessibilityLabel(game.name)
                    .accessibilityActions {
                        ForEach(Array(list.tiers.enumerated()), id: \.offset) { index, other in
                            if index != tier {
                                Button("Placer en \(other.name)") { place(game, in: list, to: index) }
                            }
                        }
                        if tier != nil {
                            Button("Remettre à classer") { place(game, in: list, to: nil) }
                        }
                        Button("Retirer de la tier list") {
                            var copy = list
                            copy.remove(game.id)
                            save(copy)
                        }
                    }
            }
        }
        .padding(6)
    }

    private func drop(_ ids: [String], in list: TierList, to tier: Int?, before: Int?) -> Bool {
        guard let id = ids.first.flatMap(Int.init),
              let game = list.games.first(where: { $0.id == id }) else { return false }
        var copy = list
        copy.move(game, to: tier, before: before)
        target = nil
        if copy != list { save(copy) }
        return true
    }

    private func place(_ game: Game, in list: TierList, to tier: Int?) {
        var copy = list
        copy.move(game, to: tier)
        save(copy)
    }

    private func renameTier(_ list: TierList) {
        let name = draft.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let index = renamingTier, !name.isEmpty else { return }
        var copy = list
        copy.tiers[index].name = String(name.prefix(TierList.maxNameLength))
        save(copy)
    }

    private func rename(_ list: TierList) {
        let title = draft.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !title.isEmpty else { return }
        var copy = list
        copy.title = title
        save(copy)
    }

    private func save(_ list: TierList) {
        Task { await library.save(list) }
    }
}
