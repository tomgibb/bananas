import AppKit
import SceneKit
import simd

enum UnitFaction {
    case friendly
    case enemy
}

/// Funky Parliament mothership paint / glow for recyclers.
enum MothershipTheme: CaseIterable {
    case banana
    case orange
    case apple
    case grape
    case citrus
    case blend
    case salad

    var primaryGlow: NSColor {
        switch self {
        case .banana: NSColor(calibratedRed: 1.0, green: 0.84, blue: 0.12, alpha: 1)
        case .orange: NSColor(calibratedRed: 1.0, green: 0.45, blue: 0.08, alpha: 1)
        case .apple: NSColor(calibratedRed: 0.92, green: 0.12, blue: 0.14, alpha: 1)
        case .grape: NSColor(calibratedRed: 0.55, green: 0.18, blue: 0.72, alpha: 1)
        case .citrus: NSColor(calibratedRed: 1.0, green: 0.55, blue: 0.12, alpha: 1)
        case .blend: NSColor(calibratedRed: 0.75, green: 0.15, blue: 0.45, alpha: 1)
        case .salad: NSColor(calibratedRed: 0.95, green: 0.7, blue: 0.2, alpha: 1)
        }
    }

    /// Per-pod glow colors (four peripheral spheres).
    var sphereGlows: [NSColor] {
        switch self {
        case .banana:
            let y = primaryGlow
            return [y, y, y, y]
        case .orange:
            let o = primaryGlow
            return [o, o, o, o]
        case .apple:
            let r = primaryGlow
            return [r, r, r, r]
        case .grape:
            let g = primaryGlow
            return [g, g, g, g]
        case .citrus:
            return [
                NSColor(calibratedRed: 1.0, green: 0.45, blue: 0.08, alpha: 1),
                NSColor(calibratedRed: 0.92, green: 0.12, blue: 0.14, alpha: 1),
                NSColor(calibratedRed: 1.0, green: 0.45, blue: 0.08, alpha: 1),
                NSColor(calibratedRed: 0.92, green: 0.12, blue: 0.14, alpha: 1),
            ]
        case .blend:
            return [
                NSColor(calibratedRed: 0.92, green: 0.12, blue: 0.14, alpha: 1),
                NSColor(calibratedRed: 0.55, green: 0.18, blue: 0.72, alpha: 1),
                NSColor(calibratedRed: 0.92, green: 0.12, blue: 0.14, alpha: 1),
                NSColor(calibratedRed: 0.55, green: 0.18, blue: 0.72, alpha: 1),
            ]
        case .salad:
            return [
                NSColor(calibratedRed: 1.0, green: 0.84, blue: 0.12, alpha: 1),
                NSColor(calibratedRed: 1.0, green: 0.45, blue: 0.08, alpha: 1),
                NSColor(calibratedRed: 0.92, green: 0.12, blue: 0.14, alpha: 1),
                NSColor(calibratedRed: 0.55, green: 0.18, blue: 0.72, alpha: 1),
            ]
        }
    }

    var pipColor: NSColor { primaryGlow }
}

/// Six far-spaced Instant Action pads on the big map.
enum AssaultPad: Int, CaseIterable {
    case orangeGrove = 0
    case appleOrchard = 1
    case grapeVineyard = 2
    case citrusMix = 3
    case orchardBlend = 4
    case fruitSalad = 5

    var xz: SIMD2<Float> {
        switch self {
        case .orangeGrove: SIMD2(-930, -60)
        case .appleOrchard: SIMD2(960, -30)
        case .grapeVineyard: SIMD2(-630, 720)
        case .citrusMix: SIMD2(690, 750)
        case .orchardBlend: SIMD2(-840, 390)
        case .fruitSalad: SIMD2(30, 960)
        }
    }

    var displayName: String {
        switch self {
        case .orangeGrove: "ORANGE GROVE"
        case .appleOrchard: "APPLE ORCHARD"
        case .grapeVineyard: "GRAPE VINEYARD"
        case .citrusMix: "CITRUS MIX"
        case .orchardBlend: "ORCHARD BLEND"
        case .fruitSalad: "FRUIT SALAD"
        }
    }

