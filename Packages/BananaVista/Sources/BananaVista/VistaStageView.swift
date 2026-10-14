import AppKit
import SceneKit
import simd

protocol VistaStageViewDelegate: AnyObject {
    func stageDidSelect(id: UUID?)
    func stageDidUpdate(_ object: VistaObject)
}

private final class VistaSCNView: SCNView {
    var onScroll: ((NSEvent) -> Void)?
    override func scrollWheel(with event: NSEvent) {
        onScroll?(event)
    }
}

/// Shaded stage: drag shapes to move, empty drag ignored (camera via Look trackball).
final class VistaStageView: NSView {
    weak var delegate: VistaStageViewDelegate?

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

    private var orbitYaw: Float = 0.55
    private var orbitPitch: Float = 0.38
    private var orbitDistance: Float = 9

    private var dragID: UUID?
    private var dragStart: VistaObject?
    private var dragHit: SIMD3<Float>?

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        wantsLayer = true
        layer?.backgroundColor = VistaChrome.stageMatte.cgColor
        layer?.borderColor = NSColor(calibratedWhite: 0.25, alpha: 1).cgColor
        layer?.borderWidth = 1
        setup()
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    private func setup() {
        scnView.translatesAutoresizingMaskIntoConstraints = false
        scnView.scene = scene
        scnView.backgroundColor = NSColor(calibratedRed: 0.55, green: 0.58, blue: 0.68, alpha: 1)
        scnView.allowsCameraControl = false
        scnView.autoenablesDefaultLighting = false
        scnView.antialiasingMode = .multisampling4X
        scnView.onScroll = { [weak self] e in
            self?.orbitDistance = max(4, min(22, (self?.orbitDistance ?? 9) - Float(e.scrollingDeltaY) * 0.05))
            self?.updateCamera()
        }
        addSubview(scnView)
        NSLayoutConstraint.activate([
            scnView.leadingAnchor.constraint(equalTo: leadingAnchor),
            scnView.trailingAnchor.constraint(equalTo: trailingAnchor),
            scnView.topAnchor.constraint(equalTo: topAnchor),
            scnView.bottomAnchor.constraint(equalTo: bottomAnchor),
        ])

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

        rebuildFloor(.pool)
        updateCamera()
        applySun(yaw: 0.7, pitch: 0.85)

        let click = NSClickGestureRecognizer(target: self, action: #selector(handleClick(_:)))
        scnView.addGestureRecognizer(click)
        let pan = NSPanGestureRecognizer(target: self, action: #selector(handlePan(_:)))
        scnView.addGestureRecognizer(pan)
    }

    func apply(document: VistaDocument) {
        selectedID = document.selectedID
        objectsByID = Dictionary(uniqueKeysWithValues: document.objects.map { ($0.id, $0) })
        if document.floor != currentFloor {
            rebuildFloor(document.floor)
        }
        applySun(yaw: document.sunYaw, pitch: document.sunPitch)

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
            node.geometry?.firstMaterial?.emission.contents = object.id == selectedID
                ? NSColor(calibratedWhite: 0.12, alpha: 1)
                : NSColor.black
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

    private func rebuildFloor(_ kind: VistaFloorKind) {
        floorNode?.removeFromParentNode()
        let floor = FloorBuilder.makeFloor(kind: kind)
        world.addChildNode(floor)
        floorNode = floor
        currentFloor = kind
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
        guard let m = node.geometry?.firstMaterial else { return }
        let color = VistaPalette.nsColor(at: object.colorIndex)
        m.diffuse.contents = color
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

    private func hitObjectID(at point: NSPoint) -> UUID? {
        let hits = scnView.hitTest(point, options: [.searchMode: SCNHitTestSearchMode.closest.rawValue])
        guard let name = hits.first?.node.name,
              name != "ground",
              name != "floorRoot",
              let id = UUID(uuidString: name)
        else { return nil }
        return id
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
            guard let id = hitObjectID(at: point), let object = objectsByID[id] else {
                dragID = nil
                return
            }
            dragID = id
            dragStart = object
            dragHit = groundHit(at: point, planeY: object.position.y)
            delegate?.stageDidSelect(id: id)
        case .changed:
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
        }
    }
}
