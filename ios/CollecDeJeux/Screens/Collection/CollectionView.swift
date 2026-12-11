import SwiftUI

struct CollectionView: View {
    let api: APIClient

    private enum Route: Hashable { case stats }

    @Environment(Library.self) private var library
    @Environment(\.dynamicTypeSize) private var typeSize
    @State private var section = Shelf.Section.all
    @State private var platformID: Int?
    @AppStorage("collectionSort") private var sort = Shelf.Sort.added
    @State private var showsFilters = false
    @State private var opened: GameBox?
    @AppStorage("collectionSpines") private var showsSpines = false
    /// La tranche sortie de l'étagère pendant que sa boîte est ouverte.
    @State private var pulled: UUID?

    private var shelf: Shelf {
        var shelf = Shelf(items: library.items, wishes: library.wishes)
        shelf.scores = Dictionary(library.reviews.map { ($0.game.id, $0.score) }, uniquingKeysWith: max)
        // Le dernier jeu de la console filtrée a pu partir : le filtre tombe avec lui.
        if shelf.platforms.contains(where: { $0.id == platformID }) { shelf.platformID = platformID }
        return shelf
    }

    var body: some View {
        let shelf = shelf
        Screen("Collection", action: library.hasLoaded ? AnyView(wishButton(shelf)) : nil) {
            if library.hasLoaded { tabs(shelf) }
        } content: {
            ScrollView {
                if library.hasLoaded {
                    LazyVStack(spacing: 20) {
                        summary(shelf)
                        content(shelf)
                    }
                    .padding(.bottom, 24)
                } else if let error = library.loadError {
                    LoadFailure(message: error) { Task { await library.load() } }
                } else {
                    ProgressView().tint(.textSecondary).frame(maxWidth: .infinity).padding(48)
                }
            }
            .refreshable { await library.load() }
        }
        .task { if !library.hasLoaded { await library.load() } }
        .gameDestinations(api: api)
        .navigationDestination(for: Route.self) { _ in StatsView(api: api) }
        .showsBox($opened, api: api)
        .onChange(of: opened) { _, box in if box == nil { pulled = nil } }
        .sheet(isPresented: $showsFilters) {
            ShelfOptions(platforms: shelf.platforms, platformID: $platformID, sort: $sort)
        }
    }

    /// Les quatre statuts. Les envies, qui ne sont pas des jeux possédés, ont leur cœur dans l'en-tête.
    /// En très grand texte, la rangée défile.
    @ViewBuilder private func tabs(_ shelf: Shelf) -> some View {
        if typeSize.isAccessibilitySize {
            ScrollView(.horizontal) {
                HStack(spacing: 8) {
                    ForEach(Self.statuses) { tab($0, count: shelf.count($0)) }
                }
                .padding(.horizontal, Spacing.gutter)
            }
            .scrollIndicators(.hidden)
            .flatScroll()
            .padding(.horizontal, -Spacing.gutter)
        } else {
            HStack(spacing: 6) {
                ForEach(Self.statuses) { tab($0, count: shelf.count($0)).frame(maxWidth: .infinity) }
            }
        }
    }

