import AppKit
import SceneKit
import simd

enum CaveLootKind {
    case zombiePack
    case lemon
    case nukeToken
    /// Extra tail-bomb / peel volleys for the rest of the mission.
    case peelPack
    /// Permanent raspberry warship squad (purple jam-balls).
    case raspberryBrigade
}

enum CaveSite {
    case bananaPatch
    case orangeGrove
    case appleOrchard
    case grapeVineyard
    case citrusMix
    case orchardBlend
    case fruitSalad
    case fruitCity
    /// Freestanding berry shrine (not tied to a pad).
    case berryHollow
    case jamVault

    static var allCases: [CaveSite] {
        [
            .bananaPatch, .orangeGrove, .appleOrchard, .grapeVineyard, .citrusMix,
            .orchardBlend, .fruitSalad, .fruitCity, .berryHollow, .jamVault,
        ]
    }

    var pad: AssaultPad? {
        switch self {
        case .bananaPatch: .bananaPatch
        case .orangeGrove: .orangeGrove
        case .appleOrchard: .appleOrchard
        case .grapeVineyard: .grapeVineyard
        case .citrusMix: .citrusMix
        case .orchardBlend: .orchardBlend
        case .fruitSalad: .fruitSalad
        case .fruitCity: .fruitCity
        case .berryHollow, .jamVault: nil
        }
    }

    /// Off the pad disk so caves are their own landmarks.
    /// Pads already sit near the terrain rim, so offsets point along or inward
    /// from that rim — a westward shove from Orchard Blend used to leave the mesh.
    var mouthXZ: SIMD2<Float> {
        let limit = MissionConfig.worldSize * 0.5 - 72
        func clamp(_ v: SIMD2<Float>) -> SIMD2<Float> {
            SIMD2(min(limit, max(-limit, v.x)), min(limit, max(-limit, v.y)))
        }
        switch self {
        case .berryHollow:
            // Mid-southwest pocket between home and the west pads.
            return clamp(SIMD2(-380, -420))
        case .jamVault:
            // Mid-southeast pocket — second strawberry force shrine.
            return clamp(SIMD2(420, -380))
        case .bananaPatch, .orangeGrove, .appleOrchard, .grapeVineyard, .citrusMix,
             .orchardBlend, .fruitSalad, .fruitCity:
            let p = pad!.xz
            let offset: SIMD2<Float>
            switch self {
            case .bananaPatch: offset = SIMD2(-90, 70)
            case .orangeGrove: offset = SIMD2(130, 90)
            case .appleOrchard: offset = SIMD2(-140, 80)
            case .grapeVineyard: offset = SIMD2(50, -150)
            case .citrusMix: offset = SIMD2(-90, -140)
            case .orchardBlend: offset = SIMD2(150, -30)
            case .fruitSalad: offset = SIMD2(50, -160)
            // Fruit City sits on the south rim — offset north / inland.
            case .fruitCity: offset = SIMD2(80, 160)
            case .berryHollow, .jamVault: offset = .zero
            }
            return clamp(SIMD2(p.x + offset.x, p.y + offset.y))
        }
    }

    var loot: CaveLootKind {
        switch self {
        case .bananaPatch: .lemon
        case .orangeGrove, .citrusMix: .zombiePack
        case .appleOrchard, .orchardBlend: .lemon
        case .grapeVineyard: .nukeToken
        case .fruitSalad: .peelPack
        case .fruitCity: .nukeToken
        case .berryHollow, .jamVault: .raspberryBrigade
        }
    }

    var lootLabel: String {
        switch loot {
        case .zombiePack: "FLIP ENEMY PACK"
        case .lemon: "CITRUS SKY CRUISER"
        case .nukeToken: "BIG SHOT"
        case .peelPack: "PEEL PACK"
        case .raspberryBrigade: "RASPBERRY BRIGADE"
        }
    }

    var takeBanner: String {
        switch loot {
        case .zombiePack: "+3 FLIP ENEMY"
        case .lemon: "YOU GET A CRUISER"
        case .nukeToken: "BIG BANANA SHOT ADDED"
        case .peelPack: "+\(MissionConfig.grenadeAmmoCaveReward) PEELS"
        case .raspberryBrigade: "WELCOME, RASPBERRY BRIGADE"
        }
    }
}

/// Compact rock door outside + Zelda shop-cave interior (TAKE / LEAVE).
enum CaveBuilder {
    static let interiorOrigin = SIMD3<Float>(0, 900, 0)
    static let zombiePackReward = 3
    /// Permanent raspberry warships — mirrors `MissionConfig.raspberryBrigadeCount`.
    static var raspberryBrigadeReward: Int { MissionConfig.raspberryBrigadeCount }
    /// Extra peels — mirrors `MissionConfig.grenadeAmmoCaveReward`.
    static var peelPackReward: Int { MissionConfig.grenadeAmmoCaveReward }

