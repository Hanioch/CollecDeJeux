import SwiftUI

/// Création d'une tier list, ou choix de ses jeux : titre, puis jeux de la collection à cocher.
/// Les filtres par console et la recherche servent à cocher vite un groupe (« Jeux Nintendo »).
struct TierListForm: View {
    let existing: TierList?
    let onDone: (TierList) -> Void
    @Environment(Library.self) private var library
    @Environment(\.dismiss) private var dismiss
    @State private var title: String
    @State private var selected: Set<Int>
    /// Nil : toutes les consoles.
    @State private var platformID: Int?
    @State private var query = ""

    init(existing: TierList? = nil, onDone: @escaping (TierList) -> Void) {
        self.existing = existing
        self.onDone = onDone
        _title = State(initialValue: existing?.title ?? "")
        _selected = State(initialValue: Set(existing?.games.map(\.id) ?? []))
    }

    private var trimmedTitle: String { title.trimmingCharacters(in: .whitespacesAndNewlines) }

    /// Consoles de la collection, la plus fournie d'abord.
    private var platforms: [(platform: Platform, count: Int)] {
        let groups: [Int: [CollectionItem]] = Dictionary(grouping: library.items) { $0.platform.id }
        let counts: [(platform: Platform, count: Int)] = groups.values.map { items in
            (platform: items[0].platform, count: Set(items.map { $0.game.id }).count)
        }
        return counts.sorted { a, b in
            a.count == b.count ? a.platform.name < b.platform.name : a.count > b.count
        }
    }

    private var visible: [Game] {
        let onPlatform = platformID.map { id in Set(library.items.filter { $0.platform.id == id }.map(\.game.id)) }
        let search = query.trimmingCharacters(in: .whitespacesAndNewlines)
        return library.ownedGames.filter { game in
            (onPlatform?.contains(game.id) ?? true) && (search.isEmpty || game.name.localizedStandardContains(search))
        }
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                Text(existing == nil ? "Nouvelle tier list" : "Jeux de la tier list")
                    .textStyle(.title)
                    .accessibilityAddTraits(.isHeader)
                VStack(alignment: .leading, spacing: 10) {
                    Text("Titre").textStyle(.headline).accessibilityAddTraits(.isHeader)
                    TextField(
                        "", text: $title,
                        prompt: Text("Jeux Nintendo, Mes RPG…").foregroundStyle(Color.textSecondary)
                    )
                    .textStyle(.body)
                    .padding(.horizontal, 14)
                    .frame(minHeight: 48)
                    .background(Color.surfaceRaised, in: .rect(cornerRadius: Radius.card))
                    .accessibilityLabel("Titre de la tier list")
                    .onChange(of: title) { title = String(title.prefix(TierList.maxTitleLength)) }
                }
                VStack(alignment: .leading, spacing: 10) {
                    Text("Jeux").textStyle(.headline).accessibilityAddTraits(.isHeader)
                    SearchField(prompt: "Filtrer par titre", text: $query)
                    if platforms.count > 1 {
                        ChipChoice(
                            options: [(nil, "Toutes")] + platforms.map { (Optional($0.platform.id), $0.platform.shortName) },
                            selection: $platformID
                        )
                    }
                    selectAllRow
                    grid
                }
            }
            .padding(Spacing.gutter)
            .padding(.top, 12)
        }
        .scrollDismissesKeyboard(.interactively)
        .flatScroll()
        .safeAreaInset(edge: .bottom) {
            Button(action: done) {
                Text(existing == nil
                     ? "Créer avec \(counted(selected.count, "jeu", "jeux"))"
                     : "Valider · \(counted(selected.count, "jeu", "jeux"))")
            }
            .buttonStyle(FilledButtonStyle(tint: .review))
            .disabled(trimmedTitle.isEmpty || (existing == nil && selected.isEmpty))
            .padding(.horizontal, Spacing.gutter)
            .padding(.vertical, 12)
            .background(Color.background)
        }
        .presentationBackground(Color.background)
        .presentationDragIndicator(.visible)
    }

    private var selectAllRow: some View {
        let ids = Set(visible.map(\.id))
        let allChosen = !ids.isEmpty && ids.isSubset(of: selected)
        return HStack {
            Text("\(counted(selected.count, "jeu choisi", "jeux choisis"))")
                .textStyle(.caption, color: .textSecondary)
            Spacer()
            Button(allChosen ? "Tout décocher" : "Tout cocher") {
                if allChosen { selected.subtract(ids) } else { selected.formUnion(ids) }
            }
            .buttonStyle(LinkButtonStyle())
            .disabled(ids.isEmpty)
        }
    }

    private var grid: some View {
        LazyVGrid(columns: [GridItem(.adaptive(minimum: 92), spacing: 12)], alignment: .leading, spacing: 14) {
            ForEach(visible, id: \.id) { game in
                let isOn = selected.contains(game.id)
                Button {
                    if isOn { selected.remove(game.id) } else { selected.insert(game.id) }
                } label: {
                    VStack(alignment: .leading, spacing: 6) {
                        Cover(imageID: game.coverImageId, title: game.name)
                            .opacity(isOn ? 1 : 0.45)
                            .overlay {
                                RoundedRectangle(cornerRadius: Radius.cover)
                                    .strokeBorder(isOn ? Color.review : .clear, lineWidth: 3)
                            }
                            .overlay(alignment: .topTrailing) {
                                Image(systemName: isOn ? "checkmark.circle.fill" : "circle")
                                    .font(.system(size: 22, weight: .semibold))
                                    .foregroundStyle(isOn ? Color.review : .white, isOn ? Color.onAccent : .clear)
                                    .symbolRenderingMode(.palette)
                                    .shadow(radius: 2)
                                    .padding(5)
                            }
                        Text(game.name)
                            .textStyle(.caption, color: isOn ? .textPrimary : .textSecondary)
                            .lineLimit(2, reservesSpace: true)
                    }
                    .contentShape(.rect)
                }
                .buttonStyle(.plain)
                .accessibilityLabel(game.name)
                .accessibilityAddTraits(isOn ? .isSelected : [])
            }
        }
        .overlay {
            if visible.isEmpty {
                Text("Aucun jeu ne correspond.").textStyle(.body, color: .textSecondary).padding(24)
            }
        }
    }

    private func done() {
        let chosen = library.ownedGames.filter { selected.contains($0.id) }
        var list = existing ?? TierList(title: trimmedTitle)
        list.title = trimmedTitle
        list.select(chosen)
        onDone(list)
        dismiss()
    }
}
