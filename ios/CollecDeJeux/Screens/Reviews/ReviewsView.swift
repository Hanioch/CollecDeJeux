import SwiftUI

/// Mes notes (le Top rangé à la main, puis tous les jeux notés) et mes tier lists.
struct ReviewsView: View {
    private enum Mode: String, CaseIterable {
        case notes = "Notes", tierLists = "Tier lists"
    }

    let api: APIClient
    @Environment(Library.self) private var library
    @SceneStorage("reviewsMode") private var mode = Mode.notes
    @State private var editsTop = false
    @State private var openedTierList: TierListRoute?
    @State private var picksGame = false
    /// Jeu choisi dans la liste : sa fiche de note s'ouvre une fois la liste fermée.
    @State private var pickedGame: Game?
    @State private var ratedGame: Game?

    var body: some View {
        Screen("Mes avis", action: AnyView(addButton)) {
            SegmentedChoice(options: Mode.allCases.map { ($0, $0.rawValue) }, selection: $mode)
        } content: {
            switch mode {
            case .notes: content
            case .tierLists: TierListsSection(opened: $openedTierList)
            }
        }
        .task { if !library.hasLoaded { await library.load() } }
        .gameDestinations(api: api)
        .navigationDestination(for: TierListRoute.self) { TierListView(id: $0.id) }
        .navigationDestination(item: $openedTierList) { TierListView(id: $0.id) }
        .sheet(isPresented: $editsTop) { TopEditor(top: library.top) }
        .sheet(isPresented: $picksGame, onDismiss: {
            ratedGame = pickedGame
            pickedGame = nil
        }) {
            ReviewGamePicker { pickedGame = $0 }
        }
        .sheet(item: $ratedGame) { game in
            ReviewForm(game: game, existing: library.review(of: game))
        }
    }

    private var addButton: some View {
        Button { picksGame = true } label: {
            Image(systemName: "plus")
                .font(.system(size: 22, weight: .medium))
                .foregroundStyle(Color.review)
                .frame(width: Spacing.touchTarget, height: Spacing.touchTarget)
                .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Nouvel avis")
    }

    @ViewBuilder private var content: some View {
        if library.reviews.isEmpty {
            ScrollView {
                if let error = library.loadError {
                    LoadFailure(message: error) { Task { await library.load() } }
                } else if !library.hasLoaded {
                    ProgressView().tint(.textSecondary).frame(maxWidth: .infinity).padding(24)
                } else {
                    EmptyState(
                        icon: "star",
                        title: "Aucun avis pour l'instant",
                        message: "Touche + pour noter un jeu de ta collection."
                    )
                }
            }
        } else {
            ScrollView {
                VStack(alignment: .leading, spacing: 28) {
                    topSection
                    rankingSection
                }
                .padding(.horizontal, Spacing.gutter)
                .padding(.bottom, Spacing.gutter)
            }
        }
    }

    private var topSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .firstTextBaseline) {
                Text("Mon Top").textStyle(.title).accessibilityAddTraits(.isHeader)
                Spacer()
                Button(library.top.isEmpty ? "Composer" : "Modifier") { editsTop = true }
                    .buttonStyle(LinkButtonStyle())
                    .accessibilityLabel(library.top.isEmpty ? "Composer mon Top" : "Modifier mon Top")
            }
            if library.top.isEmpty {
                Text("Range tes \(Review.topSize) jeux préférés dans l'ordre que tu veux.")
                    .textStyle(.body, color: .textSecondary)
            } else {
                ForEach(library.top) { review in
                    row(review, position: review.topRank ?? 0, isLast: review.id == library.top.last?.id)
                }
            }
        }
    }

    private var rankingSection: some View {
        let ranked = library.reviews.sorted(by: Review.byScore)
        let positions = Self.positions(ranked)
        return VStack(alignment: .leading, spacing: 8) {
            Text("Classement par note").textStyle(.title).accessibilityAddTraits(.isHeader)
            ForEach(Array(ranked.enumerated()), id: \.element.id) { index, review in
                row(review, position: positions[index], isLast: index == ranked.count - 1)
            }
        }
    }

    /// Deux jeux à égalité partagent la même place : 1, 2, 2, 4.
    static func positions(_ ranked: [Review]) -> [Int] {
        var result: [Int] = []
        for (index, review) in ranked.enumerated() {
            result.append(index > 0 && ranked[index - 1].score == review.score ? result[index - 1] : index + 1)
        }
        return result
    }

    private func row(_ review: Review, position: Int, isLast: Bool) -> some View {
        NavigationLink(value: review.game) {
            HStack(spacing: 14) {
                Text("\(position)")
                    .font(.custom("Manrope-ExtraBold", size: 22, relativeTo: .title2))
                    .foregroundStyle(position <= 3 ? Color.review : .textSecondary)
                    .frame(minWidth: 30)
                Cover(imageID: review.game.coverImageId, title: review.game.name)
                    .frame(width: 48)
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 4) {
                    Text(review.game.name).textStyle(.headline).lineLimit(2)
                    if !review.text.isEmpty {
                        Text(review.text).textStyle(.caption, color: .textSecondary).lineLimit(2)
                    }
                }
                Spacer(minLength: 8)
                ScoreBadge(score: review.score)
            }
            .padding(.vertical, 10)
            .overlay(alignment: .bottom) {
                if !isLast { Rectangle().fill(Color.separatorLine).frame(height: 1) }
            }
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(position), \(review.game.name), \(review.score) sur \(Review.maxScore)")
    }
}

