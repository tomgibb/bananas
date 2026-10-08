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

    /// Tall disco-beacon cannon — pad outskirts, shoots disco balls down.
    static func loadDiscoCannon() -> SCNNode? {
        loadNamed("discoCannon")
    }

    /// Concrete Sentinel — mobile brutalist gun towers.
    static func loadConcreteSentinel() -> SCNNode? {
        loadNamed("concreteSentinel")
    }

    /// Sky Sentinel Tower — stationary mothership hull.
    static func loadSkySentinel() -> SCNNode? {
        loadNamed("skySentinel")
    }

    /// Banana Palace — friendly home fortress.
    static func loadBananaPalace() -> SCNNode? {
        loadNamed("bananaPalace")
    }

    /// Scrap-yard Bag Bros hover craft.
    static func loadBagBros() -> SCNNode? {
        loadNamed("bagBros")
    }

    /// Enemy pad Citadel of Forbidden (replaces Funky Parliament base on pads).
    static func loadCitadelOfForbidden() -> SCNNode? {
        loadNamed("citadelOfForbidden")
    }

    static func loadScrapCraft(_ craft: ScrapCraftKind) -> SCNNode? {
        loadNamed(craft.resourceName)
    }

    /// Warm the Meshy hulls used by Instant Action so the first frame isn't a hitch.
    static func preloadCommon() {
        _ = loadFruit(.apple)
        _ = loadFruit(.orange)
        _ = loadFruit(.grape)
        _ = loadFruit(.strawberry)
        _ = loadFruit(.raspberry)
        _ = loadFruit(.lemon)
        _ = loadBagBros()
        _ = loadBase()
        _ = loadCitadelOfForbidden()
        _ = loadBananaPalace()
        _ = loadCannon()
        _ = loadDiscoCannon()
        _ = loadConcreteSentinel()
        _ = loadSkySentinel()
    }

    /// True once apple + orange + grape + citadel + cannon templates are parsed (or failed) this process.
    static var hasCommonTemplates: Bool {
        (templates["apple"] != nil || failed.contains("apple"))
            && (templates["orange"] != nil || failed.contains("orange"))
            && (templates["grape"] != nil || failed.contains("grape"))
            && (templates["citadelOfForbidden"] != nil || failed.contains("citadelOfForbidden")
                || templates["base"] != nil || failed.contains("base"))
            && (templates["cannon"] != nil || failed.contains("cannon"))
            && (templates["discoCannon"] != nil || failed.contains("discoCannon"))
    }

    private static func loadNamed(_ name: String) -> SCNNode? {
        if let template = templates[name] {
            return template.clone()
        }
        if failed.contains(name) { return nil }

        let usdz =
            Bundle.module.url(forResource: name, withExtension: "usdz", subdirectory: "EnemyModels")
            ?? Bundle.module.url(forResource: name, withExtension: "usdz")
        let glb =
            Bundle.module.url(forResource: name, withExtension: "glb", subdirectory: "EnemyModels")
            ?? Bundle.module.url(forResource: name, withExtension: "glb")
        let obj =
            Bundle.module.url(forResource: name, withExtension: "obj", subdirectory: "EnemyModels")
            ?? Bundle.module.url(forResource: name, withExtension: "obj")
        let fbx =
            Bundle.module.url(forResource: name, withExtension: "fbx", subdirectory: "EnemyModels")
            ?? Bundle.module.url(forResource: name, withExtension: "fbx")
        guard let url = usdz ?? glb ?? obj ?? fbx else {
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
        case "raspberry":
            // Warship hull — match grape / cannon barrel-along-X convention.
            content.eulerAngles.y = .pi / 2
        case "citrusSkyCruiser":
            // Sky cruiser — same barrel-along-X / nose +Z convention.
            content.eulerAngles.y = .pi / 2
        case "bagBros":
            // Meshy rocketeer — barrel along longest axis; +90° aims nose +Z.
            content.eulerAngles.y = .pi / 2
        case "cannon":
            // Rosechrome barrel along longest axis — +90° aims muzzle +Z.
            content.eulerAngles.y = .pi / 2
        case "discoCannon":
            // Disco beacon — same barrel-along-X convention as the rosechrome pad gun.
            content.eulerAngles.y = .pi / 2
        case "concreteSentinel":
            // Brutalist turret — barrel along longest axis, aim +Z.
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
                // Keep slick PBR, but don't crank metalness — without an IBL env map,
                // high metalness just goes black vs Meshy's bright studio preview.
                let metal: Float
                let rough: Float
                switch name {
                case "cannon", "discoCannon", "base", "citadelOfForbidden", "concreteSentinel",
                     "skySentinel", "bananaPalace", "citrusSkyCruiser":
                    metal = 0.12
                    rough = 0.42
                default:
                    metal = 0.08
                    rough = 0.52
                }
                if mat.metalness.contents == nil {
                    mat.metalness.contents = NSNumber(value: metal)
                } else if let n = mat.metalness.contents as? NSNumber, n.floatValue > 0.35 {
                    // Meshy often exports chrome-level metalness that dies in our lighting.
                    mat.metalness.contents = NSNumber(value: min(n.floatValue, 0.28))
                }
                if mat.roughness.contents == nil {
                    mat.roughness.contents = NSNumber(value: rough)
                }
                let isFruitHull = [
                    "apple", "orange", "grape", "strawberry", "raspberry",
                    "citrusSkyCruiser", "pear", "watermelon", "banana", "bagBros",
                ].contains(name)
                if isFruitHull {
                    // Punch Meshy fruit albedo — studio textures go muddy under lunar key light.
                    mat.diffuse.intensity = CGFloat(MissionConfig.fruitHullDiffuseBoost)
                    if let diff = mat.diffuse.contents {
                        mat.emission.contents = diff
                        mat.emission.intensity = CGFloat(MissionConfig.fruitHullEmission)
                    }
                } else if mat.emission.contents == nil, let diff = mat.diffuse.contents {
                    // Tiny baked lift so textured chrome still reads in dim horizon light.
                    mat.emission.contents = diff
                    mat.emission.intensity = 0.12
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
        // Same fitted length as Banana Palace — pad scale is applied in BaseBuilder.
        case "citadelOfForbidden": targetLen = 44
        case "skySentinel": targetLen = 38
        case "bananaPalace": targetLen = 44
        case "cannon", "concreteSentinel": targetLen = 6.8
        case "discoCannon": targetLen = 8.5
        case "citrusSkyCruiser": targetLen = 2.55
        // Match banana tank hull length (TankLoader.bananaBlasterTargetLen).
        case "bagBros": targetLen = 8.2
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
        case "base", "citadelOfForbidden", "skySentinel", "bananaPalace": root.name = "recycler"
        case "cannon", "discoCannon", "concreteSentinel": root.name = "tower"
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
        case .raspberry: "raspberry"
        case .lemon: "citrusSkyCruiser"
        case .watermelon: "watermelon"
        case .banana: "banana"
        case .grape: "grape"
        case .bagBros: "bagBros"
        case .mothership: "base"
        }
    }

    var displayName: String {
        switch self {
        case .apple: "APPLE SCOUT"
        case .orange: "ORANGE TANK"
        case .pear: "PEAR RAIDER"
        case .strawberry: "STRAWBERRY TANK"
        case .raspberry: "RASPBERRY WARSHIP"
        case .lemon: "CITRUS SKY CRUISER"
        case .watermelon: "MELON HEAVY"
        case .banana: "BANANA SCOUT"
        case .grape: "GRAPE LOBBER"
        case .bagBros: "THE BAG BROS"
        case .mothership: "MOTHERSHIP"
        }
    }
}
