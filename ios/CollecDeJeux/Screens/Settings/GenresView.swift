import SwiftUI

/// Pastilles de genres, plusieurs choix possibles.
struct GenrePicker: View {
    let api: APIClient
    @Binding var selection: Set<Int>
    @State private var genres: [Tag] = []
    @Environment(OfflineStore.self) private var store
    @State private var error: String?

    var body: some View {
        Group {
            if !genres.isEmpty {
                FlowLayout {
                    ForEach(genres) { genre in
                        ChipToggle(label: genre.name, isOn: Binding {
                            selection.contains(genre.id)
                        } set: {
                            if $0 { selection.insert(genre.id) } else { selection.remove(genre.id) }
                        })
                    }
                }
            } else if let error {
                LoadFailure(message: error) { Task { await load() } }
            } else {
                ProgressView().tint(.textSecondary).frame(maxWidth: .infinity).padding(48)
            }
        }
        .task { await load() }
    }

    private func load() async {
        guard genres.isEmpty else { return }
        error = nil
        do {
            genres = try await store.get("genres", from: api)
        } catch {
            if !(error is CancellationError) { self.error = error.localizedDescription }
        }
    }
}

/// Genres favoris, depuis les Nouveautés ou les réglages.
struct GenresView: View {
    let api: APIClient
    @Environment(Profile.self) private var profile
    @Environment(\.dismiss) private var dismiss
    /// Nil tant que rien n'a été touché : le profil peut encore arriver.
    @State private var draft: Set<Int>?
    @State private var isSaving = false
    @State private var error: String?

    var body: some View {
        Screen("Genres favoris", isPushed: true) {
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    Text("Les Nouveautés montrent les sorties de ces genres. Sans choix, elles les montrent tous.")
                        .textStyle(.body, color: .textSecondary)
                    if profile.hasLoaded {
                        GenrePicker(api: api, selection: Binding { draft ?? profile.genreIDs } set: { draft = $0 })
                        Button("Enregistrer", action: save)
                            .buttonStyle(FilledButtonStyle())
                            .disabled(isSaving || draft == nil || draft == profile.genreIDs)
                        if let error { Text(error).textStyle(.body, color: .wish) }
                    } else if let error = profile.loadError {
                        LoadFailure(message: error) { Task { await profile.load() } }
                    } else {
                        ProgressView().tint(.textSecondary).frame(maxWidth: .infinity).padding(48)
                    }
                }
                .padding(.horizontal, Spacing.gutter)
                .padding(.bottom, 24)
            }
        }
        .task { if !profile.hasLoaded { await profile.load() } }
    }

    private func save() {
        guard let draft else { return }
        isSaving = true
        error = nil
        Task {
            do {
                try await profile.saveGenres(draft)
                dismiss()
            } catch {
                self.error = error.localizedDescription
            }
            isSaving = false
        }
    }
}