    /// Prize sits mid-room; camera looks in from the doorway (bottom of the black room).
    static let prizeLocal = SIMD3<Float>(0, 0.35, -1.4)
    static let cameraLocal = SIMD3<Float>(0, 1.35, 3.6)
    static let lookAtLocal = SIMD3<Float>(0, 0.55, -1.0)

    /// World footprint for collision (matches visual mound).
    static let mouthHalfW: Float = 6.0
    static let mouthHalfD: Float = 5.5
    static let mouthHeight: Float = 8.0

    // MARK: - Overworld golden hut + door

    static func makeMouth(site: CaveSite, groundY: Float) -> SCNNode {
        let root = SCNNode()
        root.name = "caveMouth"
        root.simdPosition = SIMD3(site.mouthXZ.x, groundY, site.mouthXZ.y)
        // Compact golden shrine — readable from mid-range, not mothership-scale.
        root.scale = SCNVector3(2.05, 2.05, 2.05)

        let gold = goldMaterial(palette.goldBright, metalness: 0.92, roughness: 0.28, emit: 0.22)
        let bronze = goldMaterial(palette.goldDark, metalness: 0.88, roughness: 0.38, emit: 0.1)
        let trim = goldMaterial(palette.goldHot, metalness: 0.95, roughness: 0.18, emit: 0.45)

        // Compact angular hut with a clear +Z door.
        let slabs: [(Float, Float, Float, Float, Float, Float, Float, Float, Float)] = [
            (-1.6, 1.0, -0.2, 1.5, 2.2, 2.4, 0.1, 0.08, -0.04),
            (1.6, 1.0, -0.2, 1.5, 2.2, 2.4, -0.1, -0.08, 0.04),
            (0.0, 1.2, -1.5, 2.8, 2.6, 1.6, 0.05, 0.1, 0),
            (0.0, 2.35, 0.15, 2.6, 1.0, 2.0, 0, 0.15, 0),
            (-0.95, 1.1, 1.15, 0.55, 2.2, 0.7, 0.04, 0, 0),
            (0.95, 1.1, 1.15, 0.55, 2.2, 0.7, -0.04, 0, 0),
            (0.0, 0.2, 1.35, 1.9, 0.4, 0.7, 0, 0.04, 0),
            (-1.9, 0.55, 0.6, 0.9, 1.1, 1.1, 0.4, 0.15, 0.08),
            (1.9, 0.55, 0.6, 0.9, 1.1, 1.1, -0.4, -0.15, -0.08),
        ]
        for (i, c) in slabs.enumerated() {
            let g = SCNBox(width: 1, height: 1, length: 1, chamferRadius: 0.02)
            let mat: SCNMaterial
            switch i % 3 {
            case 0: mat = bronze
            case 1: mat = gold
            default: mat = trim
            }
            g.materials = [mat]
            let n = SCNNode(geometry: g)
            n.position = SCNVector3(c.0, c.1, c.2)
            n.scale = SCNVector3(c.3, c.4, c.5)
            n.eulerAngles = SCNVector3(c.7, c.6, c.8)
            n.castsShadow = true
            root.addChildNode(n)
        }

        // Gold doorframe lip around the black mouth.
        let frame = SCNBox(width: 1.7, height: 2.2, length: 0.22, chamferRadius: 0.03)
        frame.materials = [trim]
        let frameNode = SCNNode(geometry: frame)
        frameNode.position = SCNVector3(0, 1.05, 1.28)
        root.addChildNode(frameNode)

        let door = SCNBox(width: 1.25, height: 1.85, length: 0.12, chamferRadius: 0)
        let doorMat = SCNMaterial()
        doorMat.lightingModel = .constant
        doorMat.diffuse.contents = NSColor.black
        door.materials = [doorMat]
        let doorNode = SCNNode(geometry: door)
        doorNode.name = "caveDoor"
        doorNode.position = SCNVector3(0, 1.05, 1.42)
        doorNode.castsShadow = false
        root.addChildNode(doorNode)

        // Soft gold under-glow so they catch the eye without shouting.
        let glow = SCNNode()
        glow.light = SCNLight()
        glow.light?.type = .omni
        glow.light?.color = NSColor(calibratedRed: 1.0, green: 0.78, blue: 0.25, alpha: 1)
        glow.light?.intensity = 180
        glow.light?.attenuationEndDistance = 28
        glow.position = SCNVector3(0, 2.0, 0.4)
        root.addChildNode(glow)

        return root
    }

    static func mouthSolid(site: CaveSite, groundY: Float) -> TerrainSolid {
        TerrainSolid(
            x: site.mouthXZ.x,
            z: site.mouthXZ.y,
            bottom: groundY,
            top: groundY + mouthHeight,
            halfW: mouthHalfW,
            halfD: mouthHalfD,
            yaw: 0
        )
    }