    private func tab(_ tab: Shelf.Section, count: Int) -> some View {
        let isSelected = tab == section
        return Button { section = tab } label: {
            VStack(spacing: 1) {
                Text(String(count)).textStyle(.headline, color: isSelected ? .onAccent : .textPrimary)
                Text(tab.title).textStyle(.caption, color: isSelected ? .onAccent : .textSecondary)
            }
            .lineLimit(1)
            .minimumScaleFactor(0.7)
            .padding(.horizontal, typeSize.isAccessibilitySize ? 14 : 4)
            .padding(.vertical, 6)
            .frame(maxWidth: typeSize.isAccessibilitySize ? nil : .infinity, minHeight: 52)
            .background(isSelected ? Color.collection : .surfaceRaised, in: .rect(cornerRadius: Radius.card))
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityLabel("\(tab.title), \(count)")
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }

    private static let statuses = Shelf.Section.allCases.filter { $0 != .wishes }

    /// Cœur de l'en-tête : ouvre les envies, et revient à toute la collection au second appui.
    /// Une pastille donne leur nombre, « 9+ » au-delà de neuf.
    private func wishButton(_ shelf: Shelf) -> some View {
        let isOn = section == .wishes
        let count = shelf.count(.wishes)
        return Button { section = isOn ? .all : .wishes } label: {
            Image(systemName: isOn ? "heart.fill" : "heart")
                .font(.system(size: 21, weight: .medium))
                .foregroundStyle(Color.wish)
                .overlay(alignment: .topTrailing) {
                    if count > 0 {
                        Text(count > 9 ? "9+" : String(count))
                            .font(.custom("Manrope-ExtraBold", size: 11, relativeTo: .caption2))
                            .monospacedDigit()
                            .foregroundStyle(Color.onAccent)
                            .padding(.horizontal, 4)
                            .frame(minWidth: 17, minHeight: 17)
                            .background(Color.wish, in: .capsule)
                            .overlay { Capsule().strokeBorder(Color.background, lineWidth: 2) }
                            .fixedSize()
                            .offset(x: 9, y: -7)
                    }
                }
                .frame(width: Spacing.touchTarget, height: Spacing.touchTarget)
                .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(count == 0 ? "Envies, aucune" : "Envies, \(count)")
        .accessibilityAddTraits(isOn ? .isSelected : [])
    }

    private func summary(_ shelf: Shelf) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(alignment: .firstTextBaseline) {
                Text(counted(library.items.count, "jeu", "jeux")).textStyle(.title)
                Spacer()
                layoutPicker
            }
            Text("\(shelf.donePercent) % finis, \(counted(library.wishes.count, "envie", "envies"))")
                .textStyle(.body, color: .textSecondary)
            FlowLayout(spacing: 20) {
                NavigationLink(value: Route.stats) { link("Statistiques", icon: "chart.bar") }

                if !shelf.platforms.isEmpty {
                    Button { showsFilters = true } label: {
                        link(optionsLabel(shelf), icon: "line.3.horizontal.decrease")
                    }
                    .accessibilityLabel("Filtrer et trier : \(optionsLabel(shelf))")
                }
            }
            .buttonStyle(.plain)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, Spacing.gutter)
    }

    /// Jaquettes ou tranches sur l'étagère.
    private var layoutPicker: some View {
        HStack(spacing: 2) {
            ForEach([false, true], id: \.self) { spines in
                let isOn = showsSpines == spines
                Button { withAnimation(.snappy) { showsSpines = spines } } label: {
                    Image(systemName: spines ? "books.vertical" : "square.grid.3x3")
                        .font(.system(size: 16, weight: .semibold))
                        .foregroundStyle(isOn ? Color.onAccent : .textSecondary)
                        .frame(width: 44, height: 36)
                        .background(isOn ? Color.collection : .clear, in: .rect(cornerRadius: Radius.card - 3))
                        .contentShape(.rect)
                }
                .buttonStyle(.plain)
                .accessibilityLabel(spines ? "Étagère" : "Jaquettes")
                .accessibilityAddTraits(isOn ? .isSelected : [])
            }
        }
        .padding(3)
        .background(Color.surfaceRaised, in: .rect(cornerRadius: Radius.card))
        .alignmentGuide(.firstTextBaseline) { $0[VerticalAlignment.center] + 8 }
    }

    private func link(_ text: String, icon: String) -> some View {
        HStack(spacing: 8) {
            Image(systemName: icon).accessibilityHidden(true)
            Text(text)
        }
        .textStyle(.headline, color: .collection)
        .frame(minHeight: Spacing.touchTarget)
        .contentShape(.rect)
    }

    private func optionsLabel(_ shelf: Shelf) -> String {
        let platform = shelf.platforms.first { $0.id == shelf.platformID }
        return platform.map { "\($0.shortName), \(sort.label.lowercased())" } ?? sort.label
    }