    var mothershipTheme: MothershipTheme {
        switch self {
        case .orangeGrove: .orange
        case .appleOrchard: .apple
        case .grapeVineyard: .grape
        case .citrusMix: .citrus
        case .orchardBlend: .blend
        case .fruitSalad: .salad
        }
    }

    /// What this pad builds / garrisons.
    var garrisonKinds: [FruitKind] {
        switch self {
        case .orangeGrove: [.orange]
        case .appleOrchard: [.apple]
        case .grapeVineyard: [.grape]
        case .citrusMix: [.orange, .apple]
        case .orchardBlend: [.apple, .grape]
        case .fruitSalad: [.orange, .apple, .grape]
        }
    }

    var recyclerHP: Float {
        switch self {
        case .orangeGrove: 480
        case .appleOrchard: 560
        case .grapeVineyard: 680
        case .citrusMix: 860
        case .orchardBlend: 1100
        case .fruitSalad: 1450
        }
    }

    var towerCount: Int {
        switch self {
        case .orangeGrove: 2
        case .appleOrchard: 2
        case .grapeVineyard: 3
        case .citrusMix: 3
        case .orchardBlend: 4
        case .fruitSalad: 5
        }
    }

    var initialGarrison: Int {
        switch self {
        case .orangeGrove: 3
        case .appleOrchard: 3
        case .grapeVineyard: 4
        case .citrusMix: 5
        case .orchardBlend: 6
        case .fruitSalad: 7
        }
    }

    var liveCap: Int { initialGarrison }

    var reinforceReserve: Int {
        switch self {
        case .orangeGrove: 4
        case .appleOrchard: 4
        case .grapeVineyard: 6
        case .citrusMix: 8
        case .orchardBlend: 10
        case .fruitSalad: 12
        }
    }

    var garrisonCap: Int { liveCap }

    var spawnInterval: Float {
        switch self {
        case .orangeGrove: 12
        case .appleOrchard: 11
        case .grapeVineyard: 9.5
        case .citrusMix: 8
        case .orchardBlend: 6.5
        case .fruitSalad: 5.5
        }
    }

    var unitScale: Float {
        switch self {
        case .orangeGrove: 2.0
        case .appleOrchard: 2.1
        case .grapeVineyard: 2.25
        case .citrusMix: 2.4
        case .orchardBlend: 2.65
        case .fruitSalad: 3.0
        }
    }

    var menace: Int { rawValue }

    var towerFireInterval: Float {
        switch self {
        case .orangeGrove: 1.55
        case .appleOrchard: 1.45
        case .grapeVineyard: 1.3
        case .citrusMix: 1.15
        case .orchardBlend: 0.95
        case .fruitSalad: 0.85
        }
    }

    var towerHeatPerShot: Float {
        switch self {
        case .orangeGrove: 0.34
        case .appleOrchard: 0.32
        case .grapeVineyard: 0.28
        case .citrusMix: 0.26
        case .orchardBlend: 0.22
        case .fruitSalad: 0.18
        }
    }

    var towerFireMax: Float {
        MissionConfig.towerFireMax + Float(menace) * 14
    }

    var destroyedBanner: String {
        "\(displayName) DESTROYED"
    }
}

/// BZ98 recyclers as funky Parliament motherships + gun towers.
enum BaseBuilder {
    static let homeXZ = SIMD2<Float>(0, -840)
    /// Legacy alias: hardest pad.
    static var enemyXZ: SIMD2<Float> { AssaultPad.fruitSalad.xz }

    static var enemyPads: [SIMD2<Float>] {
        AssaultPad.allCases.map(\.xz)
    }

    static func makeRecycler(faction: UnitFaction, theme: MothershipTheme? = nil) -> SCNNode {
        let resolved: MothershipTheme
        if let theme {
            resolved = theme
        } else {
            resolved = faction == .friendly ? .banana : .orange
        }
        let node: SCNNode
        if let imported = EnemyModelLoader.loadBase() {
            node = finishImportedMothership(imported, theme: resolved)
        } else {
            node = makeMothership(theme: resolved)
            attachSniperOrbs(to: node, theme: resolved)
        }
        return node
    }