    // MARK: - Zelda shop-cave: rock border + black room + prize

    static func makeInterior(site: CaveSite) -> SCNNode {
        let root = SCNNode()
        root.name = "caveInterior"
        root.simdPosition = interiorOrigin

        let rock = stoneMaterial(palette.zeldaRock, roughness: 0.9)
        let black = SCNMaterial()
        black.lightingModel = .constant
        black.diffuse.contents = NSColor.black

        // Black floor of the shop room.
        let floor = SCNBox(width: 7.2, height: 0.12, length: 8.0, chamferRadius: 0)
        floor.materials = [black]
        let floorNode = SCNNode(geometry: floor)
        floorNode.position = SCNVector3(0, -0.06, 0)
        root.addChildNode(floorNode)

        // Brown rock walls — Zelda border around the black void.
        func rockWall(_ w: CGFloat, _ h: CGFloat, _ l: CGFloat, at: SCNVector3) {
            let g = SCNBox(width: w, height: h, length: l, chamferRadius: 0)
            g.materials = [rock]
            let n = SCNNode(geometry: g)
            n.position = at
            root.addChildNode(n)
        }
        // Outer frame
        rockWall(9.2, 3.4, 0.7, at: SCNVector3(0, 1.6, -4.4))
        rockWall(0.7, 3.4, 8.0, at: SCNVector3(-4.6, 1.6, 0))
        rockWall(0.7, 3.4, 8.0, at: SCNVector3(4.6, 1.6, 0))
        // Ceiling band
        rockWall(9.2, 0.55, 9.4, at: SCNVector3(0, 3.5, 0))
        // Near wall with door gap (camera enters from +Z)
        rockWall(3.2, 3.4, 0.7, at: SCNVector3(-3.0, 1.6, 4.4))
        rockWall(3.2, 3.4, 0.7, at: SCNVector3(3.0, 1.6, 4.4))
        rockWall(2.8, 1.0, 0.7, at: SCNVector3(0, 2.9, 4.4))

        // Twin torch glow (Zelda shop fires).
        for x in [-1.8 as CGFloat, 1.8] {
            let flame = SCNSphere(radius: 0.18)
            let fm = SCNMaterial()
            fm.lightingModel = .constant
            fm.diffuse.contents = NSColor(calibratedRed: 1, green: 0.45, blue: 0.1, alpha: 1)
            fm.emission.contents = NSColor(calibratedRed: 1, green: 0.55, blue: 0.15, alpha: 1)
            fm.emission.intensity = 1.4
            flame.materials = [fm]
            let fn = SCNNode(geometry: flame)
            fn.position = SCNVector3(x, 1.55, -2.2)
            root.addChildNode(fn)

            let light = SCNNode()
            light.light = SCNLight()
            light.light?.type = .omni
            light.light?.intensity = 280
            light.light?.color = NSColor(calibratedRed: 1, green: 0.55, blue: 0.2, alpha: 1)
            light.light?.attenuationEndDistance = 6
            light.position = SCNVector3(x, 1.7, -2.0)
            root.addChildNode(light)
        }

        let prize = makePrize(site.loot)
        prize.name = "cavePrize"
        prize.position = SCNVector3(
            CGFloat(prizeLocal.x),
            CGFloat(prizeLocal.y),
            CGFloat(prizeLocal.z)
        )
        root.addChildNode(prize)
        // Still — no spin.

        return root
    }

    private static func makePrize(_ kind: CaveLootKind) -> SCNNode {
        makeShopPrize(kind)
    }

    /// Shop props — real in-game meshes, half the old ~300px presence.
    static func makeShopPrize(_ kind: CaveLootKind) -> SCNNode {
        switch kind {
        case .zombiePack:
            return makeZombiePackPrize()
        case .lemon:
            let cruiser = FruitTankBuilder.make(.lemon)
            cruiser.name = "citrusSkyCruiserPrize"
            cruiser.scale = SCNVector3(0.38, 0.38, 0.38)
            prepareShopPrizeSurfaceLook(cruiser)
            return cruiser
        case .nukeToken:
            // Same Meshy banana as peel / bomb shots — half the old shop scale (1.6 → 0.8).
            let banana = BananaShotLoader.make(scale: 0.8)
            banana.name = "bigShotPrize"
            prepareShopPrizeSurfaceLook(banana)
            return banana
        case .peelPack:
            // Small peel pile — three Meshy bananas.
            let root = SCNNode()
            root.name = "peelPackPrize"
            for i in 0..<3 {
                let b = BananaShotLoader.make(scale: 0.55)
                let a = Float(i) * 0.7 - 0.7
                b.simdPosition = SIMD3(a * 0.35, Float(i) * 0.12, a * 0.1)
                b.eulerAngles.y = CGFloat(a)
                root.addChildNode(b)
            }
            prepareShopPrizeSurfaceLook(root)
            return root
        case .raspberryBrigade:
            let berry = FruitTankBuilder.make(.raspberry)
            berry.name = "raspberryBrigadePrize"
            berry.scale = SCNVector3(0.34, 0.34, 0.34)
            prepareShopPrizeSurfaceLook(berry)
            return berry
        }
    }

