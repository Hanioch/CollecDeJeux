import SwiftUI

/// Ajout ou modification d'un exemplaire.
struct CopyForm: View {
    let game: Game
    let editions: [String]
    let existing: CollectionItem?
    let onSave: (CollectionItem) -> Void

    @Environment(Library.self) private var library
    @Environment(\.dismiss) private var dismiss
    @State private var platform: Platform?
    @State private var format: GameFormat
    @State private var edition: String?
    @State private var customEdition: String
    @State private var status: GameStatus
    @State private var confirmsDeletion = false

    /// `preferred` : console déjà choisie à l'ouverture.
    init(
        game: Game, editions: [String], existing: CollectionItem? = nil, preferred: Platform? = nil,
        onSave: @escaping (CollectionItem) -> Void = { _ in }
    ) {
        self.game = game
        self.editions = editions.filter { $0 != CollectionItem.standardEdition }
        self.existing = existing
        self.onSave = onSave
        let chosen = game.platforms.first { $0.id == preferred?.id }
        _platform = State(
            initialValue: existing?.platform ?? chosen ?? (game.platforms.count == 1 ? game.platforms[0] : nil)
        )
        _format = State(initialValue: existing?.format ?? .physical)
        _status = State(initialValue: existing?.status ?? .todo)
        let edition = existing?.edition ?? CollectionItem.standardEdition
        let isListed = edition == CollectionItem.standardEdition || editions.contains(edition)
        // Nil : édition saisie à la main.
        _edition = State(initialValue: isListed ? edition : nil)
        _customEdition = State(initialValue: isListed ? "" : edition)
    }

    private var platforms: [Platform] {
        // IGDB peut retirer une plateforme : celle de l'exemplaire reste proposée.
        guard let used = existing?.platform, !game.platforms.contains(where: { $0.id == used.id }) else {
            return game.platforms
        }
        return game.platforms + [used]
    }

    private var editionName: String {
        edition ?? customEdition.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 24) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(existing == nil ? "Ajouter à ma collection" : "Modifier l'exemplaire")
                        .textStyle(.title)
                        .accessibilityAddTraits(.isHeader)
                    Text(game.name).textStyle(.body, color: .textSecondary)
                }
                section("Plateforme") {
                    if platforms.isEmpty {
                        Text("IGDB n'indique encore aucune plateforme pour ce jeu. Tu pourras l'ajouter plus tard.")
                            .textStyle(.body, color: .textSecondary)
                    } else {
                        ChipChoice(options: platforms.map { (Optional($0), $0.shortName) }, selection: $platform)
                    }
                }
                section("Format") {
                    SegmentedChoice(options: GameFormat.allCases.map { ($0, $0.label) }, selection: $format)
                }
                section("Édition") {
                    ChipChoice(
                        options: ([CollectionItem.standardEdition] + editions).map { (Optional($0), $0) } + [(nil, "Autre")],
                        selection: $edition
                    )
                    if edition == nil {
                        TextField("", text: $customEdition, prompt: Text("Collector, Steelbook…").foregroundStyle(Color.textSecondary))
                            .textStyle(.body)
                            .padding(.horizontal, 14)
                            .frame(minHeight: 48)
                            .background(Color.surfaceRaised, in: .rect(cornerRadius: Radius.card))
                            .accessibilityLabel("Nom de l'édition")
                            .onChange(of: customEdition) { customEdition = String(customEdition.prefix(255)) }
                    }
                }
                section("Statut") {
                    SegmentedChoice(options: GameStatus.allCases.map { ($0, $0.gameLabel) }, selection: $status)
                }
                Button(existing == nil ? "Ajouter" : "Enregistrer", action: save)
                    .buttonStyle(FilledButtonStyle())
                    .disabled(platform == nil || editionName.isEmpty)
                if existing != nil {
                    Button("Retirer de ma collection") { confirmsDeletion = true }
                        .font(TextStyle.button.font)
                        .foregroundStyle(Color.wish)
                        .frame(maxWidth: .infinity, minHeight: Spacing.touchTarget)
                }
            }
            .padding(Spacing.gutter)
            .padding(.top, 12)
        }
        .scrollDismissesKeyboard(.interactively)
        .flatScroll()
        .presentationBackground(Color.background)
        .presentationDragIndicator(.visible)
        .alert("Retirer cet exemplaire ?", isPresented: $confirmsDeletion) {
            Button("Retirer", role: .destructive, action: delete)
            Button("Annuler", role: .cancel) {}
        } message: {
            Text("Son statut et son édition seront perdus.")
        }
    }

    private func section(_ title: String, @ViewBuilder content: () -> some View) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(title).textStyle(.headline).accessibilityAddTraits(.isHeader)
            content()
        }
    }

    private func save() {
        guard let platform else { return }
        var item = existing ?? CollectionItem(game: game, platform: platform, format: format, status: status)
        item.platform = platform
        item.format = format
        item.edition = editionName
        item.status = status
        Task { await library.save(item) }
        onSave(item)
        dismiss()
    }

    private func delete() {
        guard let existing else { return }
        Task { await library.delete(existing) }
        dismiss()
    }
}

/// Plateformes sur lesquelles on veut le jeu.
struct WishForm: View {
    let game: Game
    @Environment(Library.self) private var library
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        let wished = Set(library.wishes(for: game).map(\.platform.id))
        let owned = Set(library.copies(of: game).map(\.platform.id))
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                Text("Sur quelle plateforme ?").textStyle(.title).accessibilityAddTraits(.isHeader)
                if game.platforms.isEmpty {
                    Text("IGDB n'indique encore aucune plateforme pour ce jeu. Tu pourras l'ajouter plus tard.")
                        .textStyle(.body, color: .textSecondary)
                }
                VStack(spacing: 0) {
                    ForEach(game.platforms) { platform in
                        let isWished = wished.contains(platform.id)
                        let isOwned = owned.contains(platform.id) && !isWished
                        Button { Task { await library.toggleWish(game, on: platform) } } label: {
                            HStack {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(platform.name).textStyle(.headline, color: isOwned ? .textSecondary : .textPrimary)
                                    if isOwned {
                                        Text("Déjà dans ta collection").textStyle(.caption, color: .textSecondary)
                                    }
                                }
                                Spacer()
                                Image(systemName: isWished ? "heart.fill" : "heart")
                                    .foregroundStyle(isOwned ? Color.textSecondary : .wish)
                                    .accessibilityHidden(true)
                            }
                            .padding(.vertical, 8)
                            .frame(minHeight: 52)
                            .contentShape(.rect)
                        }
                        .buttonStyle(.plain)
                        .disabled(isOwned)
                        .accessibilityAddTraits(isWished ? .isSelected : [])
                    }
                }
                Button("Terminé") { dismiss() }.buttonStyle(FilledButtonStyle(tint: .wish))
            }
            .padding(Spacing.gutter)
            .padding(.top, 12)
        }
        .flatScroll()
        .presentationBackground(Color.background)
        .presentationDetents([.medium, .large])
        .presentationDragIndicator(.visible)
    }
}