    /// Four small disco balls floating clearly above the recycler roof (sniper targets).
    static func attachSniperOrbs(to root: SCNNode, theme: MothershipTheme) {
        root.enumerateHierarchy { node, _ in
            if node.name?.hasPrefix("sniperOrb") == true || node.name?.hasPrefix("themeAccent") == true {
                node.removeFromParentNode()
            }
        }

        let glows = theme.sphereGlows
        guard !glows.isEmpty else { return }

        // High above the hull — tight cluster of small disco balls.
        let topY: Float = 10.2
        let spread: Float = 1.35
        let spots: [(Float, Float)] = [
            (spread, 0),
            (-spread, 0),
            (0, spread),
            (0, -spread),
        ]
        let ballR: CGFloat = 0.42

        for (i, xz) in spots.enumerated() {
            let soft = glows[i % glows.count].blended(withFraction: 0.35, of: .white) ?? glows[i % glows.count]
            let pod = SCNNode()
            pod.name = "sniperOrb\(i)"
            pod.position = SCNVector3(xz.0, topY, xz.1)

            // Short stem down to the roof.
            let stem = SCNCylinder(radius: 0.05, height: 1.5)
            let stemMat = SCNMaterial()
            stemMat.lightingModel = .physicallyBased
            stemMat.diffuse.contents = NSColor(calibratedWhite: 0.15, alpha: 1)
            stemMat.metalness.contents = NSNumber(value: 0.8)
            stemMat.roughness.contents = NSNumber(value: 0.3)
            stem.materials = [stemMat]
            let stemNode = SCNNode(geometry: stem)
            stemNode.position = SCNVector3(0, -0.75, 0)
            pod.addChildNode(stemNode)

            // Faceted disco shell — bright + constant so it never washes out.
            let shell = SCNSphere(radius: ballR)
            shell.segmentCount = 8
            let chrome = SCNMaterial()
            chrome.lightingModel = .constant
            chrome.diffuse.contents = soft
            chrome.emission.contents = soft
            chrome.emission.intensity = 1.8
            shell.materials = [chrome]
            pod.addChildNode(SCNNode(geometry: shell))

            let halo = SCNSphere(radius: ballR * 1.35)
            halo.segmentCount = 8
            let haloMat = SCNMaterial()
            haloMat.lightingModel = .constant
            haloMat.diffuse.contents = soft.withAlphaComponent(0.25)
            haloMat.emission.contents = soft
            haloMat.emission.intensity = 0.6
            haloMat.transparency = 0.65
            haloMat.writesToDepthBuffer = false
            halo.materials = [haloMat]
            pod.addChildNode(SCNNode(geometry: halo))

            root.addChildNode(pod)

            let spin = SCNAction.repeatForever(.rotateBy(x: 0, y: 2.2, z: 0, duration: 1.4))
            pod.runAction(spin)
        }
    }

    /// Marks an orb destroyed. Caller removes it after the explosion FX.
    static func destroySniperOrb(_ orb: SCNNode) {
        guard orb.name?.hasPrefix("sniperOrb") == true else { return }
        guard orb.name?.hasSuffix("Spent") != true else { return }
        orb.removeAllActions()
        orb.name = "sniperOrbSpent"
    }

    static func liveSniperOrbs(on root: SCNNode) -> [SCNNode] {
        (0..<4).compactMap { root.childNode(withName: "sniperOrb\($0)", recursively: true) }
    }

    /// Theme the Meshy disco starship, attach turret/accents, idle bob.
    private static func finishImportedMothership(_ root: SCNNode, theme: MothershipTheme) -> SCNNode {
        root.name = "recycler"
        // Loader already fits to ~12 units; nudge up so pads read as bases.
        root.scale = SCNVector3(1.35, 1.35, 1.35)
        ensureRecyclerTurret(on: root, theme: theme)
        attachSniperOrbs(to: root, theme: theme)

        // Bob the visual mesh (not the root, so world XZ stays put for AI).
        if let visual = root.childNode(withName: "importedVisual", recursively: false)
            ?? root.childNodes.first
        {
            visual.removeAllActions()
            let bob = SCNAction.repeatForever(.sequence([
                .moveBy(x: 0, y: 0.4, z: 0, duration: 1.9),
                .moveBy(x: 0, y: -0.4, z: 0, duration: 1.9),
            ]))
            bob.timingMode = .easeInEaseOut
            visual.runAction(bob)
        }
        return root
    }