    /// Shop prizes share Meshy templates with the overworld — copy mats, keep outdoor PBR look.
    private static func prepareShopPrizeSurfaceLook(_ root: SCNNode) {
        root.enumerateHierarchy { node, _ in
            guard let geo = node.geometry else { return }
            let copies: [SCNMaterial] = geo.materials.map { src in
                let mat = (src.copy() as? SCNMaterial) ?? SCNMaterial()
                mat.lightingModel = .physicallyBased
                mat.fillMode = .fill
                mat.isDoubleSided = true
                // Match EnemyModelLoader outdoor peel — tiny lift, no projectile glow.
                if mat.metalness.contents == nil {
                    mat.metalness.contents = NSNumber(value: 0.08)
                } else if let n = mat.metalness.contents as? NSNumber, n.floatValue > 0.28 {
                    mat.metalness.contents = NSNumber(value: 0.22)
                }
                if mat.roughness.contents == nil {
                    mat.roughness.contents = NSNumber(value: 0.55)
                }
                if let diff = mat.diffuse.contents {
                    mat.emission.contents = diff
                    mat.emission.intensity = 0.12
                } else {
                    mat.emission.contents = nil
                    mat.emission.intensity = 0
                }
                mat.multiply.contents = nil
                return mat
            }
            geo.materials = copies
        }
    }

    /// Category bit so cave prizes only see the soft shop lights (not the world sun).
    static let shopPrizeLightCategory = 1 << 5

    static func tagShopPrizeLighting(_ root: SCNNode) {
        root.enumerateHierarchy { node, _ in
            node.categoryBitMask = shopPrizeLightCategory
        }
    }

    /// True when the cave HUD punches a hole and the prize rides the camera.
    static func usesFloatingShopPrize(_ kind: CaveLootKind) -> Bool {
        switch kind {
        case .nukeToken, .peelPack, .lemon, .raspberryBrigade: true
        case .zombiePack: false
        }
    }

    /// Unused for shop display — zombie pack is flat HUD spheres.
    private static func makeZombiePackPrize() -> SCNNode {
        let root = SCNNode()
        root.name = "zombiePackPrize"
        let green = NSColor(calibratedRed: 0.25, green: 0.95, blue: 0.35, alpha: 1)
        for i in 0..<3 {
            let g = SCNSphere(radius: 0.14)
            g.segmentCount = 16
            let m = SCNMaterial()
            m.lightingModel = .constant
            m.diffuse.contents = green
            m.emission.contents = green
            m.emission.intensity = 0.7
            g.materials = [m]
            let n = SCNNode(geometry: g)
            let ang = Float(i) / 3 * (.pi * 2) - .pi / 2
            n.position = SCNVector3(sin(ang) * 0.28, cos(ang) * 0.1, 0)
            root.addChildNode(n)
        }
        return root
    }

    private enum palette {
        static let goldBright = NSColor(calibratedRed: 0.92, green: 0.72, blue: 0.22, alpha: 1)
        static let goldDark = NSColor(calibratedRed: 0.55, green: 0.38, blue: 0.12, alpha: 1)
        static let goldHot = NSColor(calibratedRed: 1.0, green: 0.84, blue: 0.35, alpha: 1)
        /// NES Zelda shop-wall brown (interior only).
        static let zeldaRock = NSColor(calibratedRed: 0.55, green: 0.32, blue: 0.14, alpha: 1)
    }

    private static func goldMaterial(
        _ color: NSColor,
        metalness: Float,
        roughness: Float,
        emit: CGFloat
    ) -> SCNMaterial {
        let m = SCNMaterial()
        m.lightingModel = .physicallyBased
        m.diffuse.contents = color
        m.metalness.contents = NSNumber(value: metalness)
        m.roughness.contents = NSNumber(value: roughness)
        m.emission.contents = color
        m.emission.intensity = emit
        return m
    }

    private static func stoneMaterial(_ color: NSColor, roughness: Float) -> SCNMaterial {
        let m = SCNMaterial()
        m.lightingModel = .physicallyBased
        m.diffuse.contents = color
        m.roughness.contents = NSNumber(value: roughness)
        m.metalness.contents = NSNumber(value: 0.04)
        return m
    }
}
