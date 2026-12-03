import SwiftUI

/// Studios et consoles suivis, avec le choix des consoles.
struct FollowsView: View {
    let api: APIClient
    @Environment(Follows.self) private var follows
    @State private var platforms: [Platform] = []
    @State private var error: String?
    @State private var text = ""

    var body: some View {
        Screen("Suivis", isPushed: true) {
            SearchField(prompt: "Nom d'une console", text: $text)
        } content: {
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 0) {
                    if follows.hasLoaded, !platforms.isEmpty {
                        content
                    } else if let error = error ?? follows.loadError {
                        LoadFailure(message: error) { Task { await load() } }
                    } else {
                        ProgressView().tint(.textSecondary).frame(maxWidth: .infinity).padding(48)
                    }
                }
                .padding(.horizontal, Spacing.gutter)
                .padding(.bottom, 24)
            }
            .scrollDismissesKeyboard(.immediately)
        }
        .task { await load() }
    }

    private func load() async {
        error = nil
        if !follows.hasLoaded { await follows.load() }
        guard platforms.isEmpty else { return }
        do {
            platforms = try await api.get("platforms")
        } catch {
            if !(error is CancellationError) { self.error = error.localizedDescription }
        }
    }

    @ViewBuilder private var content: some View {
        let query = text.trimmingCharacters(in: .whitespacesAndNewlines)
        if query.isEmpty {
            if !follows.companies.isEmpty {
                header("Studios")
                ForEach(follows.companies.sorted { $0.name < $1.name }) { company in
                    row(company.name, isOn: true) { await follows.toggle(company) }
                }
            }
            header("Consoles actuelles")
            ForEach(Platform.current.compactMap { id in platforms.first { $0.id == id } }, content: platformRow)
            header("Autres consoles")
            ForEach(sorted(platforms.filter { !Platform.current.contains($0.id) }), content: platformRow)
        } else {
            let found = platforms.filter {
                $0.name.localizedStandardContains(query) || $0.abbreviation.localizedStandardContains(query)
            }
            if found.isEmpty {
                EmptyState(icon: "magnifyingglass", title: "Aucune console trouvée", message: "Essaie un autre nom.")
            }
            ForEach(sorted(found), content: platformRow)
        }
    }

    private func sorted(_ list: [Platform]) -> [Platform] {
        list.sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
    }

    private func header(_ title: String) -> some View {
        Text(title).textStyle(.title).padding(.top, 20).padding(.bottom, 4).accessibilityAddTraits(.isHeader)
    }

    private func platformRow(_ platform: Platform) -> some View {
        row(platform.name, isOn: follows.isFollowing(platform)) { await follows.toggle(platform) }
    }

    private func row(_ name: String, isOn: Bool, toggle: @escaping () async -> Void) -> some View {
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