    private static func ensureRecyclerTurret(on root: SCNNode, theme: MothershipTheme) {
        if root.childNode(withName: "recyclerTurret", recursively: true) != nil { return }
        let (minB, maxB) = root.boundingBox
        let topY = maxB.y
        let midX = (minB.x + maxB.x) * 0.5
        let midZ = (minB.z + maxB.z) * 0.5

        let turret = SCNNode()
        turret.name = "recyclerTurret"
        turret.position = SCNVector3(midX, topY * 0.85, midZ)

        if let cannon = EnemyModelLoader.loadCannon() {
            // Compact neon cannon on the mothership roof.
            for child in cannon.childNodes {
                child.removeFromParentNode()
                turret.addChildNode(child)
            }
            turret.scale = SCNVector3(0.85, 0.85, 0.85)
            let (cMin, cMax) = turret.boundingBox
            let gun = SCNNode()
            gun.name = "towerGun"
            gun.position = SCNVector3(0, (cMin.y + cMax.y) * 0.55, cMax.z + 0.1)
            turret.addChildNode(gun)
        } else {
            let head = SCNBox(width: 0.9, height: 0.35, length: 1.1, chamferRadius: 0.05)
            head.materials = [armorMat(theme.primaryGlow.blended(withFraction: 0.5, of: NSColor.black) ?? theme.primaryGlow)]
            turret.addChildNode(SCNNode(geometry: head))
            let barrel = SCNCylinder(radius: 0.08, height: 1.5)
            barrel.materials = [chromeMat()]
            let gun = SCNNode(geometry: barrel)
            gun.name = "towerGun"
            gun.eulerAngles.x = .pi / 2
            gun.position = SCNVector3(0, 0, 0.95)
            turret.addChildNode(gun)
        }
        root.addChildNode(turret)
    }

    static func makeGunTower(faction: UnitFaction, theme: MothershipTheme = .orange) -> SCNNode {
        if let imported = EnemyModelLoader.loadCannon() {
            return finishImportedTower(imported, theme: theme, rootScale: 3.1)
        }
        return makeProceduralGunTower(theme: theme)
    }

    /// Tall disco-beacon turret — large grounded Meshy beacon, no stalk.
    static func makeDiscoBeaconTower(theme: MothershipTheme = .orange) -> SCNNode {
        if let imported = EnemyModelLoader.loadDiscoCannon() {
            return finishImportedTower(imported, theme: theme, rootScale: 3.0)
        }
        // Fallback: oversized procedural tower, still grounded (no pole).
        let tower = makeProceduralGunTower(theme: theme)
        tower.scale = SCNVector3(3, 3, 3)
        return tower
    }

    /// Meshy neon signal cannon on a yaw pivot (`towerHead`) + muzzle marker (`towerGun`).
    private static func finishImportedTower(
        _ imported: SCNNode,
        theme: MothershipTheme,
        rootScale: Float
    ) -> SCNNode {
        let root = SCNNode()
        root.name = "tower"

        let head = SCNNode()
        head.name = "towerHead"
        // Lift visual children onto the aim pivot.
        for child in imported.childNodes {
            child.removeFromParentNode()
            head.addChildNode(child)
        }
        root.addChildNode(head)

        let (minB, maxB) = head.boundingBox
        let midY = (minB.y + maxB.y) * 0.55
        let muzzleZ = maxB.z + 0.15
        let gun = SCNNode()
        gun.name = "towerGun"
        gun.position = SCNVector3(0, midY, muzzleZ)
        head.addChildNode(gun)

        // Soft theme lamp above the barrel so pads stay readable at range.
        let lamp = SCNSphere(radius: 0.12)
        lamp.materials = [glowMat(theme.primaryGlow.blended(withFraction: 0.4, of: .white) ?? theme.primaryGlow, intensity: 0.45)]
        let lampNode = SCNNode(geometry: lamp)
        lampNode.position = SCNVector3(0, maxB.y + 0.25, 0)
        lampNode.opacity = 0.75
        head.addChildNode(lampNode)

        root.scale = SCNVector3(rootScale, rootScale, rootScale)
        return root
    }

