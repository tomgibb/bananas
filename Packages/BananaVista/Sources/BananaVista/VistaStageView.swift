import AppKit
import ClassicUI
import SceneKit
import simd

protocol VistaStageViewDelegate: AnyObject {
    func stageDidSelect(id: UUID?)
    func stageDidUpdate(_ object: VistaObject)
    func stageDidUpdateFloor(offsetX: Float, offsetZ: Float, yaw: Float)
}

private final class VistaSCNView: SCNView {
    var onScroll: ((NSEvent) -> Void)?
    override func scrollWheel(with event: NSEvent) {
        onScroll?(event)
    }
}

/// Shaded stage: drag shapes to move; drag the floor to slide/spin the ground.
final class VistaStageView: NSView {
    weak var delegate: VistaStageViewDelegate?

    /// Artboard aspect; SCNView letterboxes inside this view.
    var artboardFormat: VistaArtboardFormat = .widescreen {
        didSet { needsLayout = true }
    }

    private let scnView = VistaSCNView()
    private let scene = SCNScene()
    private let world = SCNNode()
    private let cameraNode = SCNNode()
    private let sunNode = SCNNode()
    private let objectsRoot = SCNNode()
    private var floorNode: SCNNode?
    private var nodeByID: [UUID: SCNNode] = [:]
    private var objectsByID: [UUID: VistaObject] = [:]
    private var selectedID: UUID?
    private var currentFloor: VistaFloorKind = .pool
    private var currentFloorStyle: VistaFloorStyle?
    private var floorOffsetX: Float = 0
    private var floorOffsetZ: Float = 0
    private var floorYaw: Float = 0

    private var orbitYaw: Float = 0.55
    private var orbitPitch: Float = 0.38
    private var orbitDistance: Float = 9