    @ViewBuilder private func content(_ shelf: Shelf) -> some View {
        let entries = shelf.entries(section, sort: sort)
        if entries.isEmpty {
            empty(shelf)
        } else if showsSpines {
            SpineShelf(entries: entries, pulled: pulled) { entry in
                pulled = entry.id
                // La tranche sort d'abord de la rangée, puis la boîte s'ouvre.
                Task {
                    try? await Task.sleep(for: .milliseconds(320))
                    if pulled == entry.id { open(entry) }
                }
            }
        } else {
            ForEach(Array(stride(from: 0, to: entries.count, by: 3)), id: \.self) { start in
                ShelfRow(items: Array(entries[start..<min(start + 3, entries.count)])) { entry in
                    NavigationLink(value: entry.game) {
                        BoxCover(game: entry.game, platform: entry.platform)
                    }
                    .buttonStyle(HoldStyle { open(entry) })
                    .accessibilityElement(children: .ignore)
                    .accessibilityAddTraits(.isButton)
                    .accessibilityLabel([entry.game.name, entry.platform.name, entry.status?.label]
                        .compactMap(\.self).joined(separator: ", "))
                    .overlay(alignment: .topTrailing) {
                        BoxButton(title: entry.game.name) { open(entry) }
                            .padding(.top, BoxCover.bandHeight)
                    }
                } label: { entry in
                    // Le bandeau ne grandit pas avec le texte.
                    if typeSize.isAccessibilitySize {
                        Text(entry.platform.shortName)
                            .textStyle(.caption, color: .textSecondary)
                            .lineLimit(1)
                            .minimumScaleFactor(0.7)
                            .accessibilityHidden(true)
                    }
                }
            }
        }
    }

    private func open(_ entry: Shelf.Entry) {
        let copy = library.items.first { $0.id == entry.id }
        opened = GameBox(game: entry.game, platform: entry.platform, copy: copy, isWished: copy == nil)
    }

    @ViewBuilder private func empty(_ shelf: Shelf) -> some View {
        if let platform = shelf.platforms.first(where: { $0.id == shelf.platformID }) {
            VStack(spacing: 0) {
                EmptyState(icon: "books.vertical", title: "Rien sur \(platform.shortName)", message: "Aucun jeu de cette liste n'est sur cette console.")
                Button("Toutes les consoles") { platformID = nil }
                    .font(TextStyle.button.font)
                    .foregroundStyle(Color.collection)
                    .frame(minHeight: Spacing.touchTarget)
            }
        } else if section == .wishes {
            EmptyState(icon: "heart", title: "Aucune envie", message: "Appuie sur Envie depuis la fiche d'un jeu.")
        } else if library.items.isEmpty {
            EmptyState(icon: "books.vertical", title: "Ta collection est vide", message: "Ajoute un jeu depuis la recherche.")
        } else {
            EmptyState(icon: "books.vertical", title: "Aucun jeu ici", message: "Change le statut d'un jeu depuis sa fiche.")
        }
    }
}

/// Toucher ouvre le lien, rester appuyé fait autre chose.
private struct HoldStyle: PrimitiveButtonStyle {
    let onHold: () -> Void

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .contentShape(.rect)
            .onTapGesture { configuration.trigger() }
            .onLongPressGesture(minimumDuration: 0.4, perform: onHold)
    }
}

private struct ShelfOptions: View {
    let platforms: [Platform]
    @Binding var platformID: Int?
    @Binding var sort: Shelf.Sort
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 24) {
                VStack(alignment: .leading, spacing: 10) {
                    Text("Trier par").textStyle(.headline).accessibilityAddTraits(.isHeader)
                    ChipChoice(options: Shelf.Sort.allCases.map { ($0, $0.label) }, selection: $sort)
                }
                VStack(alignment: .leading, spacing: 10) {
                    Text("Console").textStyle(.headline).accessibilityAddTraits(.isHeader)
                    ChipChoice(
                        options: [(nil, "Toutes")] + platforms.map { (Optional($0.id), $0.shortName) },
                        selection: $platformID
                    )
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
    }
}