    private static func makeProceduralGunTower(theme: MothershipTheme) -> SCNNode {
        let root = SCNNode()
        root.name = "tower"

        let armor = armorMat(theme.primaryGlow.blended(withFraction: 0.55, of: NSColor.black) ?? theme.primaryGlow)
        let plate = chromeMat()

        let bunker = SCNCylinder(radius: 1.35, height: 0.7)
        bunker.materials = [plate]
        let bunkerNode = SCNNode(geometry: bunker)
        bunkerNode.position = SCNVector3(0, 0.35, 0)
        root.addChildNode(bunkerNode)

        let skirt = SCNCylinder(radius: 1.55, height: 0.22)
        skirt.materials = [armor]
        let skirtNode = SCNNode(geometry: skirt)
        skirtNode.position = SCNVector3(0, 0.12, 0)
        root.addChildNode(skirtNode)

        let stem = SCNCylinder(radius: 0.34, height: 2.7)
        stem.materials = [armor]
        let stemNode = SCNNode(geometry: stem)
        stemNode.position = SCNVector3(0, 1.8, 0)
        root.addChildNode(stemNode)

        let collar = SCNSphere(radius: 0.55)
        collar.segmentCount = 18
        collar.materials = [plate]
        let collarNode = SCNNode(geometry: collar)
        collarNode.position = SCNVector3(0, 3.05, 0)
        collarNode.scale = SCNVector3(1.15, 0.55, 1.15)
        root.addChildNode(collarNode)

        let head = SCNSphere(radius: 0.72)
        head.segmentCount = 20
        head.materials = [armor]
        let headNode = SCNNode(geometry: head)
        headNode.name = "towerHead"
        headNode.position = SCNVector3(0, 3.4, 0)
        headNode.scale = SCNVector3(1.15, 0.78, 1.25)
        root.addChildNode(headNode)

        let barrel = SCNCylinder(radius: 0.09, height: 1.85)
        barrel.materials = [plate]
        let gun = SCNNode(geometry: barrel)
        gun.name = "towerGun"
        gun.eulerAngles.x = .pi / 2
        gun.position = SCNVector3(0, 3.4, 1.15)
        root.addChildNode(gun)

        let muzzle = SCNSphere(radius: 0.12)
        muzzle.materials = [plate]
        let muzzleNode = SCNNode(geometry: muzzle)
        muzzleNode.position = SCNVector3(0, 3.4, 2.05)
        root.addChildNode(muzzleNode)

        let lamp = SCNSphere(radius: 0.1)
        lamp.materials = [glowMat(theme.primaryGlow)]
        let lampNode = SCNNode(geometry: lamp)
        lampNode.position = SCNVector3(0, 4.0, 0)
        root.addChildNode(lampNode)

        root.scale = SCNVector3(1.35, 1.35, 1.35)
        return root
    }

