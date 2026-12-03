import SwiftUI

/// Studios et consoles suivis, avec le choix des consoles.
struct FollowsView: View {
    let api: APIClient
    @Environment(Follows.self) private var follows
    @State private var text = ""

    var body: some View {
        Screen("Suivis", isPushed: true) {
            SearchField(prompt: "Nom d'une console", text: $text)
        } content: {
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 0) {
                    if text.isEmpty, !follows.companies.isEmpty {
                        ListHeader(title: "Studios")
                        ForEach(follows.companies.sorted { $0.name < $1.name }) { company in
                            CheckRow(name: company.name, isOn: true) { await follows.toggle(company) }
                        }
                    }
                    PlatformList(api: api, text: text)
                }
                .padding(.horizontal, Spacing.gutter)
                .padding(.bottom, 24)
            }
            .scrollDismissesKeyboard(.immediately)
        }
    }
}

/// Consoles à cocher. À placer dans une pile paresseuse.
struct PlatformList: View {
    let api: APIClient
    let text: String
    @Environment(Follows.self) private var follows
    @State private var platforms: [Platform] = []
    @Environment(OfflineStore.self) private var store
    @State private var error: String?

    var body: some View {
        if follows.hasLoaded, !platforms.isEmpty {
            content
        } else if let error = error ?? follows.loadError {
            LoadFailure(message: error) { Task { await load() } }
        } else {
            ProgressView().tint(.textSecondary).frame(maxWidth: .infinity).padding(48)
                .task { await load() }
        }
    }

    private func load() async {
        error = nil
        if !follows.hasLoaded { await follows.load() }
        guard platforms.isEmpty else { return }
        do {
            platforms = try await store.get("platforms", from: api)
        } catch {
            if !(error is CancellationError) { self.error = error.localizedDescription }
        }
    }

    @ViewBuilder private var content: some View {
        let query = text.trimmingCharacters(in: .whitespacesAndNewlines)
        if query.isEmpty {
            ListHeader(title: "Consoles actuelles")
            ForEach(Platform.current.compactMap { id in platforms.first { $0.id == id } }, content: row)
            ListHeader(title: "Autres consoles")
            ForEach(sorted(platforms.filter { !Platform.current.contains($0.id) }), content: row)
        } else {
            let found = platforms.filter {
                $0.name.localizedStandardContains(query) || $0.abbreviation.localizedStandardContains(query)
            }
            if found.isEmpty {
                EmptyState(icon: "magnifyingglass", title: "Aucune console trouvée", message: "Essaie un autre nom.")
            }
            ForEach(sorted(found), content: row)
        }
    }

    private func sorted(_ list: [Platform]) -> [Platform] {
        list.sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
    }

    private func row(_ platform: Platform) -> some View {
        CheckRow(name: platform.name, isOn: follows.isFollowing(platform)) { await follows.toggle(platform) }
    }
}

private struct ListHeader: View {
    let title: String

    var body: some View {
        Text(title).textStyle(.title).padding(.top, 20).padding(.bottom, 4).accessibilityAddTraits(.isHeader)
    }
}

private struct CheckRow: View {
    let name: String
    let isOn: Bool
    let toggle: () async -> Void

    var body: some View {
        Button { Task { await toggle() } } label: {
            HStack {
                Text(name).textStyle(.headline).multilineTextAlignment(.leading)
                Spacer()
                Image(systemName: isOn ? "checkmark.square.fill" : "square")
                    .font(.system(size: 22))
                    .foregroundStyle(isOn ? Color.collection : .textSecondary)
                    .accessibilityHidden(true)
            }
            .frame(minHeight: 52)
            .contentShape(.rect)
            .overlay(alignment: .bottom) { Rectangle().fill(Color.separatorLine).frame(height: 1) }
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isOn ? .isSelected : [])
    }
}