    private var dragID: UUID?
    private var dragStart: VistaObject?
    private var dragHit: SIMD3<Float>?
    private var draggingFloor = false
    private var floorDragStartOffset = SIMD2<Float>(0, 0)
    private var floorDragHit: SIMD3<Float>?

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        wantsLayer = true
        layer?.backgroundColor = ClassicColors.standard.shadow.cgColor
        setup()
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    private func setup() {
        scnView.translatesAutoresizingMaskIntoConstraints = false
        scnView.scene = scene
        scnView.backgroundColor = NSColor(calibratedRed: 0.12, green: 0.1, blue: 0.18, alpha: 1)
        scnView.allowsCameraControl = false
        scnView.autoenablesDefaultLighting = false
        scnView.antialiasingMode = .multisampling4X
        scnView.onScroll = { [weak self] e in
            self?.orbitDistance = max(4, min(22, (self?.orbitDistance ?? 9) - Float(e.scrollingDeltaY) * 0.05))
            self?.updateCamera()
        }
        scnView.wantsLayer = true
        scnView.layer?.borderColor = ClassicColors.standard.windowBorder.cgColor
        scnView.layer?.borderWidth = 1
        addSubview(scnView)

        scene.rootNode.addChildNode(world)
        world.addChildNode(objectsRoot)

        cameraNode.camera = SCNCamera()
        cameraNode.camera?.fieldOfView = 42
        cameraNode.camera?.zNear = 0.05
        cameraNode.camera?.zFar = 200
        world.addChildNode(cameraNode)

        sunNode.light = SCNLight()
        sunNode.light?.type = .directional
        sunNode.light?.intensity = 1400
        sunNode.light?.castsShadow = true
        sunNode.light?.shadowMode = .deferred
        sunNode.light?.shadowColor = NSColor(calibratedWhite: 0, alpha: 0.55)
        world.addChildNode(sunNode)

        let ambient = SCNNode()
        ambient.light = SCNLight()
        ambient.light?.type = .ambient
        ambient.light?.intensity = 280
        ambient.light?.color = NSColor(calibratedRed: 0.55, green: 0.6, blue: 0.75, alpha: 1)
        world.addChildNode(ambient)

        let bootStyle = VistaFloorStyle(
            seed: 1,
            colorA: VistaPalette.nsColor(at: 200),
            colorB: VistaPalette.nsColor(at: 40)
        )
        rebuildFloor(.neonGrid, style: bootStyle)
        applyAtmosphere(
            sky: VistaSkyGenerator.image(
                kind: .neonHorizon,
                recipe: VistaSkyRecipe.random(seed: 1),
                accentA: bootStyle.colorA,
                accentB: bootStyle.colorB
            )
        )
        updateCamera()
        applySun(yaw: 0.7, pitch: 0.85)

        let click = NSClickGestureRecognizer(target: self, action: #selector(handleClick(_:)))
        scnView.addGestureRecognizer(click)
        let pan = NSPanGestureRecognizer(target: self, action: #selector(handlePan(_:)))
        scnView.addGestureRecognizer(pan)
    }

    override func layout() {
        super.layout()
        layoutArtboard()
    }

    private func layoutArtboard() {
        let inset: CGFloat = 8
        let available = bounds.insetBy(dx: inset, dy: inset)
        guard available.width > 2, available.height > 2 else {
            scnView.frame = .zero
            return
        }
        let aspect = artboardFormat.aspectWidthOverHeight
        var width = available.width
        var height = width / aspect
        if height > available.height {
            height = available.height
            width = height * aspect
        }
        scnView.frame = NSRect(
            x: available.midX - width * 0.5,
            y: available.midY - height * 0.5,
            width: width,
            height: height
        ).integral
    }

    func apply(document: VistaDocument) {
        artboardFormat = document.format
        selectedID = document.selectedID
        objectsByID = Dictionary(uniqueKeysWithValues: document.objects.map { ($0.id, $0) })
        // colorA = sky top, colorB = sky bottom (floor accents reuse the same pair).
        let skyTop = VistaPalette.nsColor(at: document.colorA)
        let skyBottom = VistaPalette.nsColor(at: document.colorB)
        let floorStyle = VistaFloorStyle(
            seed: document.floorSeed,
            colorA: skyTop,
            colorB: skyBottom
        )
        if document.floor != currentFloor || floorStyle != currentFloorStyle {
            rebuildFloor(document.floor, style: floorStyle)
        }
        floorOffsetX = document.floorOffsetX
        floorOffsetZ = document.floorOffsetZ
        floorYaw = document.floorYaw
        applyFloorTransform()
        let skyImage = VistaSkyGenerator.image(
            kind: document.sky,
            recipe: document.skyRecipe,
            accentA: skyTop,
            accentB: skyBottom
        )
        applyAtmosphere(sky: skyImage)
        FloorBuilder.applySkyReflection(to: floorNode, sky: skyImage)
        applySun(yaw: document.sunYaw, pitch: document.sunPitch)
        needsLayout = true

        let surviving = Set(document.objects.map(\.id))
        for (id, node) in nodeByID where !surviving.contains(id) {
            node.removeFromParentNode()
            nodeByID.removeValue(forKey: id)
        }
        for object in document.objects {
            let node = nodeByID[object.id] ?? makeNode(for: object)
            if nodeByID[object.id] == nil {
                objectsRoot.addChildNode(node)
                nodeByID[object.id] = node
            }
            applyTransform(object, to: node)
            applyMaterial(object, to: node)
            applySelectionGlow(object.id == selectedID, to: node)
        }
    }

    /// Live floor slide/spin without rebuilding materials.
    func applyFloorLive(offsetX: Float, offsetZ: Float, yaw: Float) {
        floorOffsetX = offsetX
        floorOffsetZ = offsetZ
        floorYaw = yaw
        applyFloorTransform()
    }

    /// Live object transform without rebuilding the whole stage.
    func applyObjectLive(_ object: VistaObject) {
        objectsByID[object.id] = object
        guard let node = nodeByID[object.id] else { return }
        applyTransform(object, to: node)
        applySelectionGlow(object.id == selectedID, to: node)
    }

    private func applySelectionGlow(_ selected: Bool, to node: SCNNode) {
        node.childNode(withName: "selectHalo", recursively: false)?.removeFromParentNode()
        guard selected else { return }

        // Soft pink rim that follows the mesh: inflate a copy, cull front faces.
        // Halo is a child of `node` — local space only (never copy the object's world transform).
        let pink = NSColor(calibratedRed: 1.0, green: 0.4, blue: 0.78, alpha: 1)
        let mat = SCNMaterial()
        mat.lightingModel = .constant
        mat.diffuse.contents = pink
        mat.emission.contents = pink
        mat.emission.intensity = 1.5
        mat.transparency = 0.4
        mat.cullMode = .front
        mat.writesToDepthBuffer = false
        mat.isDoubleSided = false

        let root = SCNNode()
        root.name = "selectHalo"
        appendOutlineMeshes(from: node, into: root, material: mat, inflate: 1.05, skipNamed: "selectHalo")
        node.addChildNode(root)
    }

    private func appendOutlineMeshes(
        from source: SCNNode,
        into parent: SCNNode,
        material: SCNMaterial,
        inflate: CGFloat,
        skipNamed: String
    ) {
        if let geo = source.geometry?.copy() as? SCNGeometry {
            geo.materials = [material]
            let (minB, maxB) = source.boundingBox
            let cx = (minB.x + maxB.x) * 0.5
            let cy = (minB.y + maxB.y) * 0.5
            let cz = (minB.z + maxB.z) * 0.5

            let outline = SCNNode(geometry: geo)
            // Expand from bounds center in this node's local space.
            outline.pivot = SCNMatrix4MakeTranslation(cx, cy, cz)
            outline.position = SCNVector3(cx, cy, cz)
            outline.scale = SCNVector3(inflate, inflate, inflate)
            outline.renderingOrder = -1
            parent.addChildNode(outline)
        }

        for child in source.childNodes where child.name != skipNamed {
            let holder = SCNNode()
            holder.transform = child.transform
            parent.addChildNode(holder)
            appendOutlineMeshes(from: child, into: holder, material: material, inflate: inflate, skipNamed: skipNamed)
        }
    }

    func nudgeLook(dx: CGFloat, dy: CGFloat) {
        orbitYaw += Float(dx) * 0.012
        orbitPitch = max(-0.15, min(1.15, orbitPitch + Float(dy) * 0.012))
        updateCamera()
    }

    func snapshotImage(size: CGSize) -> NSImage? {
        let prior = scnView.frame
        scnView.frame = NSRect(origin: .zero, size: size)
        let image = scnView.snapshot()
        scnView.frame = prior
        return image
    }

    private func rebuildFloor(_ kind: VistaFloorKind, style: VistaFloorStyle) {
        floorNode?.removeFromParentNode()
        let floor = FloorBuilder.makeFloor(kind: kind, style: style)
        world.addChildNode(floor)
        floorNode = floor
        currentFloor = kind
        currentFloorStyle = style
        applyFloorTransform()
    }

    private func applyFloorTransform() {
        floorNode?.position = SCNVector3(floorOffsetX, 0, floorOffsetZ)
        floorNode?.eulerAngles = SCNVector3(0, floorYaw, 0)
    }

    var cameraDistance: Float {
        get { orbitDistance }
        set {
            orbitDistance = max(4, min(22, newValue))
            updateCamera()
        }
    }

    func nudgeOrbitDistance(_ delta: Float) {
        cameraDistance = orbitDistance + delta
    }

    private func applyAtmosphere(sky: NSImage) {
        scene.background.contents = sky
        scene.lightingEnvironment.contents = sky
        scene.lightingEnvironment.intensity = 1.55
        scnView.backgroundColor = .black
    }

    private func applySun(yaw: Float, pitch: Float) {
        sunNode.eulerAngles = SCNVector3(-pitch, yaw, 0)
    }

    private func updateCamera() {
        let x = orbitDistance * cos(orbitPitch) * sin(orbitYaw)
        let y = orbitDistance * sin(orbitPitch) + 1.4
        let z = orbitDistance * cos(orbitPitch) * cos(orbitYaw)
        cameraNode.position = SCNVector3(x, y, z)
        cameraNode.look(at: SCNVector3(0, 0.6, 0))
    }

    private func makeNode(for object: VistaObject) -> SCNNode {
        let geometry: SCNGeometry
        switch object.kind {
        case .banana: geometry = BananaMesh.makeGeometry()
        case .sphere: geometry = SCNSphere(radius: 0.55)
        case .cube: geometry = SCNBox(width: 1, height: 1, length: 1, chamferRadius: 0.02)
        case .cone: geometry = SCNCone(topRadius: 0, bottomRadius: 0.55, height: 1.1)
        case .cylinder: geometry = SCNCylinder(radius: 0.42, height: 1.1)
        case .torus: geometry = SCNTorus(ringRadius: 0.5, pipeRadius: 0.16)
        case .pyramid: geometry = SCNPyramid(width: 1, height: 1, length: 1)
        }
        geometry.firstMaterial = SCNMaterial()
        let node = SCNNode(geometry: geometry)
        node.name = object.id.uuidString
        return node
    }

    private func applyTransform(_ object: VistaObject, to node: SCNNode) {
        let p = object.position.simd
        node.position = SCNVector3(p.x, p.y, p.z)
        let r = object.rotationDegrees.simd * (.pi / 180)
        node.eulerAngles = SCNVector3(r.x, r.y, r.z)
        let s = CGFloat(object.scale)
        node.scale = SCNVector3(s, s, s)
    }

    private func applyMaterial(_ object: VistaObject, to node: SCNNode) {
        let color = VistaPalette.nsColor(at: object.colorIndex)
        let applyOne: (SCNMaterial) -> Void = { m in
            m.diffuse.contents = color
            m.emission.contents = NSColor.black
            m.emission.intensity = 1
            m.multiply.contents = NSColor.white
            m.isDoubleSided = object.kind == .banana
            switch object.material {
            case .matte:
                m.lightingModel = .lambert
                m.shininess = 0.05
                m.specular.contents = NSColor.black
                m.transparency = 1
                m.metalness.contents = 0
                m.roughness.contents = 1
            case .shiny:
                m.lightingModel = .blinn
                m.shininess = 0.85
                m.specular.contents = NSColor.white
                m.transparency = 1
                m.metalness.contents = 0
                m.roughness.contents = 0.25
            case .glass:
                m.lightingModel = .blinn
                m.shininess = 0.95
                m.specular.contents = NSColor.white
                m.transparency = 0.45
                m.fresnelExponent = 1.4
                m.metalness.contents = 0
                m.roughness.contents = 0.05
            case .metal:
                m.lightingModel = .physicallyBased
                m.metalness.contents = 0.95
                m.roughness.contents = 0.2
                m.shininess = 1
                m.specular.contents = NSColor.white
                m.transparency = 1
            }
        }
        if let m = node.geometry?.firstMaterial {
            applyOne(m)
        }
        // Paint mesh children only — never recolor the selectHalo subtree.
        for child in node.childNodes where child.name != "selectHalo" {
            if let mats = child.geometry?.materials {
                mats.forEach(applyOne)
            }
            child.enumerateChildNodes { grand, _ in
                grand.geometry?.materials.forEach(applyOne)
            }
        }
    }

    private func hitObjectID(at point: NSPoint) -> UUID? {
        let hits = scnView.hitTest(point, options: [.searchMode: SCNHitTestSearchMode.closest.rawValue])
        guard var node = hits.first?.node else { return nil }
        while true {
            if let name = node.name,
               name != "ground",
               name != "floorRoot",
               name != "banana",
               name != "bananaCurve",
               name != "selectHalo",
               let id = UUID(uuidString: name)
            {
                return id
            }
            guard let parent = node.parent else { return nil }
            node = parent
        }
    }

    private func hitFloor(at point: NSPoint) -> Bool {
        let hits = scnView.hitTest(point, options: [.searchMode: SCNHitTestSearchMode.all.rawValue])
        for hit in hits {
            var node: SCNNode? = hit.node
            while let current = node {
                if current.name == "floorRoot" || current.name == "ground" { return true }
                node = current.parent
            }
        }
        return false
    }

    private func groundHit(at point: NSPoint, planeY: Float) -> SIMD3<Float>? {
        let start = scnView.unprojectPoint(SCNVector3(point.x, point.y, 0))
        let end = scnView.unprojectPoint(SCNVector3(point.x, point.y, 1))
        let origin = SIMD3(Float(start.x), Float(start.y), Float(start.z))
        let dest = SIMD3(Float(end.x), Float(end.y), Float(end.z))
        let dir = dest - origin
        guard abs(dir.y) > 0.0001 else { return nil }
        let t = (planeY - origin.y) / dir.y
        guard t >= 0 else { return nil }
        return origin + dir * t
    }

    @objc private func handleClick(_ g: NSClickGestureRecognizer) {
        delegate?.stageDidSelect(id: hitObjectID(at: g.location(in: scnView)))
    }

    @objc private func handlePan(_ g: NSPanGestureRecognizer) {
        let point = g.location(in: scnView)
        switch g.state {
        case .began:
            draggingFloor = false
            if let id = hitObjectID(at: point), let object = objectsByID[id] {
                dragID = id
                dragStart = object
                dragHit = groundHit(at: point, planeY: object.position.y)
                delegate?.stageDidSelect(id: id)
                return
            }
            dragID = nil
            guard hitFloor(at: point), let hit = groundHit(at: point, planeY: 0) else { return }
            draggingFloor = true
            floorDragStartOffset = SIMD2(floorOffsetX, floorOffsetZ)
            floorDragHit = hit
            delegate?.stageDidSelect(id: nil)
        case .changed:
            if draggingFloor {
                guard let start = floorDragHit, let now = groundHit(at: point, planeY: 0) else { return }
                let delta = now - start
                floorOffsetX = floorDragStartOffset.x + delta.x
                floorOffsetZ = floorDragStartOffset.y + delta.z
                applyFloorTransform()
                delegate?.stageDidUpdateFloor(offsetX: floorOffsetX, offsetZ: floorOffsetZ, yaw: floorYaw)
                return
            }
            guard let id = dragID, let original = dragStart, let start = dragHit,
                  let now = groundHit(at: point, planeY: original.position.y)
            else { return }
            let delta = now - start
            var object = original
            object.position = CodableVec3(SIMD3(
                original.position.x + delta.x,
                original.position.y,
                original.position.z + delta.z
            ))
            objectsByID[id] = object
            if let node = nodeByID[id] { applyTransform(object, to: node) }
            delegate?.stageDidUpdate(object)
        default:
            dragID = nil
            dragStart = nil
            dragHit = nil
            draggingFloor = false
            floorDragHit = nil
        }
    }
}