    /// Parliament mothership silhouette — faceted saucer, skirt, four glowing pods.
    private static func makeMothership(theme: MothershipTheme) -> SCNNode {
        let root = SCNNode()
        root.name = "recycler"

        let rig = SCNNode()
        rig.name = "mothershipRig"

        let chrome = chromeMat()
        let dark = armorMat(NSColor(calibratedWhite: 0.08, alpha: 1))
        let trim = armorMat(theme.primaryGlow.blended(withFraction: 0.4, of: NSColor.black) ?? theme.primaryGlow)

        // Landing pad / underbelly plate
        let pad = SCNCylinder(radius: 5.8, height: 0.35)
        pad.materials = [dark]
        let padNode = SCNNode(geometry: pad)
        padNode.position = SCNVector3(0, 0.2, 0)
        rig.addChildNode(padNode)

        // Faceted conical saucer body (stacked tapered cylinders / cones)
        let lower = SCNCone(topRadius: 4.2, bottomRadius: 5.4, height: 1.4)
        lower.materials = [chrome]
        let lowerNode = SCNNode(geometry: lower)
        lowerNode.position = SCNVector3(0, 1.1, 0)
        rig.addChildNode(lowerNode)

        let mid = SCNCone(topRadius: 2.4, bottomRadius: 4.2, height: 2.2)
        mid.materials = [chrome]
        let midNode = SCNNode(geometry: mid)
        midNode.position = SCNVector3(0, 2.9, 0)
        midNode.name = "saucerMid"
        rig.addChildNode(midNode)

        let tip = SCNCone(topRadius: 0.25, bottomRadius: 2.4, height: 2.0)
        tip.materials = [chrome]
        let tipNode = SCNNode(geometry: tip)
        tipNode.position = SCNVector3(0, 5.0, 0)
        rig.addChildNode(tipNode)

        // Jagged skirt panels
        for i in 0..<10 {
            let ang = Float(i) / 10 * (.pi * 2)
            let panel = SCNBox(width: 1.35, height: 0.12, length: 1.9, chamferRadius: 0.02)
            panel.materials = [i % 2 == 0 ? trim : chrome]
            let p = SCNNode(geometry: panel)
            p.position = SCNVector3(sin(ang) * 4.6, 0.55, cos(ang) * 4.6)
            p.eulerAngles.y = CGFloat(ang)
            p.eulerAngles.x = 0.55
            p.name = "skirt\(i)"
            rig.addChildNode(p)
        }

        // Dark portholes on mid cone
        for i in 0..<4 {
            let ang = Float(i) / 4 * (.pi * 2) + 0.4
            let port = SCNSphere(radius: 0.38)
            port.materials = [dark]
            let n = SCNNode(geometry: port)
            n.position = SCNVector3(sin(ang) * 2.8, 3.1, cos(ang) * 2.8)
            n.scale = SCNVector3(1.0, 0.7, 0.35)
            n.eulerAngles.y = CGFloat(ang)
            rig.addChildNode(n)
        }

        // Four peripheral glowing spheres on struts
        let glows = theme.sphereGlows
        for i in 0..<4 {
            let ang = Float(i) / 4 * (.pi * 2) + .pi / 4
            let strut = SCNCylinder(radius: 0.08, height: 3.2)
            strut.materials = [chrome]
            let strutNode = SCNNode(geometry: strut)
            strutNode.eulerAngles.z = .pi / 2
            strutNode.eulerAngles.y = CGFloat(ang)
            strutNode.position = SCNVector3(sin(ang) * 3.4, 2.4, cos(ang) * 3.4)
            rig.addChildNode(strutNode)

            let ball = SCNSphere(radius: 0.95)
            ball.segmentCount = 20
            ball.materials = [glowMat(glows[i % glows.count])]
            let ballNode = SCNNode(geometry: ball)
            ballNode.name = "funkPod\(i)"
            ballNode.position = SCNVector3(sin(ang) * 6.6, 2.4, cos(ang) * 6.6)
            rig.addChildNode(ballNode)
        }

        // Under-glow disc
        let under = SCNCylinder(radius: 3.8, height: 0.08)
        under.materials = [glowMat(theme.primaryGlow.withAlphaComponent(0.55))]
        let underNode = SCNNode(geometry: under)
        underNode.name = "underGlow"
        underNode.position = SCNVector3(0, 0.45, 0)
        underNode.opacity = 0.7
        rig.addChildNode(underNode)

        // Slow top turret (keep name for AI)
        let turret = SCNNode()
        turret.name = "recyclerTurret"
        turret.position = SCNVector3(0, 5.6, 0)
        let head = SCNBox(width: 1.1, height: 0.45, length: 1.3, chamferRadius: 0.06)
        head.materials = [trim]
        turret.addChildNode(SCNNode(geometry: head))
        let barrel = SCNCylinder(radius: 0.1, height: 1.8)
        barrel.materials = [dark]
        let gun = SCNNode(geometry: barrel)
        gun.eulerAngles.x = .pi / 2
        gun.position = SCNVector3(0, 0, 1.1)
        turret.addChildNode(gun)
        rig.addChildNode(turret)

        // Beacon tip
        let beacon = SCNSphere(radius: 0.22)
        beacon.materials = [glowMat(theme.primaryGlow)]
        let beaconNode = SCNNode(geometry: beacon)
        beaconNode.position = SCNVector3(0, 6.2, 0)
        rig.addChildNode(beaconNode)

        root.addChildNode(rig)

        // Idle funk bob + sphere pulse
        let bob = SCNAction.repeatForever(.sequence([
            .moveBy(x: 0, y: 0.35, z: 0, duration: 1.8),
            .moveBy(x: 0, y: -0.35, z: 0, duration: 1.8),
        ]))
        bob.timingMode = .easeInEaseOut
        rig.runAction(bob)

        for i in 0..<4 {
            if let pod = rig.childNode(withName: "funkPod\(i)", recursively: false) {
                let pulse = SCNAction.repeatForever(.sequence([
                    .customAction(duration: 0.9) { node, t in
                        let f = Float(t / 0.9)
                        let s = 0.92 + 0.12 * sin(f * .pi)
                        node.scale = SCNVector3(s, s, s)
                        node.opacity = CGFloat(0.75 + 0.25 * sin(f * .pi))
                    },
                    .customAction(duration: 0.9) { node, t in
                        let f = Float(t / 0.9)
                        let s = 1.04 - 0.12 * sin(f * .pi)
                        node.scale = SCNVector3(s, s, s)
                        node.opacity = CGFloat(1.0 - 0.25 * sin(f * .pi))
                    },
                ]))
                pod.runAction(pulse)
            }
        }

        return root
    }

