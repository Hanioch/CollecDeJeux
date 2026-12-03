import SwiftUI

struct PlanningView: View {
    let api: APIClient

    @Environment(Follows.self) private var follows
    @Environment(OfflineStore.self) private var store
    @State private var planning: Planning?
    @State private var error: String?
    @State private var filter: PlanningEntry.Reason?
    @State private var showsFilter = false
    @State private var showsUndated = false

    var body: some View {
        let reasons = planning?.reasons ?? []
        // Un studio qu'on ne suit plus emporte son filtre.
        let active = filter.flatMap { reasons.contains($0) ? $0 : nil }
        let shown = planning?.filtered(by: active)
        ScrollViewReader { reader in
            screen(shown, reasons: reasons, active: active) {
                showsUndated = true
                // La section existe déjà repliée : on peut y aller tout de suite.
                withAnimation { reader.scrollTo(Self.undatedID, anchor: .top) }
            }
        }
        .task(id: follows.revision) { await load() }
        .gameDestinations(api: api)
        .sheet(isPresented: $showsFilter) {
            ReasonFilter(reasons: reasons, selection: $filter)
        }
    }

    private static let undatedID = "undated"

    private func screen(
        _ shown: Planning?, reasons: [PlanningEntry.Reason], active: PlanningEntry.Reason?, showUndated: @escaping () -> Void
    ) -> some View {
        Screen("Planning") {
            FlowLayout(spacing: 20) {
                NavigationLink(value: AppRoute.follows) {
                    Label("Suivis", systemImage: "bookmark")
                }
                if reasons.count > 1 {
                    Button { showsFilter = true } label: {
                        Label(active?.name ?? "Filtrer", systemImage: "line.3.horizontal.decrease")
                    }
                    .accessibilityLabel(active.map { "Filtrer : \($0.name)" } ?? "Filtrer")
                }
                if let shown, !shown.dated.isEmpty, !shown.toConfirm.isEmpty {
                    Button("À confirmer", action: showUndated)
                }
            }
            .buttonStyle(LinkButtonStyle())
        } content: {
            ScrollView {
                if let shown {
                    list(shown)
                } else if let error {
                    LoadFailure(message: error) { Task { await load() } }
                } else {
                    ProgressView().tint(.textSecondary).frame(maxWidth: .infinity).padding(48)
                }
            }
            .refreshable { await load() }
        }
    }

    private func load() async {
        error = nil
        do {
            if planning == nil { planning = store.answer("planning") }
            planning = try await store.get("planning", from: api)
        } catch {
            if !(error is CancellationError), planning == nil { self.error = error.localizedDescription }
        }
    }

    @ViewBuilder private func list(_ planning: Planning) -> some View {
        let days = planning.days
        if days.isEmpty, planning.toConfirm.isEmpty {
            if follows.hasLoaded, !follows.isEmpty {
                EmptyState(icon: "calendar", title: "Rien de prévu", message: "Aucune sortie annoncée pour tes studios et consoles suivis.")
            } else {
                EmptyState(icon: "calendar", title: "Rien de prévu", message: "Suis un studio ou une console pour voir ses sorties à venir.")
                NavigationLink("Choisir des consoles", value: AppRoute.follows).buttonStyle(LinkButtonStyle())
            }
        } else {
            LazyVStack(alignment: .leading, spacing: 16) {
                ForEach(days) { group in
                    if let month = group.month {
                        Text(month.prefix(1).uppercased() + month.dropFirst())
                            .textStyle(.title)
                            .padding(.top, group.id == days.first?.id ? 0 : 16)
                            .accessibilityAddTraits(.isHeader)
                    }
                    Text(group.day.weekdayLabel)
                        .textStyle(.headline, color: .textSecondary)
                        .accessibilityAddTraits(.isHeader)
                    ForEach(group.entries) { PlanningRow(entry: $0, showsDate: false) }
                }
                if !planning.toConfirm.isEmpty { undated(planning.toConfirm) }
            }
            .padding(.horizontal, Spacing.gutter)
            .padding(.bottom, 24)
        }
    }

    /// Repliée : elle compte souvent des centaines de jeux.
    @ViewBuilder private func undated(_ entries: [PlanningEntry]) -> some View {
        Button { showsUndated.toggle() } label: {
            HStack(alignment: .firstTextBaseline) {
                Text("Date à confirmer").textStyle(.title)
                Text(String(entries.count)).textStyle(.body, color: .textSecondary)
                Spacer()
                Image(systemName: showsUndated ? "chevron.up" : "chevron.down")
                    .foregroundStyle(Color.textSecondary)
                    .accessibilityHidden(true)
            }
            .frame(minHeight: 52)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .id(Self.undatedID)
        .accessibilityLabel("Date à confirmer, \(counted(entries.count, "jeu", "jeux"))")
        .accessibilityValue(showsUndated ? "Ouvert" : "Replié")
        .accessibilityAddTraits(.isHeader)
        if showsUndated {
            ForEach(entries) { PlanningRow(entry: $0, showsDate: true) }
        }
    }
}

private struct PlanningRow: View {
    let entry: PlanningEntry
    let showsDate: Bool

    var body: some View {
        NavigationLink(value: entry.game) {
            HStack(spacing: 14) {
                Cover(imageID: entry.game.coverImageId, title: entry.game.name)
                    .frame(width: 56)
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 4) {
                    Text(entry.game.name).textStyle(.headline)
                    if showsDate { Text(entry.dateLabel).textStyle(.caption) }
                    Text(entry.platforms.map(\.shortName).joined(separator: ", "))
                        .textStyle(.caption, color: .textSecondary)
                    ForEach(entry.reasonLabels, id: \.self) { Text($0).textStyle(.caption, color: .collection) }
                }
                .multilineTextAlignment(.leading)
                Spacer(minLength: 0)
            }
            .contentShape(.rect)
            .accessibilityElement(children: .combine)
        }
        .buttonStyle(.plain)
    }
}

private struct ReasonFilter: View {
    let reasons: [PlanningEntry.Reason]
    @Binding var selection: PlanningEntry.Reason?
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 24) {
                ChipChoice(options: [(nil, "Tout le planning")], selection: $selection)
                section("Studios", .company)
                section("Consoles", .platform)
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

    @ViewBuilder private func section(_ title: String, _ kind: PlanningEntry.Reason.Kind) -> some View {
        let options = reasons.filter { $0.type == kind }
        if !options.isEmpty {
            VStack(alignment: .leading, spacing: 10) {
                Text(title).textStyle(.headline).accessibilityAddTraits(.isHeader)
                ChipChoice(options: options.map { (Optional($0), $0.name) }, selection: $selection)
            }
        }
    }
}
