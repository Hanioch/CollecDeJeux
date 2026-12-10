import SwiftUI

/// La boîte du jeu devant soi : un doigt la tourne, un toucher l'ouvre.
struct BoxView: View {
    let api: APIClient

    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(OfflineStore.self) private var store
    @Environment(Library.self) private var library
    @State private var model: BoxModel
    @State private var faces: BoxFaces
    @State private var synopsis = Synopsis()
    @State private var pose = BoxPose(yaw: -80, size: 0.4)
    @State private var isShown = false
    @State private var drag = CGSize.zero
    @State private var isAdding = false

    private var box: GameBox { faces.box }
    private var isOpen: Bool { pose.opening > 0 }

    init(box: GameBox, api: APIClient) {
        self.api = api
        _model = State(initialValue: BoxModel(style: .of(box.platform)))
        _faces = State(initialValue: BoxFaces(box: box))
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
                .accessibilityLabel("Boîte de \(box.game.name), \(box.platform.name)")
                .accessibilityValue(isOpen ? "Ouverte" : "Fermée")
            if box.copy == nil {
                Button("Ajouter à ma collection") { isAdding = true }.buttonStyle(FilledButtonStyle())
                Button(toggleLabel, action: toggle).buttonStyle(LinkButtonStyle())
            } else if let copy = box.copy {
                SegmentedChoice(
                    options: GameStatus.allCases.map { ($0, $0.gameLabel) },
                    selection: Binding { copy.status } set: { setStatus($0, of: copy) }
                )
                .padding(4)
                .background(Color.surface, in: .rect(cornerRadius: Radius.card))
                .padding(.bottom, 10)
                Button(toggleLabel, action: toggle).buttonStyle(FilledButtonStyle())
            }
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
        .sheet(isPresented: $isAdding) {
            CopyForm(
                game: faces.detail?.game ?? box.game, editions: faces.detail?.editions ?? [],
                preferred: box.platform, onSave: added
            )
        }
        .task { await loadCover() }
        .task {
            let path = "games/\(box.game.id)"
            faces.detail = store.answer(path)
            if faces.detail == nil { faces.detail = try? await store.get(path, from: api) }
            model.print(faces)
        }
        .translating($synopsis, gameID: box.game.id, source: faces.detail?.summaryEn ?? "")
        .onChange(of: synopsis.text) { _, text in
            faces.synopsis = text
            model.print(faces)
        }
    }

    /// L'état change tout de suite sur la boîte (le livret l'affiche) et dans la collection.
    private func setStatus(_ status: GameStatus, of copy: CollectionItem) {
        guard status != copy.status else { return }
        var changed = copy
        changed.status = status
        faces.box.copy = changed
        model.print(faces)
        Task { await library.save(changed) }
    }

    private var toggleLabel: String { isOpen ? "Fermer la boîte" : "Ouvrir la boîte" }

    /// La boîte s'ouvre sur le disque ou la cartouche qui vient d'arriver.
    private func added(_ copy: CollectionItem) {
        // Une autre console a pu être choisie : la boîte change avec elle.
        model.style = .of(copy.platform)
        faces.box = GameBox(game: box.game, platform: copy.platform, copy: copy)
        model.print(faces)
        if !isOpen { toggle() }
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
            guard let url = Cover.url(box.game.coverImageId, size: size),
                  let (data, _) = try? await URLSession.shared.data(from: url),
                  let image = UIImage(data: data) else { continue }
            faces.cover = image
            model.print(faces)
        }
    }
}

extension View {
    /// Montre la boîte par-dessus l'écran. Elle gère sa propre apparition.
    func showsBox(_ box: Binding<GameBox?>, api: APIClient) -> some View {
        sensoryFeedback(.impact, trigger: box.wrappedValue) { $1 != nil }
            .fullScreenCover(item: box) { BoxView(box: $0, api: api).presentationBackground(.clear) }
            .transaction(value: box.wrappedValue) { $0.disablesAnimations = true }
    }
}
