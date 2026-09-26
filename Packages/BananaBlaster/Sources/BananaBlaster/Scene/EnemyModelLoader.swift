import AppKit
import Foundation
import SceneKit
import simd

/// Optional Meshy/OBJ/USDZ drop-in for fruit tanks and recyclers.
/// Place files at `Resources/EnemyModels/{kind}.usdz` or `.obj`.
/// Each named asset is parsed once, then cloned for every spawn.
enum EnemyModelLoader {
    enum LoaderError: Error {
        case missingResource
        case emptyScene
    }

    private static var templates: [String: SCNNode] = [:]
    private static var failed: Set<String> = []

    static func loadFruit(_ kind: FruitKind) -> SCNNode? {
        loadNamed(kind.resourceName)
    }

    static func loadBase() -> SCNNode? {
        loadNamed("base")
    }

    /// Neon signal cannon — pad gun towers + mothership turrets.
    static func loadCannon() -> SCNNode? {
        loadNamed("cannon")
    }

    /// Warm the Meshy hulls used by Instant Action so the first frame isn't a hitch.
    static func preloadCommon() {
        _ = loadFruit(.apple)
        _ = loadFruit(.orange)
        _ = loadFruit(.grape)
        _ = loadBase()
        _ = loadCannon()
    }

    /// True once apple + orange + grape + base + cannon templates are parsed (or failed) this process.
    static var hasCommonTemplates: Bool {
        (templates["apple"] != nil || failed.contains("apple"))
            && (templates["orange"] != nil || failed.contains("orange"))
            && (templates["grape"] != nil || failed.contains("grape"))
            && (templates["base"] != nil || failed.contains("base"))
            && (templates["cannon"] != nil || failed.contains("cannon"))
    }

    private static func loadNamed(_ name: String) -> SCNNode? {
        if let template = templates[name] {
            return template.clone()
        }
        if failed.contains(name) { return nil }

        let usdz =
            Bundle.module.url(forResource: name, withExtension: "usdz", subdirectory: "EnemyModels")
            ?? Bundle.module.url(forResource: name, withExtension: "usdz")
        let obj =
            Bundle.module.url(forResource: name, withExtension: "obj", subdirectory: "EnemyModels")
            ?? Bundle.module.url(forResource: name, withExtension: "obj")
        guard let url = usdz ?? obj else {
            failed.insert(name)
            return nil
        }
        do {
            let root = try loadModel(url: url, name: name)
            templates[name] = root
            NSLog("BananaBlaster: cached enemy model \(name) from \(url.lastPathComponent)")
            return root.clone()
        } catch {
            failed.insert(name)
            NSLog("BananaBlaster: EnemyModel \(name) failed \(error)")
            return nil
        }
    }

    private static func loadModel(url: URL, name: String) throws -> SCNNode {
        let scene = try SCNScene(
            url: url,
            options: [
                .convertToYUp: true,
                .createNormalsIfAbsent: true,
            ]
        )
        let content = SCNNode()
        content.name = "importedMesh"
        for child in scene.rootNode.childNodes {
            content.addChildNode(child.clone())
        }
        guard !content.childNodes.isEmpty else { throw LoaderError.emptyScene }

        // Orientation fixes on the mesh so bounding-box / pivot stay correct.
        // Orange: Meshy nose sits 90° clockwise of +Z and also flipped 180 — use +90°.
        // Apple: Meshy drop comes nose-down; pitch upright.
        switch name {
        case "orange":
            content.eulerAngles.y = .pi / 2
        case "apple":
            content.eulerAngles.x = -.pi / 2
        case "grape":
            // Meshy grape lobber was 180° off after Y-up convert — yaw +90° aims barrel +Z.
            content.eulerAngles.y = .pi / 2
        case "cannon":
            // Neon signal cannon: longest axis is X (barrel). +90° aims barrel along +Z (toward aim).
            content.eulerAngles.y = .pi / 2
        default:
            break
        }

        content.enumerateHierarchy { node, _ in
            guard let mats = node.geometry?.materials else { return }
            for mat in mats {
                mat.lightingModel = .physicallyBased
                mat.fillMode = .fill
                mat.isDoubleSided = true
                if mat.diffuse.contents == nil {
                    mat.metalness.contents = NSNumber(value: 0.2)
                    mat.roughness.contents = NSNumber(value: 0.55)
                } else {
                    if mat.metalness.contents == nil {
                        mat.metalness.contents = NSNumber(value: 0.18)
                    }
                    if mat.roughness.contents == nil {
                        mat.roughness.contents = NSNumber(value: 0.55)
                    }
                }
            }
        }

        let visual = SCNNode()
        visual.name = "importedVisual"
        visual.addChildNode(content)

        // Bounds include content rotation (child transform).
        let (minB, maxB) = visual.boundingBox
        let size = SCNVector3(maxB.x - minB.x, maxB.y - minB.y, maxB.z - minB.z)
        let longest = max(size.x, max(size.y, size.z))
        // Fit imported hulls to ~2.2 units so spawnScale (~2x) reads right vs banana tank.
        let targetLen: Float
        switch name {
        case "base": targetLen = 16
        case "cannon": targetLen = 6.8
        default: targetLen = 2.2
        }
        if longest > 0.01 {
            let s = targetLen / Float(longest)
            visual.scale = SCNVector3(s, s, s)
        }
        let midX = (minB.x + maxB.x) * 0.5
        let midZ = (minB.z + maxB.z) * 0.5
        visual.pivot = SCNMatrix4MakeTranslation(midX, minB.y, midZ)

        let root = SCNNode()
        switch name {
        case "base": root.name = "recycler"
        case "cannon": root.name = "tower"
        default: root.name = "target"
        }
        root.addChildNode(visual)
        return root
    }
}

extension FruitKind {
    var resourceName: String {
        switch self {
        case .apple: "apple"
        case .orange: "orange"
        case .pear: "pear"
        case .strawberry: "strawberry"
        case .lemon: "lemon"
        case .watermelon: "watermelon"
        case .banana: "banana"
        case .grape: "grape"
        }
    }

    var displayName: String {
        switch self {
        case .apple: "APPLE SCOUT"
        case .orange: "ORANGE TANK"
        case .pear: "PEAR RAIDER"
        case .strawberry: "BERRY GUN"
        case .lemon: "LEMON SCOUT"
        case .watermelon: "MELON HEAVY"
        case .banana: "BANANA SCOUT"
        case .grape: "GRAPE LOBBER"
        }
    }
}