    private static func chromeMat() -> SCNMaterial {
        let m = SCNMaterial()
        m.lightingModel = .physicallyBased
        m.diffuse.contents = NSColor(calibratedWhite: 0.72, alpha: 1)
        m.metalness.contents = NSNumber(value: 0.92)
        m.roughness.contents = NSNumber(value: 0.22)
        m.fillMode = .fill
        return m
    }

    private static func armorMat(_ color: NSColor) -> SCNMaterial {
        let m = SCNMaterial()
        m.lightingModel = .physicallyBased
        m.diffuse.contents = color
        m.metalness.contents = NSNumber(value: 0.45)
        m.roughness.contents = NSNumber(value: 0.42)
        m.fillMode = .fill
        return m
    }

    private static func glowMat(_ color: NSColor, intensity: CGFloat = 0.85) -> SCNMaterial {
        let m = SCNMaterial()
        m.lightingModel = .constant
        m.diffuse.contents = color
        m.emission.contents = color
        m.emission.intensity = intensity
        m.fillMode = .fill
        return m
    }
}

/// Tunable Instant Action numbers in one place.
enum MissionConfig {
    static let worldSize: Float = 2400
    /// Camera far plane — covers a corner-to-corner look across `worldSize`.
    static let viewDistance: Float = 3800
    /// Banana tank cruise, and the double-tap W sprint.
    static let tankSpeed: Float = 16
    static let tankSprintSpeed: Float = 28
    static let maxLives: Int = 3
    static let enemyRecyclerHP: Float = 280
    static let friendlyRecyclerHP: Float = 420
    static let towerHP: Float = 130
    static let tankHP: Float = 40
    static let heavyHP: Float = 60
    static let boltDamage: Float = 6
    /// Neon-cannon disco balls — a notch above fruit-tank bolts.
    static let discoBallDamage: Float = 11
    static let discoBallSpeed: Float = 58
    static let discoBallHitRadius: Float = 0.55
    /// Rosechrome pad turrets — neon pink globs.
    static let pinkGlobDamage: Float = 13
    static let pinkGlobSpeed: Float = 50
    static let pinkGlobHitRadius: Float = 0.72
    /// Grape lobber — slow arcing grape, packs a punch.
    static let grapeLobDamage: Float = 26
    static let grapeLobSpeed: Float = 18
    static let grapeLobGravity: Float = 32
    static let grapeLobCooldown: Float = 3.1
    static let grapeLobHitRadius: Float = 2.4
    /// Player banana / bolt damage vs recyclers (guns chip armor slowly).
    static let recyclerDamageScale: Float = 0.18
    /// Peel grenade damage vs recyclers (a little hungrier than guns).
    static let recyclerGrenadeDamageScale: Float = 1.15
    /// Airstrike keeps full punch vs recyclers.
    static let recyclerAirstrikeDamageScale: Float = 1.0
    /// How far from a pad the player trips the whole garrison.
    static let defenseRadius: Float = 200
    /// Once alerted, how far units may chase from their recycler.
    static let chaseLeash: Float = 230
    static let fireMin: Float = 18
    static let fireMax: Float = 130
    static let towerFireMax: Float = 175
    static let recyclerFireMax: Float = 155
    /// How far gun towers sit from the mothership (pad outskirts).
    static let towerRingRadius: Float = 42
    /// Disco-beacon towers sit a bit farther out on a second ring.
    static let discoTowerRingRadius: Float = 58
    /// Heat drain while a tower is locked out after overheating.
    static let towerHeatCoolRate: Float = 0.42
    /// Idle heat bleed when a tower is not firing.
    static let towerHeatIdleDrain: Float = 0.22
    static let radarRange: Float = 200
    static let serviceRadius: Float = 24
    static let serviceRate: Float = 8
    static let respawnDelay: Float = 2.4
    static let scrapPickupRadius: Float = 2.8
    static let shieldDuration: Float = 30
    static let enemyGarrison = 5
    static let allyGarrison = 3
    /// Player / ally proximity that makes a pad "hot" for reinforcements.
    static let reinforceThreatRadius: Float = 110
    static let cruiseSpeed: Float = 13
    static let heavyCruiseSpeed: Float = 11
    static let hoverCruiseSpeed: Float = 15
    /// Orange ground tanks — faster and slipperier than stock cruise.
    static let orangeCruiseSpeed: Float = 19.5
    static let orangeTurnMult: Float = 1.55
    static let orangeStrafeMult: Float = 2.35
    static let orangeAccel: Float = 5.8
    /// Player twin-gun heat per shot (spray ~2s to lock).
    static let gunHeatPerShot: Float = 0.048
    static let gunHeatCoolRate: Float = 0.38
    static let gunHeatIdleDrain: Float = 0.26
    /// Apple scouts ride higher than the old low hover.
    static let appleHoverAltitude: Float = 2.75
    static let enemyTurnRate: Float = 4.2
    static let jetFuelMax: Float = 1
    static let jetDrain: Float = 0.28
    static let jetRefill: Float = 0.45
    static let jetThrust: Float = 22
    static let jetCeiling: Float = 20
    static let jetBoostImpulse: Float = 14
    static let jetBoostCost: Float = 0.22
    static let enterRange: Float = 12
    /// Distance to reboard the parked banana tank on foot.
    static let boardRange: Float = 8
    /// Walk speed for the spaceman (units/sec).
    static let footSpeed: Float = 7.5
    /// Stand at the cave door to enter (Zelda-style).
    static let caveEnterRadius: Float = 6.5
    /// Caves appear on radar when nearby — mid-range, not map-wide.
    static let caveRadarRange: Float = 210
    /// Sniper zoom FOV, fire rate, and laser magazine.
    static let sniperFOV: Float = 22
    static let sniperCool: Float = 0.85
    static let sniperAmmoMax: Int = 20
    /// Max distance for green reticle / effective laser reach.
    static let sniperMaxRange: Float = 320
    /// Max ray miss to count as an orb hit — must be on the ball itself, not the hull.
    static let sniperOrbHitRadius: Float = 0.7
    /// Scoped look sensitivity (fraction of normal on-foot mouse).
    static let sniperLookScale: Float = 0.42
    /// Damage fraction of max HP dealt for each sniper orb destroyed.
    static let sniperOrbDamageFrac: Float = 1.0 / 12.0
    static let airstrikeHold: Float = 4
    static let airstrikeCooldown: Float = 60
    static let airstrikeInboundDelay: Float = 5
    /// Zombie convert round — slow special that flips fruit tanks.
    static let zombieCooldown: Float = 7
    static let zombieChargesStart: Int = 3
    static let zombieSpeed: Float = 50
    static let zombieLife: Float = 1.6
    /// Radio chatter while the inbound countdown runs. `{n}` → 5…1.
    static var airstrikeInboundCallsign = "BASEPLATE TO BANANA ONE. COMING IN HOT IN {n}"
    static let airstrikeBombs: Int = 5
    static let airstrikeBlast: Float = 55
    static let airstrikeDamageBase: Float = 280
    static let airstrikeDamageFalloff: Float = 320
    /// Peel grenade blast radius (XZ / ground plane).
    static let grenadeBlast: Float = 28
    /// Direct peel AOE damage at ground zero (before recycler scale).
    static let grenadeDamageCore: Float = 55
    static let grenadeDamageFalloff: Float = 40
    /// Shown in title-screen halftone when the player wrecks. Edit freely.
    static var playerDeathMessage = "YOUR WORLD IS OVER."
    static var playerOutOfLivesMessage = "OUT OF LIVES."
    static var playerRecyclerLostMessage = "RECYCLER LOST."
    /// Shown in title-screen halftone when all enemy bases are down. Edit freely.
    static var playerWinMessage = "YOU ARE WIN."
}