/// Composer le Top : glisser pour ranger, toucher un jeu noté pour l'ajouter.
private struct TopEditor: View {
    @Environment(Library.self) private var library
    @Environment(\.dismiss) private var dismiss
    @State private var top: [Review]

    init(top: [Review]) {
        _top = State(initialValue: top)
    }

    private var others: [Review] {
        library.reviews.filter { review in !top.contains { $0.id == review.id } }.sorted(by: Review.byScore)
    }

    private var isFull: Bool { top.count >= Review.topSize }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack {
                Text("Mon Top").textStyle(.title).accessibilityAddTraits(.isHeader)
                Spacer()
                Button("Terminé", action: save).buttonStyle(LinkButtonStyle())
            }
            .padding(.horizontal, Spacing.gutter)
            .padding(.top, 20)
            List {
                Section {
                    if top.isEmpty {
                        Text("Ajoute des jeux depuis la liste ci-dessous.")
                            .textStyle(.body, color: .textSecondary)
                            .listRowBackground(Color.surface)
                            .moveDisabled(true)
                            .deleteDisabled(true)
                    }
                    ForEach(Array(top.enumerated()), id: \.element.id) { index, review in
                        line(review, leading: "\(index + 1)")
                            .moveDisabled(false)
                            .deleteDisabled(false)
                    }
                    .onMove { top.move(fromOffsets: $0, toOffset: $1) }
                    .onDelete { top.remove(atOffsets: $0) }
                } header: {
                    sectionTitle("Dans l'ordre · \(top.count)/\(Review.topSize)")
                }
                Section {
                    ForEach(others) { review in
                        Button {
                            if !isFull { withAnimation { top.append(review) } }
                        } label: {
                            HStack {
                                Image(systemName: "plus.circle.fill")
                                    .foregroundStyle(isFull ? Color.textSecondary : .review)
                                    .accessibilityHidden(true)
                                line(review, leading: nil)
                            }
                        }
                        .buttonStyle(.plain)
                        .disabled(isFull)
                        .moveDisabled(true)
                        .deleteDisabled(true)
                        .listRowBackground(Color.surface)
                        // Identité distincte de la ligne du Top : sinon le jeu ajouté garde ces réglages.
                        .id("ajout-\(review.id)")
                        .accessibilityLabel("Ajouter \(review.game.name) au Top")
                    }
                } header: {
                    sectionTitle(isFull ? "Ton Top est complet" : "Ajouter au Top")
                }
            }
            .listStyle(.insetGrouped)
            .scrollContentBackground(.hidden)
            .environment(\.editMode, .constant(.active))
        }
        .background(Color.background)
        .presentationBackground(Color.background)
        .presentationDragIndicator(.visible)
    }

    private func sectionTitle(_ title: String) -> some View {
        Text(title).textStyle(.caption, color: .textSecondary).textCase(nil)
    }

    private func line(_ review: Review, leading: String?) -> some View {
        HStack(spacing: 12) {
            if let leading {
                Text(leading)
                    .font(.custom("Manrope-ExtraBold", size: 18, relativeTo: .headline))
                    .foregroundStyle(Color.review)
                    .frame(minWidth: 24)
            }
            Cover(imageID: review.game.coverImageId, title: review.game.name)
                .frame(width: 36)
                .accessibilityHidden(true)
            Text(review.game.name).textStyle(.headline).lineLimit(2)
            Spacer(minLength: 8)
            ScoreBadge(score: review.score)
        }
        .listRowBackground(Color.surface)
    }

    private func save() {
        let ordered = top
        Task { await library.setTop(ordered) }
        dismiss()
    }
}
