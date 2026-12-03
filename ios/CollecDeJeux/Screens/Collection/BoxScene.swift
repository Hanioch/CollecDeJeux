import RealityKit
import SwiftUI

/// Angles et ouverture de la boîte, que SwiftUI anime.
struct BoxPose: Equatable, Animatable {
    /// En degrés.
    var yaw = -28.0
    var pitch = 8.0
    /// 0 fermée, 1 ouverte.
    var opening = 0.0
    var size = 1.0

    var animatableData: AnimatablePair<AnimatablePair<Double, Double>, AnimatablePair<Double, Double>> {
        get { .init(.init(yaw, pitch), .init(opening, size)) }
        set {
            yaw = newValue.first.first
            pitch = newValue.first.second
            opening = newValue.second.first
            size = newValue.second.second
        }
    }
}

/// La boîte en 3D : un fond et un couvercle reliés par une charnière à gauche.
struct BoxScene: View, Animatable {
    let model: BoxModel
    var pose: BoxPose

    var animatableData: BoxPose.AnimatableData {
        get { pose.animatableData }
        set { pose.animatableData = newValue }
    }

    var body: some View {
        RealityView { content in
            content.camera = .virtual
            content.add(model.root)

            let camera = PerspectiveCamera()
            camera.camera.fieldOfViewInDegrees = 30
            camera.position = [0, 0, 0.56]
            content.add(camera)

            let light = DirectionalLight()
            light.light.intensity = 2200
            light.look(at: .zero, from: [0.25, 0.35, 0.8], relativeTo: nil)
            content.add(light)
        } update: { _ in
            model.apply(pose)
        }
    }
}

@MainActor final class BoxModel {
    let root = Entity()
    /// Changer de console refait la boîte dans la même scène.
    var style: CaseStyle { didSet { if style != oldValue { build() } } }
    private let book = Entity()
    private let hinge = Entity()
    private let front = ModelEntity()
    private let back = ModelEntity()
    private let booklet = ModelEntity()
    private let tray = ModelEntity()
    private let media = ModelEntity()
    private let spines = [ModelEntity(), ModelEntity()]

    private var width: Float { Float(style.width) / 1000 }
    private var height: Float { Float(style.height) / 1000 }
    private var depth: Float { Float(style.depth) / 1000 }

    init(style: CaseStyle) {
        self.style = style
        build()
    }

    func apply(_ pose: BoxPose) {
        let opening = Float(pose.opening)
        hinge.orientation = simd_quatf(angle: -opening * 172 * .pi / 180, axis: [0, 1, 0])
        // Ouverte, la charnière passe au centre et la boîte recule pour tenir dans l'écran.
        book.position.x = opening * width / 2
        root.scale = SIMD3(repeating: Float(pose.size) * (1 - opening * 0.42) * 0.135 / max(width, 0.12))
        root.orientation = simd_quatf(angle: Float(pose.pitch) * .pi / 180, axis: [1, 0, 0])
            * simd_quatf(angle: Float(pose.yaw) * .pi / 180, axis: [0, 1, 0])
    }

    /// Réimprime la boîte quand l'image, la fiche ou le synopsis arrive.
    func print(_ faces: BoxFaces) {
        paint(front, faces.front)
        paint(back, faces.back)
        paint(booklet, faces.booklet)
        paint(tray, faces.tray)
        media.isEnabled = faces.hasMedia
        if faces.hasMedia { paint(media, faces.media) }
        // La tranche est coupée en deux : une moitié suit le couvercle.
        guard let spine = image(faces.spine) else { return }
        let half = spine.width / 2
        for (index, entity) in spines.enumerated() {
            let part = CGRect(x: index * half, y: 0, width: half, height: spine.height)
            if let image = spine.cropping(to: part) { paint(entity, image) }
        }
    }

    private func build() {
        hinge.children.removeAll()
        book.children.removeAll()
        root.addChild(book)
        hinge.position.x = -width / 2
        book.addChild(hinge)

        // Deux demi-coques. Le plan de séparation est en z = 0, où se trouve la charnière.
        let shell = MeshResource.generateBox(width: width, height: height, depth: depth / 2, cornerRadius: 0.0012)
        let plastic = material(tint: UIColor(Color(hex: style.plastic)))
        let bottom = ModelEntity(mesh: shell, materials: [plastic])
        bottom.position.z = -depth / 4
        let lid = ModelEntity(mesh: shell, materials: [plastic])
        lid.position = [width / 2, 0, depth / 4]
        book.addChild(bottom)
        hinge.addChild(lid)

        // Impressions, posées juste au-dessus du plastique.
        let gap: Float = 0.0002
        let page = MeshResource.generatePlane(width: width - 0.002, height: height - 0.002, cornerRadius: 0.001)
        let flipped = simd_quatf(angle: .pi, axis: [0, 1, 0])
        place(front, page, in: lid, at: [0, 0, depth / 4 + gap])
        place(booklet, page, in: lid, at: [0, 0, -depth / 4 - gap], flipped)
        place(tray, page, in: bottom, at: [0, 0, depth / 4 + gap])
        place(back, page, in: bottom, at: [0, 0, -depth / 4 - gap], flipped)

        let edge = MeshResource.generatePlane(width: depth / 2, height: height - 0.002)
        let toLeft = simd_quatf(angle: -.pi / 2, axis: [0, 1, 0])
        // Vue de gauche, l'arrière de la boîte est à gauche.
        place(spines[0], edge, in: bottom, at: [-width / 2 - gap, 0, 0], toLeft)
        place(spines[1], edge, in: lid, at: [-width / 2 - gap, 0, 0], toLeft)

        let disc: MeshResource = switch style.media {
        case .disc(let diameter):
            .generatePlane(width: Float(diameter) / 1000, height: Float(diameter) / 1000, cornerRadius: Float(diameter) / 2000)
        case .cartridge(let width, let height):
            .generatePlane(width: Float(width) / 1000, height: Float(height) / 1000, cornerRadius: 0.0015)
        }
        place(media, disc, in: bottom, at: [0, 0, depth / 4 + gap * 4])
    }

    private func place(
        _ entity: ModelEntity, _ mesh: MeshResource, in parent: Entity, at position: SIMD3<Float>,
        _ orientation: simd_quatf = simd_quatf(angle: 0, axis: [0, 1, 0])
    ) {
        entity.model = ModelComponent(mesh: mesh, materials: [material(tint: UIColor(Color.surfaceRaised))])
        entity.position = position
        entity.orientation = orientation
        parent.addChild(entity)
    }

    private func material(tint: UIColor = .white, texture: TextureResource? = nil) -> PhysicallyBasedMaterial {
        var material = PhysicallyBasedMaterial()
        material.baseColor = .init(tint: tint, texture: texture.map { .init($0) })
        material.roughness = 0.45
        material.metallic = 0.0
        return material
    }

    private func paint(_ entity: ModelEntity, _ view: some View) {
        if let image = image(view) { paint(entity, image) }
    }

    private func paint(_ entity: ModelEntity, _ image: CGImage) {
        guard let texture = try? TextureResource(image: image, options: .init(semantic: .color)) else { return }
        entity.model?.materials = [material(texture: texture)]
    }

    private func image(_ view: some View) -> CGImage? {
        let renderer = ImageRenderer(content: view.environment(\.colorScheme, .dark))
        renderer.scale = 2
        return renderer.cgImage
    }
}
