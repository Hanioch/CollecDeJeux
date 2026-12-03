import SwiftUI

/// La boîte du jeu devant soi : un doigt la tourne, un toucher l'ouvre.
struct BoxView: View {
    let entry: Shelf.Entry
    let api: APIClient

    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(OfflineStore.self) private var store
    @State private var model: BoxModel
    @State private var faces: BoxFaces
    @State private var synopsis = Synopsis()
    @State private var pose = BoxPose(yaw: -80, size: 0.4)
    @State private var isShown = false
    @State private var drag = CGSize.zero

    private var isOpen: Bool { pose.opening > 0 }

    init(entry: Shelf.Entry, copy: CollectionItem?, api: APIClient) {
        self.entry = entry
        self.api = api
        _model = State(initialValue: BoxModel(style: .of(entry.platform)))
        _faces = State(initialValue: BoxFaces(game: entry.game, platform: entry.platform, copy: copy))
    }

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Spacer()
                Button(action: close) {
                    Image(systemName: "xmark")
                        .font(.system(size: 18, weight: .semibold))
                        .foregroundStyle(Color.textPrimary)
                        .frame(width: Spacing.touchTarget, height: Spacing.touchTarget)
                        .contentShape(.rect)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Fermer")
            }
            BoxScene(model: model, pose: pose)
                .contentShape(.rect)
                .onTapGesture(perform: toggle)
                .gesture(rotation)
                .accessibilityElement()
                .accessibilityLabel("Boîte de \(entry.game.name), \(entry.platform.name)")
                .accessibilityValue(isOpen ? "Ouverte" : "Fermée")
            Button(isOpen ? "Fermer la boîte" : "Ouvrir la boîte", action: toggle)
                .buttonStyle(FilledButtonStyle())
        }
        .padding(.horizontal, Spacing.gutter)
        .padding(.bottom, 12)
        .background(Color.background, ignoresSafeAreaEdges: .all)
        .opacity(isShown ? 1 : 0)
        .onAppear {
            model.print(faces)
            withAnimation(reduceMotion ? nil : .spring(duration: 0.6, bounce: 0.15)) {
                isShown = true
                pose = BoxPose()
            }
        }
        .task { await loadCover() }
        .task {
            let path = "games/\(entry.game.id)"
            faces.detail = store.answer(path)
            if faces.detail == nil { faces.detail = try? await store.get(path, from: api) }
            model.print(faces)
        }
        .translating($synopsis, gameID: entry.game.id, source: faces.detail?.summaryEn ?? "")
        .onChange(of: synopsis.text) { _, text in
            faces.synopsis = text
            model.print(faces)
        }
    }

    private var rotation: some Gesture {
        DragGesture(minimumDistance: 4)
            .onChanged { value in
                turn(x: value.translation.width - drag.width, y: value.translation.height - drag.height)
                drag = value.translation
            }
            .onEnded { value in
                // L'élan du doigt, limité à un demi-tour.
                let rest = value.predictedEndTranslation.width - value.translation.width
                drag = .zero
                withAnimation(reduceMotion ? nil : .easeOut(duration: 0.6)) {
                    turn(x: min(max(rest, -300), 300), y: 0)
                }
            }
    }

    private func turn(x: Double, y: Double) {
        pose.yaw += x * 0.6
        pose.pitch = min(max(pose.pitch + y * 0.4, -70), 70)
    }

    /// Ouvrir ou fermer ramène la boîte de face, par le plus court chemin.
    private func toggle() {
        let turns = (pose.yaw / 360).rounded() * 360
        withAnimation(reduceMotion ? nil : .spring(duration: 0.8, bounce: 0.1)) {
            pose = isOpen ? BoxPose(yaw: turns - 28) : BoxPose(yaw: turns, pitch: 14, opening: 1)
        }
    }

    private func close() {
        withAnimation(reduceMotion ? nil : .easeIn(duration: 0.2)) {
            isShown = false
            pose.size = 0.4
        } completion: {
            dismiss()
        }
    }

    /// L'image de la grille, déjà en mémoire, puis une plus nette.
    private func loadCover() async {
        for size in ["cover_big_2x", "1080p"] {
            guard let url = Cover.url(entry.game.coverImageId, size: size),
                  let (data, _) = try? await URLSession.shared.data(from: url),
                  let image = UIImage(data: data) else { continue }
            faces.cover = image
            model.print(faces)
        }
    }
}
