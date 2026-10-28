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
    case watermelon
    case salad
    case fruitCity
    case sentinel

    var primaryGlow: NSColor {
        switch self {
        case .banana: NSColor(calibratedRed: 1.0, green: 0.84, blue: 0.12, alpha: 1)
        case .orange: NSColor(calibratedRed: 1.0, green: 0.45, blue: 0.08, alpha: 1)
        case .apple: NSColor(calibratedRed: 0.92, green: 0.12, blue: 0.14, alpha: 1)
        case .grape: NSColor(calibratedRed: 0.55, green: 0.18, blue: 0.72, alpha: 1)
        case .citrus: NSColor(calibratedRed: 1.0, green: 0.55, blue: 0.12, alpha: 1)
        case .watermelon: NSColor(calibratedRed: 0.28, green: 0.55, blue: 0.22, alpha: 1)
        case .salad: NSColor(calibratedRed: 0.95, green: 0.7, blue: 0.2, alpha: 1)
        case .fruitCity: NSColor(calibratedRed: 0.85, green: 0.35, blue: 0.45, alpha: 1)
        case .sentinel: NSColor(calibratedRed: 0.55, green: 0.72, blue: 0.95, alpha: 1)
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
        case .watermelon:
            let w = primaryGlow
            return [w, w, w, w]
        case .citrus:
            return [
                NSColor(calibratedRed: 1.0, green: 0.45, blue: 0.08, alpha: 1),
                NSColor(calibratedRed: 0.92, green: 0.12, blue: 0.14, alpha: 1),
                NSColor(calibratedRed: 1.0, green: 0.45, blue: 0.08, alpha: 1),
                NSColor(calibratedRed: 0.92, green: 0.12, blue: 0.14, alpha: 1),
            ]
        case .salad:
            return [
                NSColor(calibratedRed: 1.0, green: 0.45, blue: 0.08, alpha: 1),
                NSColor(calibratedRed: 0.92, green: 0.12, blue: 0.14, alpha: 1),
                NSColor(calibratedRed: 0.55, green: 0.18, blue: 0.72, alpha: 1),
                NSColor(calibratedRed: 1.0, green: 0.45, blue: 0.08, alpha: 1),
            ]
        case .fruitCity:
            return [
                NSColor(calibratedRed: 1.0, green: 0.45, blue: 0.08, alpha: 1),
                NSColor(calibratedRed: 0.92, green: 0.12, blue: 0.14, alpha: 1),
                NSColor(calibratedRed: 0.55, green: 0.18, blue: 0.72, alpha: 1),
                NSColor(calibratedRed: 0.28, green: 0.55, blue: 0.22, alpha: 1),
            ]
        case .sentinel:
            let s = primaryGlow
            return [s, s, s, s]
        }
    }

    var pipColor: NSColor { primaryGlow }
}

/// Instant Action pads — seven war bases + Banana Patch starter + late Brutalist Compound.
enum AssaultPad: Int, CaseIterable {
    case orangeGrove = 0
    case appleOrchard = 1
    case grapeVineyard = 2
    case citrusMix = 3
    /// Deep Seeded Outpost — watermelon tanks.
    case orchardBlend = 4
    case fruitSalad = 5
    /// Easy starter pad near home — first fight.
    case bananaPatch = 6
    /// Final hard pad — Concrete Sentinel mothership + mobile Sky Sentinel turrets.
    case skySentinel = 7
    /// Full-harvest rim pad — all four classic fruits.
    case fruitCity = 8

    /// Seven war pads (unlock condition for Brutalist Compound).
    static var rimPads: [AssaultPad] {
        [
            .orangeGrove, .appleOrchard, .grapeVineyard, .orchardBlend,
            .citrusMix, .fruitSalad, .fruitCity,
        ]
    }

    /// Pads present at Instant Action start (Brutalist Compound waits unless testing).
    static var startingPads: [AssaultPad] {
        rimPads + [.bananaPatch]
    }

    var xz: SIMD2<Float> {
        switch self {
        case .orangeGrove: SIMD2(-930, -60)
        case .appleOrchard: SIMD2(960, -30)
        case .grapeVineyard: SIMD2(-630, 720)
        case .citrusMix: SIMD2(690, 750)
        case .orchardBlend: SIMD2(-840, 390)
        case .fruitSalad: SIMD2(30, 960)
        // NE of home (~820u) — intro fight clear of the palace leash.
        case .bananaPatch: SIMD2(640, -320)
        // SW south rim (~780u) — clear of Banana Patch and the palace.
        case .fruitCity: SIMD2(-720, -1150)
        case .skySentinel:
            if MissionConfig.sentinel_testing {
                // Far enough from home to fight without stacking on the banana pad.
                SIMD2(320, -480)
            } else {
                SIMD2(0, 120)
            }
        }
    }

    var displayName: String {
        switch self {
        case .orangeGrove: "ORANGE GROVE"
        case .appleOrchard: "FORT APPLE"
        case .grapeVineyard: "THE VINEYARD"
        case .citrusMix: "A AND O OUTPOST"
        case .orchardBlend: "DEEP SEEDED OUTPOST"
        case .fruitSalad: "JUICE BAR"
        case .fruitCity: "FRUIT CITY"
        case .bananaPatch: "BANANA PATCH"
        case .skySentinel: "BRUTALIST COMPOUND"
        }
    }

    /// Compact label for sit-rep title (`3 / APPLE`).
    var sitRepShortName: String {
        switch self {
        case .bananaPatch: "BANANA"
        case .orangeGrove: "ORANGE"
        case .appleOrchard: "APPLE"
        case .grapeVineyard: "VINEYARD"
        case .orchardBlend: "SEEDED"
        case .citrusMix: "A AND O"
        case .fruitSalad: "JUICE"
        case .fruitCity: "FRUIT CITY"
        case .skySentinel: "BRUTALIST"
        }
    }

    var mothershipTheme: MothershipTheme {
        switch self {
        case .orangeGrove: .orange
        case .appleOrchard: .apple
        case .grapeVineyard: .grape
        case .citrusMix: .citrus
        case .orchardBlend: .watermelon
        case .fruitSalad: .salad
        case .fruitCity: .fruitCity
        case .bananaPatch: .banana
        case .skySentinel: .sentinel
        }
    }

    /// What this pad builds / garrisons.
    var garrisonKinds: [FruitKind] {
        switch self {
        case .bananaPatch: [.orange]
        case .orangeGrove: [.orange]
        case .appleOrchard: [.apple]
        case .grapeVineyard: [.grape]
        case .orchardBlend: [.watermelon]
        case .citrusMix: [.apple, .orange]
        case .fruitSalad: [.orange, .apple, .grape]
        case .fruitCity: [.orange, .apple, .grape, .watermelon]
        // Durian protectors spawn separately (exactly two, power-tower fueled).
        case .skySentinel: [.orange, .apple, .grape, .watermelon]
        }
    }

    var recyclerHP: Float {
        switch self {
        case .bananaPatch: 320
        case .orangeGrove: 480
        case .appleOrchard: 560
        case .grapeVineyard: 680
        case .orchardBlend: 1100
        case .citrusMix: 860
        case .fruitSalad: 1450
        case .fruitCity: 1800
        case .skySentinel: 2100
        }
    }

    var towerCount: Int {
        switch self {
        case .bananaPatch: 1
        case .orangeGrove: 2
        case .appleOrchard: 2
        case .grapeVineyard: 3
        case .orchardBlend: 4
        case .citrusMix: 3
        case .fruitSalad: 5
        case .fruitCity: 6
        case .skySentinel: 8
        }
    }

    /// Disco Power Towers — fewer than Sonic Muskets on each pad.
    var powerTowerCount: Int {
        switch self {
        case .bananaPatch: 0
        case .orangeGrove, .appleOrchard, .grapeVineyard: 1
        case .orchardBlend, .citrusMix, .fruitSalad: 2
        case .fruitCity: 3
        case .skySentinel: 4
        }
    }

    var initialGarrison: Int {
        switch self {
        case .bananaPatch: 2
        case .orangeGrove: 3
        case .appleOrchard: 3
        case .grapeVineyard: 4
        case .orchardBlend: 6
        case .citrusMix: 5
        case .fruitSalad: 7
        case .fruitCity: 8
        case .skySentinel: 10
        }
    }

    var liveCap: Int { initialGarrison }

    var reinforceReserve: Int {
        switch self {
        case .bananaPatch: 2
        case .orangeGrove: 4
        case .appleOrchard: 4
        case .grapeVineyard: 6
        case .orchardBlend: 12
        case .citrusMix: 10
        case .fruitSalad: 14
        case .fruitCity: 16
        case .skySentinel: 18
        }
    }

    var garrisonCap: Int { liveCap }

    var spawnInterval: Float {
        switch self {
        case .bananaPatch: 14
        case .orangeGrove: 12
        case .appleOrchard: 11
        case .grapeVineyard: 9.5
        case .orchardBlend: 5.5
        case .citrusMix: 7
        case .fruitSalad: 4.8
        case .fruitCity: 4.4
        case .skySentinel: 4.0
        }
    }

    var unitScale: Float {
        switch self {
        case .bananaPatch: 1.85
        case .orangeGrove: 2.0
        case .appleOrchard: 2.1
        case .grapeVineyard: 2.25
        case .orchardBlend: 2.65
        case .citrusMix: 2.4
        case .fruitSalad: 3.0
        case .fruitCity: 3.1
        case .skySentinel: 2.6
        }
    }

    /// Combat tier — campaign order, not enum raw value.
    var menace: Int {
        switch self {
        case .bananaPatch: 0
        case .orangeGrove: 1
        case .appleOrchard: 2
        case .grapeVineyard: 3
        case .orchardBlend: 4
        case .citrusMix: 5
        case .fruitSalad: 6
        case .fruitCity: 7
        case .skySentinel: 8
        }
    }

    /// Sit-rep / radar numbering — Banana Patch first, Brutalist last.
    static var campaignOrder: [AssaultPad] {
        [
            .bananaPatch,
            .orangeGrove,
            .appleOrchard,
            .grapeVineyard,
            .orchardBlend,
            .citrusMix,
            .fruitSalad,
            .fruitCity,
            .skySentinel,
        ]
    }

    /// 1-based campaign index for HUD / radar digits.
    var campaignIndex: Int {
        (Self.campaignOrder.firstIndex(of: self) ?? 0) + 1
    }

    /// Sky Sentinel gun towers roam; other pads stay planted.
    var mobileTowers: Bool { self == .skySentinel }

    var towerFireInterval: Float {
        switch self {
        case .bananaPatch: 1.75
        case .orangeGrove: 1.55
        case .appleOrchard: 1.45
        case .grapeVineyard: 1.3
        case .orchardBlend: 0.95
        case .citrusMix: 1.15
        case .fruitSalad: 0.85
        case .fruitCity: 0.8
        case .skySentinel: MissionConfig.sentinelTowerFireInterval
        }
    }

    var towerHeatPerShot: Float {
        switch self {
        case .bananaPatch: 0.4
        case .orangeGrove: 0.34
        case .appleOrchard: 0.32
        case .grapeVineyard: 0.28
        case .orchardBlend: 0.22
        case .citrusMix: 0.26
        case .fruitSalad: 0.18
        case .fruitCity: 0.16
        case .skySentinel: MissionConfig.sentinelTowerHeatPerShot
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
    /// Legacy alias: hardest starting pad.
    static var enemyXZ: SIMD2<Float> { AssaultPad.fruitCity.xz }

    static var enemyPads: [SIMD2<Float>] {
        AssaultPad.startingPads.map(\.xz)
    }

    static func makeRecycler(faction: UnitFaction, theme: MothershipTheme? = nil) -> SCNNode {
        let resolved: MothershipTheme
        if let theme {
            resolved = theme
        } else {
            resolved = faction == .friendly ? .banana : .orange
        }
        if faction == .friendly {
            return makeBananaPalace()
        }
        if resolved == .sentinel {
            return makeConcreteSentinel()
        }
        // Pad enemies use Citadel of Forbidden — Funky Parliament `base` is scrap-yard only.
        // ~1/2 Banana Palace (palace rootScale 2.05).
        if let imported = EnemyModelLoader.loadCitadelOfForbidden() {
            return finishImportedMothership(imported, theme: resolved, rootScale: 2.05 * 0.5)
        }
        let node = makeMothership(theme: resolved)
        attachSniperOrbs(to: node, theme: resolved)
        return node
    }

    /// Meshy Banana Palace — friendly home fortress (big + tanky).
    static func makeBananaPalace() -> SCNNode {
        if let imported = EnemyModelLoader.loadBananaPalace() {
            return finishImportedMothership(imported, theme: .banana, rootScale: 2.05)
        }
        let node = makeMothership(theme: .banana)
        node.scale = SCNVector3(1.6, 1.6, 1.6)
        attachSniperOrbs(to: node, theme: .banana)
        return node
    }

    /// Meshy Sky Sentinel Tower — stationary mothership (same finish path as other bases).
    static func makeConcreteSentinel() -> SCNNode {
        if let imported = EnemyModelLoader.loadSkySentinel() {
            return finishImportedMothership(imported, theme: .sentinel)
        }
        let node = makeMothership(theme: .sentinel)
        attachSniperOrbs(to: node, theme: .sentinel)
        return node
    }

    static func makeGunTower(faction: UnitFaction, theme: MothershipTheme = .orange) -> SCNNode {
        if theme == .sentinel {
            return makeSkySentinelTower()
        }
        if let imported = EnemyModelLoader.loadCannon() {
            return finishImportedTower(imported, theme: theme, rootScale: 3.1)
        }
        return makeProceduralGunTower(theme: theme)
    }

    /// Meshy Concrete Sentinel — mobile pink-bullet turrets (compact vs Sonic Muskets).
    static func makeSkySentinelTower() -> SCNNode {
        if let imported = EnemyModelLoader.loadConcreteSentinel() {
            return finishImportedTower(imported, theme: .sentinel, rootScale: 1.75)
        }
        let tower = makeProceduralGunTower(theme: .sentinel)
        tower.scale = SCNVector3(0.55, 0.55, 0.55)
        return tower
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
        let (minB, maxB) = root.boundingBox
        let topY: Float = Float(maxB.y) > 12
            ? Float(maxB.y) + 1.2
            : (theme == .sentinel ? Float(maxB.y) + 1.2 : 10.2)
        let spread: Float = theme == .sentinel || Float(maxB.y) > 12 ? 2.8 : 1.35
        let spots: [(Float, Float)] = [
            (spread, 0),
            (-spread, 0),
            (0, spread),
            (0, -spread),
        ]
        let ballR: CGFloat = theme == .sentinel || Float(maxB.y) > 12 ? 0.55 : 0.42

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

    static let durianFlipSpotName = "durianFlipSpot"

    /// Sick-green crown dot — only this converts an enemy durian.
    static func attachDurianFlipSpot(to root: SCNNode, spawnScale: Float) {
        root.childNode(withName: durianFlipSpotName, recursively: true)?.removeFromParentNode()

        let (minB, maxB) = root.boundingBox
        let midX = (minB.x + maxB.x) * 0.5
        let midZ = (minB.z + maxB.z) * 0.5
        let height = max(0.2, maxB.y - minB.y)
        let depth = max(0.2, maxB.z - minB.z)
        let local = SCNVector3(
            midX,
            minB.y + height * 0.82,
            midZ + depth * 0.18
        )

        let worldR = MissionConfig.durianFlipSpotWorldRadius
        let localR = CGFloat(worldR / max(0.01, spawnScale))
        let glow = NSColor(calibratedRed: 0.35, green: 1.0, blue: 0.28, alpha: 1)

        let pod = SCNNode()
        pod.name = durianFlipSpotName
        pod.position = local

        let core = SCNSphere(radius: localR)
        core.segmentCount = 10
        let coreMat = SCNMaterial()
        coreMat.lightingModel = .constant
        coreMat.diffuse.contents = glow
        coreMat.emission.contents = glow
        coreMat.emission.intensity = 1.7
        core.materials = [coreMat]
        pod.addChildNode(SCNNode(geometry: core))

        let halo = SCNSphere(radius: localR * 1.45)
        halo.segmentCount = 8
        let haloMat = SCNMaterial()
        haloMat.lightingModel = .constant
        haloMat.diffuse.contents = glow.withAlphaComponent(0.28)
        haloMat.emission.contents = glow
        haloMat.emission.intensity = 0.7
        haloMat.transparency = 0.62
        haloMat.writesToDepthBuffer = false
        halo.materials = [haloMat]
        pod.addChildNode(SCNNode(geometry: halo))

        root.addChildNode(pod)
        pod.runAction(
            .repeatForever(.sequence([
                .scale(to: 1.2, duration: 0.42),
                .scale(to: 0.86, duration: 0.42),
            ])),
            forKey: "flipSpotPulse"
        )
    }

    static func durianFlipSpot(on root: SCNNode) -> SCNNode? {
        root.childNode(withName: durianFlipSpotName, recursively: true)
    }

    static func hideDurianFlipSpot(on root: SCNNode) {
        guard let spot = durianFlipSpot(on: root) else { return }
        spot.removeAllActions()
        spot.isHidden = true
    }

    /// Theme the Meshy disco starship, attach turret/accents, idle bob.
    private static func finishImportedMothership(
        _ root: SCNNode,
        theme: MothershipTheme,
        rootScale: Float? = nil
    ) -> SCNNode {
        root.name = "recycler"
        // Loader already fits hull length; Sky Sentinel / Banana Palace read as fortresses.
        let s: Float
        if let rootScale {
            s = rootScale
        } else if theme == .sentinel {
            s = 1.7
        } else {
            s = 1.35
        }
        root.scale = SCNVector3(s, s, s)
        ensureRecyclerTurret(on: root, theme: theme)
        attachSniperOrbs(to: root, theme: theme)

        // Bob the visual mesh (not the root, so world XZ stays put for AI).
        if let visual = root.childNode(withName: "importedVisual", recursively: false)
            ?? root.childNodes.first
        {
            visual.removeAllActions()
            let amp: CGFloat = (theme == .sentinel || s >= 1.8) ? 0.55 : 0.4
            let bob = SCNAction.repeatForever(.sequence([
                .moveBy(x: 0, y: amp, z: 0, duration: 1.9),
                .moveBy(x: 0, y: -amp, z: 0, duration: 1.9),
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

    /// Tall disco Power Tower — large grounded Meshy beacon, no stalk.
    static func makeDiscoBeaconTower(theme: MothershipTheme = .orange) -> SCNNode {
        if let imported = EnemyModelLoader.loadDiscoCannon() {
            return finishImportedTower(imported, theme: theme, rootScale: 3.0, muzzleAtTop: true)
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
        rootScale: Float,
        muzzleAtTop: Bool = false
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
        // Power Towers spit disco balls from the crown; Sonic Muskets from the barrel nose.
        if muzzleAtTop {
            gun.position = SCNVector3(0, maxB.y + 0.08, 0)
        } else {
            gun.position = SCNVector3(0, midY, muzzleZ)
        }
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
    /// East-side dusk wash: 0 = steely lunar (blue-gray), 1 = warm peach (avoid — reads pink in fog).
    /// Terrain albedo is gray; this tints lights / fog / sky. Keep low for a cold moonlit cast.
    static var atmosphereWarmth: Float = 0.08
    /// Extra sky emission at full dusk (sky dome only — keep low for a blacker void).
    static var atmosphereSkyGlow: Float = 0.08
    /// Lunar albedo / boulder multiply (1 = full texture, lower = darker ground).
    static var terrainDirtMult: Float = 0.7
    /// World meters spanned by one U of the seamless lunar tile (larger = less obvious repeat).
    static var terrainUVScale: Float = 140
    /// Heightfield resolution (higher = sharper cliffs / crater rims).
    static var terrainResolution: Int = 256
    /// Fixed camera EV offset (adaptation off so a black sky doesn't wash tank albedo).
    static var cameraExposureOffset: Float = 0
    /// Soft peel self-glow on the Meshy banana tank (orbs / hull).
    static var tankPeelEmission: Float = 0.22
    /// Extra diffuse intensity on the banana peel (1 = texture as authored).
    static var tankPeelDiffuseBoost: Float = 1.22
    /// Self-glow on Meshy fruit hulls (orange / apple / grape / etc.).
    static var fruitHullEmission: Float = 0.28
    /// Diffuse intensity boost on fruit tank textures.
    static var fruitHullDiffuseBoost: Float = 1.28
    /// Distant sky moon — equirect `moonMap.jpg` on a bumpy sphere (camera-local).
    static var moonSize: Float = 3.0
    static var moonLocalX: Float = 8
    static var moonLocalY: Float = 16
    static var moonLocalZ: Float = -42
    static var moonSpinRadPerSec: Float = 0.14
    static var moonEmission: Float = 0.38
    /// Height-map displacement relative to radius (bright ridges rise).
    static var moonBumpAmplitude: Float = 0.11
    static var moonSphereSegments: Int = 72
    /// Sky parallax — world meters → camera-local drift (far stars smallest, moon largest).
    static var skyParallaxFar: Float = 0.00012
    static var skyParallaxNear: Float = 0.00038
    /// Moon slides hardest vs the star domes (reads as a nearer sky body).
    static var moonParallax: Float = 0.0028
    /// Vertical component of moon drift (fraction of XZ parallax).
    static var moonParallaxY: Float = 0.5
    /// Extra camera-local tilt so the moon banks against star rotation.
    static var moonParallaxTilt: Float = 2.4
    /// Banana tank cruise (was old WW sprint), and double-tap W for a faster boost.
    static let tankSpeed: Float = 52
    static let tankSprintSpeed: Float = 78
    /// Airborne W / WW — jet and flight-pill cruise should feel zippy vs ground.
    static let tankAirSpeedMult: Float = 1.42
    static let tankAirSprintMult: Float = 1.55
    static let maxLives: Int = 3
    static let enemyRecyclerHP: Float = 280
    /// Banana Palace home fortress — big, tanky, must not fall early.
    static let friendlyRecyclerHP: Float = 1600
    static let towerHP: Float = 130
    static let tankHP: Float = 40
    static let heavyHP: Float = 60
    /// Orange tanks / grape lobbers — a bit chunkier than the Meshy default hull.
    static var orangeScaleMult: Float = 1.18
    static var grapeScaleMult: Float = 1.18
    /// Citrus sky cruisers — a bit smaller than the Meshy default hull.
    static var lemonScaleMult: Float = 0.8
    static let boltDamage: Float = 6
    /// Neon-cannon disco balls — Power Tower main gun.
    static var discoBallDamage: Float = 18
    static let discoBallSpeed: Float = 62
    static let discoBallHitRadius: Float = 0.65
    /// Power Tower volley size (balls per trigger).
    static var discoBallVolleyCount: Int = 2
    /// Angular spread (radians) across a disco volley.
    static var discoBallVolleySpread: Float = 0.12
    /// Power Towers use this cadence — never the pad's Sonic Musket spray interval.
    static var discoTowerFireInterval: Float = 1.45
    /// Splash scrape radius / damage when a disco ball hits near the player.
    static var discoBallSplashRadius: Float = 4.5
    static var discoBallSplashDamage: Float = 5
    /// Elite Power Tower HP (not mothership-tier).
    static var powerTowerHPBaseMult: Float = 2.2
    static var powerTowerHPMenace: Float = 70
    /// Pad aura while a Power Tower lives — Sonic Muskets fire faster / cooler (~1.4× rate).
    static var powerAuraTowerFireMult: Float = 0.71
    static var powerAuraTowerHeatMult: Float = 0.8
    static var powerAuraTowerDamageMult: Float = 1.25
    /// Pad aura — fruit tanks fire and chase harder (~1.4× rate, 1.25× damage).
    static var powerAuraFruitFireMult: Float = 0.71
    static var powerAuraFruitDamageMult: Float = 1.25
    static var powerAuraFruitLeashBonus: Float = 35
    /// Gun / peel / airstrike damage taken by a recycler while its Power Towers stand.
    /// `taken = 1 - powerShieldAbsorb * (alive / count)` — all up → 35% damage.
    static var powerShieldAbsorb: Float = 0.65
    /// Ground ring radius around a powered recycler.
    static var powerShieldRingRadius: Float = 16
    /// Brutalist Compound force-field dome radius / height.
    static var brutalistForceFieldRadius: Float = 28
    static var brutalistForceFieldHeight: Float = 22
    /// How close to a Power Tower pad triggers the ONLINE banner.
    static var powerAuraBannerRadius: Float = 160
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
    /// Watermelon Tank — short-range red-glow black seed burst.
    static var melonSeedDamage: Float = 7
    static var melonSeedSpeed: Float = 48
    static var melonSeedHitRadius: Float = 0.55
    static var melonSeedBurstCount: Int = 4
    static var melonSeedBurstSpread: Float = 0.14
    static var melonSeedCooldown: Float = 1.55
    static var melonSeedFireMax: Float = 85
    static var melonCruiseSpeed: Float = 14
    /// Durian Tank protectors — Brutalist Compound only, fueled by Power Towers.
    /// Shell punch matches a peel-bomb core hit (`grenadeDamageCore`); fire rate stays slow.
    static var durianShellDamage: Float = 95
    static var durianShellBlast: Float = 16
    static var durianShellCooldown: Float = 5.8
    /// Visible mortar ball radius (world units).
    static var durianShellVisualRadius: Float = 1.45
    static var durianCruiseSpeed: Float = 8
    /// How far a zombied durian will roam from the player while hunting.
    static var durianZombieLeash: Float = 160
    /// Hostile hunt radius for zombied durians.
    static var durianZombieHuntRadius: Float = 200
    /// Hull scale vs pad unitScale — big Brutalist guardians.
    static var durianScaleMult: Float = 2.5
    static var durianProtectorCount: Int = 2
    static var durianProtectorHP: Float = 1400
    /// Hold / spawn ring around the Brutalist mothership — expand, don't chase.
    static var durianHoldRadius: Float = 58
    /// Incoming damage while Power Towers still feed the hull.
    static var durianPoweredDamageTaken: Float = 0.28
    /// Incoming damage once the towers fall — very soft.
    static var durianUnpoweredDamageTaken: Float = 2.75
    static var watermelonScaleMult: Float = 1.25
    /// Player banana / bolt damage vs recyclers (guns chip armor slowly).
    static let recyclerDamageScale: Float = 0.18
    /// Peel grenade damage vs recyclers / Power Towers (peels used to over-delete bases).
    static let recyclerGrenadeDamageScale: Float = 0.32
    /// Peel grenade damage vs gun towers (Sonic Muskets / Sentinel turrets).
    static let towerGrenadeDamageScale: Float = 0.38
    /// Extra peel resist on Sky Sentinel mothership + its turrets.
    static let sentinelGrenadeDamageScale: Float = 0.55
    /// Airstrike vs recyclers. Soft enough that a shielded early base survives a full 5-nuke strike;
    /// unprotected bases still fall to one call (5 × ~132 ≈ 660 > orangeGrove 480).
    static let recyclerAirstrikeDamageScale: Float = 0.22
    /// Power Towers soak the strike so the shield stays up for most of the salvo.
    /// ~36 dmg/nuke into 130 HP → tower falls around the 4th banana, not the first.
    static let powerTowerAirstrikeDamageScale: Float = 0.06
    /// How far from a pad the player trips the whole garrison.
    static let defenseRadius: Float = 200
    /// Once alerted, how far units may chase from their recycler.
    static let chaseLeash: Float = 250
    static let fireMin: Float = 18
    static let fireMax: Float = 130
    /// Total marauders that will spawn this Instant Action (drip until this quota).
    static let marauderLevelQuota: Int = 30
    /// Loners only — one scrap heap at a time.
    static let marauderWaveSize: Int = 1
    /// Max marauders alive on the planet at once (slow amass, not a rush).
    static let marauderConcurrentCap: Int = 4
    /// Long quiet before the first loner stumbles onto the map.
    static let marauderFirstWaveDelay: Float = 70
    /// Idle drip between loners while nobody is sieging HQ.
    static let marauderDripInterval: Float = 32
    /// Once one is shooting the palace, the next loner drips in a bit sooner.
    static let marauderGlomInterval: Float = 20
    /// Legacy alias — wipe wait no longer gates the drip.
    static let marauderWaveResetInterval: Float = 32
    /// Spawn annulus around the palace — open terrain, clear of enemy pads.
    static let marauderSpawnDistMin: Float = 420
    static let marauderSpawnDistMax: Float = 640
    /// Match Bag Bros craft scale.
    static let marauderSpawnScale: Float = 1.0
    /// Keep spawn / roam waypoints clear of the palace disk itself.
    static let marauderRoamerMinHomeDist: Float = 300
    /// Pad garrison may not enter this bubble around the Banana Palace.
    static let padPalaceExclusionRadius: Float = 200
    /// Zippy scrap heaps — dumb but quick (slower while still wandering).
    static let marauderCruiseMult: Float = 1.45
    static let marauderRoamCruiseMult: Float = 0.85
    static let marauderAccel: Float = 9.5
    /// Softened hop amplitude (world units at full cruise).
    static let marauderBounceAmp: Float = 0.55
    /// Hop rate scales with speed.
    static let marauderBounceRate: Float = 6.2
    /// Tough enough that turrets don't erase them instantly (Bag Bros-scale scrap).
    static let marauderHP: Float = 220
    /// Stay clear of enemy pads when spawning / roaming.
    static let marauderPadClearRadius: Float = 220
    /// Sloppy shots into the palace / banana.
    static let marauderDamageMult: Float = 0.42
    static let marauderFireCool: Float = 1.85
    /// Yaw scatter (radians) so bolts wander wide of the mark.
    static let marauderAimScatter: Float = 0.38
    /// Easy to pull off the palace — leave the fight and they forget.
    static let marauderDistractRadius: Float = 130
    /// Wanderer notices the palace (stumble) inside this radius.
    static let marauderStumbleRadius: Float = 175
    /// How far a loner can "hear" an ongoing siege and start drifting in.
    static let marauderGlomSenseRadius: Float = 380
    /// Jazz cue only once a marauder is this close and actually shooting HQ.
    static let marauderAlertRadius: Float = 95
    /// Must keep pressure for this long before the soft cue.
    static let marauderAlertDwell: Float = 5.5
    /// Don't re-cue for this long — chill, not a siren loop.
    static let marauderAlertCooldown: Float = 64
    /// Intermediate roam waypoint slack.
    static let marauderWaypointSlack: Float = 42
    /// Bag Bros patrol ring around the palace.
    static let bagBrosPatrolRadius: Float = 52
    static let bagBrosPatrolSlack: Float = 14
    /// How far from HQ Bag Bros shoot hostiles (raiders, marauders) — they don't leave patrol.
    static let homeDefenseEngageRadius: Float = 170
    /// Chrome spheres melt soft marauder scrap.
    static let bagBrosMarauderDamageMult: Float = 2.4
    /// Faster nose gun while a marauder is in the sights.
    static let bagBrosMarauderFireCool: Float = 0.28
    static let towerFireMax: Float = 175
    static let recyclerFireMax: Float = 155
    /// Citadel of Forbidden pads — direct jam-ball defense.
    static var recyclerJamFireMin: Float = 12
    static var recyclerJamFireInterval: Float = 1.35
    static var recyclerJamHeatPerShot: Float = 0.28
    /// Arcing jam lob from pad bases.
    static var recyclerJamLobInterval: Float = 3.4
    static var recyclerJamLobMin: Float = 28
    static var recyclerJamLobMax: Float = 170
    static var recyclerJamLobDamage: Float = 28
    static var recyclerJamLobBlast: Float = 5.2
    /// How far gun towers sit from the mothership (pad outskirts).
    static let towerRingRadius: Float = 42
    /// Disco-beacon towers sit a bit farther out on a second ring.
    static let discoTowerRingRadius: Float = 58
    /// Heat drain while a tower is locked out after overheating.
    static let towerHeatCoolRate: Float = 0.42
    /// Idle heat bleed when a tower is not firing.
    static let towerHeatIdleDrain: Float = 0.22
    static let radarRange: Float = 200
    /// Show campaign digit inside base radar circles when this close.
    static var baseRadarLabelRadius: Float = 260
    /// How close to the Banana Palace counts as “at HQ” (heal + scrap bake boost).
    static let serviceRadius: Float = 55
    static let serviceRate: Float = 8
    /// How much faster the scrap factory ticks while parked next to the Banana Palace.
    static let scrapHQBuildSpeedMult: Float = 6
    static let respawnDelay: Float = 2.4
    static let scrapPickupRadius: Float = 2.8
    /// Floating land pills — drive-over chaos pickups.
    static let pillPickupRadius: Float = 5.5
    static let pillEffectDuration: Float = 30
    static let pillRespawnDelay: Float = 45
    /// Two of each positive pill, ringed near bases.
    static let pillCountPerKind: Int = 2
    /// GIANT BANANA pills for the whole Instant Action (no respawn).
    static var giantPillCount: Int = 2
    /// Pad-ring pills: usable on approach, but well clear of the base disk.
    static var pillNearPadMinR: Float = 200
    static var pillNearPadMaxR: Float = 290
    /// Flight pills / open-field pickups stay at least this far from every pad.
    static var pillFieldPadClearance: Float = 320
    /// Tail-bomb (peel) volleys available at mission start.
    static var grenadeAmmoStart: Int = 40
    /// Extra peels granted by a peel-pack cave.
    static var grenadeAmmoCaveReward: Int = 20
    /// Player banana / peel damage multiplier while GIANT BANANA is active.
    static let giantDamageMult: Float = 7
    /// Extra hit radius on player banana shots while giant (fat fruit needs fat aim).
    static let giantBananaHitBonus: Float = 2.4
    /// Drive-over crush while giant (separate from Clobberin' Time).
    static let giantStompDamage: Float = 55
    static let giantStompCool: Float = 0.22
    /// Giant hull top speed multiplier — big banana, big stride.
    /// Giant stride — kept as a mult so it scales with the faster base cruise/sprint.
    static let giantSpeedMult: Float = 1.55
    /// Air boost / FLIGHT extras (scaled with the ~1.29× tank speed bump).
    static let tankBoostSpeedBonus: Float = 8
    static let flightPillSpeedBonus: Float = 5
    /// Normal peel cruise speed — lower = longer airtime / taller arc.
    static var grenadeCruise: Float = 22
    /// Normal peel max flight time (seconds).
    static var grenadeMaxFlight: Float = 1.85
    /// Ground spacing between normal peel bananas at the landing plane.
    static var grenadeLandSpacing: Float = 1.35
    /// Extra lateral scatter (world units at land) on top of the even fan.
    static var grenadeLandJitter: Float = 0.85
    /// Forward/back land scatter as a fraction of throw range.
    static var grenadeRangeJitterFrac: Float = 0.12
    /// Per-banana flight-time jitter (±) — uneven arcs in one volley.
    static var grenadeFlightJitter: Float = 0.18
    /// Full-charge peel range (before giant mult).
    static var grenadeMaxRange: Float = 58
    /// Peel lob while GIANT: modest range bump (ballistics still land on the marker).
    static var giantGrenadeRangeMult: Float = 1.55
    /// Giant peel cruise speed — lower = longer airtime / taller arc.
    static var giantGrenadeCruise: Float = 18.5
    /// Giant peel max flight time (seconds) — caps how high the lob can get.
    static var giantGrenadeMaxFlight: Float = 2.15
    /// Ground spacing between giant peel bananas at the landing plane.
    static var giantGrenadeLandSpacing: Float = 2.15
    static var giantGrenadeLandJitter: Float = 1.35
    static var giantGrenadeRangeJitterFrac: Float = 0.14
    static var giantGrenadeFlightJitter: Float = 0.22
    /// Extra mesh scale on top of hull giantScale for tail bombs.
    static let giantGrenadeBananaScaleMult: Float = 1.45
    /// Base Meshy banana scale for a normal-size peel volley.
    static let grenadeBananaScale: Float = 1.35
    /// Blast radius multiplier while giant.
    static let giantGrenadeBlastMult: Float = 1.35
    static let bananaShotDamage: Float = 20
    /// Strawberry escort pack while STRAWBERRY ESCORT pill is active (timed).
    static let strawberryEscortCount: Int = 5
    /// Permanent raspberry warships from RASPBERRY BRIGADE cave loot.
    static var raspberryBrigadeCount: Int = 3
    /// Purple jam-ball damage from raspberry brigade.
    static var jamBallDamage: Float = 22
    static var jamBallSpeed: Float = 40
    static var jamBallHitRadius: Float = 1.35
    /// Extra jet ceiling while FLIGHT pill is active.
    static let flyPillCeiling: Float = 48
    /// Debug: spawn a clobber pill at home and never expire the effect.
    static var clobber_test = false
    /// Debug: spawn SKY SENTINEL near home at mission start (skip unlock).
    /// `false` = final boss after all other pads fall.
    static var sentinel_testing = false
    /// Debug: park every vehicle hull in a ring around the Banana Palace.
    static var show_all_models = false
    /// Focused play, in frames per second. 60 is the previous cap.
    /// SceneKit is already Metal; this just draws half as often.
    static var powerSaverFPS: Int = 60
    /// Stop the display link when this window is visible but not key.
    /// Split stays frontmost while another window is in use, which used to keep rendering.
    static var powerSaverPauseWhenUnfocused = true
    /// Cockpit overlay redraws per second. Independent of the 3D frame rate.
    static var powerSaverHUDHz: Double = 12
    /// Extra HDR target. Bloom is already off, so this is mostly fill bandwidth.
    static var powerSaverHDR = false
    /// Props farther than this from the player keep wandering in data only.
    static var powerSaverActiveRadius: Float = 320
    /// Wide gun-tower ring around the Sky Sentinel mothership.
    static var sentinelTowerRingRadius: Float = 110
    /// Player must be this close before sentinel turrets leave their perimeter slot.
    static var sentinelTowerEngageRadius: Float = 95
    /// Slow crawl toward the player tank while engaged.
    static var sentinelTowerMoveSpeed: Float = 5.2
    /// Preferred standoff distance when following the player.
    static var sentinelTowerStandoff: Float = 26
    /// How far mobile sentinel turrets may chase from the pad center.
    static var sentinelTowerLeash: Float = 175
    /// Pink-glob cadence for Concrete Sentinel turrets when Power Towers are down.
    static var sentinelTowerFireInterval: Float = 1.65
    static var sentinelTowerHeatPerShot: Float = 0.28
    /// Extra HP on Sky Sentinel gun towers (on top of menace scale).
    static var sentinelTowerHPBonus: Float = 220
    /// While Brutalist City Power Towers stand — turrets spray harder / hit harder.
    static var sentinelPowerAuraFireMult: Float = 0.38
    static var sentinelPowerAuraHeatMult: Float = 0.48
    static var sentinelPowerAuraDamageMult: Float = 1.85
    static var sentinelPowerAuraSpeedBonus: Float = 14
    /// Brutalist City mothership — lobbed fireballs that leave ground fire.
    static var fireballDamage: Float = 22
    static var fireballSpeed: Float = 22
    static var fireballGravity: Float = 28
    static var fireballCooldown: Float = 2.4
    static var fireballHeatPerShot: Float = 0.32
    static var fireballHitRadius: Float = 2.8
    static var fireballFireMin: Float = 18
    static var fireballFireMax: Float = 210
    /// Ground fire patch left by a fireball impact.
    static var groundFireDuration: Float = 5
    static var groundFireRadius: Float = 5.5
    static var groundFireDPS: Float = 14
    /// Slam title when Brutalist City unlocks.
    static let finalBattleTitleLines: [String] = [
        "GO TO BRUTALIST COMPOUND.",
        "SAVE THE PLANET.",
    ]
    static let finalBattleTitleHold: Float = 4.2
    static let finalBattleTitleFade: Float = 1.0
    static let finalBattleTitleWordStagger: Float = 0.35
    static let finalBattleTitleWordSlam: Float = 0.14
    /// CLOBBERIN' TIME lasts longer than other pills.
    static let clobberDuration: Float = 45
    /// Drive-through smash damage while CLOBBERIN' TIME is active — a bit above one banana shot (20).
    static let clobberRamDamage: Float = 28
    static let clobberRamCool: Float = 0.28
    static let clobberRamRadius: Float = 3.4
    /// Instant position shove on first clobber contact (world units).
    static let clobberKnockPush: Float = 6.5
    /// Velocity impulse on first clobber contact (units/sec).
    static let clobberKnockSpeed: Float = 28
    /// Extra knock distance/speed multiplier earned per successive hit on the same unit.
    static let clobberKnockPerHit: Float = 0.85
    /// Batman-TV comic hit card every N rams (1 = every contact).
    static let clobberComicEveryNHits: Int = 1
    /// Total punch life (appear → peak → shrink/fade), seconds — keep snappy.
    static var clobberComicFadeSeconds: Float = 0.5
    /// Punch scale: start width → peak width (points/pixels).
    static let clobberComicStartWidth: CGFloat = 100
    static let clobberComicPeakWidth: CGFloat = 150
    /// On-screen max width (legacy alias for peak).
    static let clobberComicMaxWidth: CGFloat = 130
    /// Fraction of life spent punching up to peak (rest = shrink + fade).
    static let clobberComicPunchFrac: Float = 0.18
    /// Always one PNG per spawn (multi-enemy rams share a single card that tick).
    static let clobberComicsPerHit: Int = 1
    /// Hard cap on simultaneous punch PNGs — extras are dropped until a slot frees.
    static var clobberComicMaxConcurrent: Int = 5
    /// Min seconds between comic spawns (extra flood brake).
    static var clobberComicMinInterval: Float = 0.12
    /// Keep comic PNGs at least this many points/pixels inside the viewport edges.
    static var clobberComicEdgeInset: CGFloat = 200
    /// Pickup banner: words slam in sequence, hold, then fade.
    static let clobberTitleHold: Float = 3.2
    static let clobberTitleFade: Float = 0.85
    /// Delay between each word slam (seconds).
    static let clobberTitleWordStagger: Float = 0.28
    /// How long each word takes to punch in.
    static let clobberTitleWordSlam: Float = 0.14
    /// Resource basenames under `Resources/Clobber/` (no extension).
    static let clobberComicResources: [String] = [
        "bam", "bang", "bash", "blam", "bonk", "boom", "clonk",
        "crackle", "crraaack", "crunch", "kaboom", "krunch", "pow",
        "rip", "shred", "snap", "splaat", "splat", "tear", "thud",
        "thwack", "thwip", "whack", "wham", "whap",
    ]
    /// Open-map angler fish hazards.
    static let anglerFishCount: Int = 12
    static let anglerFishHitRadius: Float = 6.5
    static let anglerFishHitCool: Float = 1.2
    static let anglerFishCruiseMin: Float = 10
    static let anglerFishCruiseMax: Float = 16
    /// Hovering golden croissants — bump one for a flight / glide boost.
    static var croissantCount: Int = 10
    static var croissantHitRadius: Float = 7.5
    static var croissantCruiseMin: Float = 6
    static var croissantCruiseMax: Float = 11
    /// Hover height above ground (plus bob) — low enough to drive through.
    static var croissantHoverMin: Float = 2.8
    static var croissantHoverMax: Float = 4.2
    /// Seconds of FLIGHT after hitting a croissant.
    static var croissantFlightDuration: Float = 18
    /// Upward launch impulse on croissant bump.
    static var croissantLaunchImpulse: Float = 22
    /// Bopping coffee makers — drive through for a caffeine speed rush.
    static var coffeeMakerCount: Int = 10
    static var coffeeMakerHitRadius: Float = 7.0
    static var coffeeMakerHoverMin: Float = 2.4
    static var coffeeMakerHoverMax: Float = 3.6
    /// Vertical bob amplitude (the “bop”).
    static var coffeeMakerBobAmp: Float = 1.1
    static var coffeeMakerBobRate: Float = 3.2
    /// Super-speed duration after sipping a coffee maker.
    static var coffeeSpeedDuration: Float = 20
    /// Extra tank speed (units/sec) while caffeinated (~same ratio as pre-speed-bump +18 on 28).
    static var coffeeSpeedBonus: Float = 23
    /// Hovering mustard hot dogs — bump one to become the hot dog for a spell.
    static var hotDogCount: Int = 10
    static var hotDogHitRadius: Float = 8.5
    static var hotDogHoverMin: Float = 2.8
    static var hotDogHoverMax: Float = 4.0
    static var hotDogBobAmp: Float = 0.85
    static var hotDogBobRate: Float = 2.6
    /// World pickup size (longest axis).
    static var hotDogPickupTargetLen: Float = 10.5
    /// Seconds as the mustard hot dog after a pickup.
    static var hotDogDuration: Float = 30
    /// Continuous mustard rope DPS — ~twin banana guns while held (20×2 / 0.08s).
    static var mustardStreamDPS: Float = 500
    static var mustardStreamRange: Float = 60
    /// Generous rope thickness for hit tests (guns forgive a lot).
    static var mustardStreamHitRadius: Float = 3.2
    /// Max side-whip when turning / strafing (0 when still → straight rope).
    static var mustardWaveAmp: Float = 2.8
    static var mustardWaveRate: Float = 6.5
    /// Rope links (cylinders between points).
    static var mustardStreamSegments: Int = 28
    /// Mustard nozzle — metres ahead of tank origin along yaw (must clear the bun tip).
    static var mustardNoseForward: Float = 9.1
    /// Mustard nozzle — height above tank footing (bun front-center ≈ 0.9–1.2).
    static var mustardNoseHeight: Float = 1.2
    /// Show a bright ball on the nozzle while HOT DOGGIN' (tuning aid).
    static var mustardShowNozzleMarker: Bool = false
    static let shieldDuration: Float = 30
    static let enemyGarrison = 5
    static let allyGarrison = 3
    /// Player / ally proximity that makes a pad "hot" for reinforcements.
    static let reinforceThreatRadius: Float = 110
    static let cruiseSpeed: Float = 17
    static let heavyCruiseSpeed: Float = 14
    static let hoverCruiseSpeed: Float = 19
    /// Orange ground tanks — faster and slipperier than stock cruise.
    static let orangeCruiseSpeed: Float = 25
    static let orangeTurnMult: Float = 1.55
    static let orangeStrafeMult: Float = 2.35
    static let orangeAccel: Float = 5.8
    /// Player twin-gun heat per shot (spray ~4s to lock).
    static let gunHeatPerShot: Float = 0.024
    static let gunHeatCoolRate: Float = 0.38
    static let gunHeatIdleDrain: Float = 0.26
    /// Apple scouts ride higher than the old low hover.
    static let appleHoverAltitude: Float = 2.75
    /// Citrus Sky Cruisers — low skim above the dirt.
    static let citrusCruiserHoverAltitude: Float = 2.1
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
    static let footSpeed: Float = 10.8
    /// Double-tap W run speed on foot.
    static let footSprintSpeed: Float = 19.5
    /// Shift leap — low-G hop (units/sec upward).
    static let footJumpImpulse: Float = 15.5
    /// Gravity while the spaceman is airborne (moon-ish hang time).
    static let footGravity: Float = 12.5
    /// Extra horizontal carry when leaping with momentum or a held direction.
    static let footLeapHorizontalBoost: Float = 1.42
    /// Stand at the cave door to enter (Zelda-style).
    static let caveEnterRadius: Float = 6.5
    /// Caves appear on radar when nearby — mid-range, not map-wide.
    static let caveRadarRange: Float = 210
    /// Sniper zoom FOV, fire rate, and laser magazine.
    static let sniperFOV: Float = 22
    static let sniperCool: Float = 0.85
    static let sniperAmmoMax: Int = 20
    /// Max distance for green reticle / effective laser reach.
    /// Must clear `defenseRadius` (200) and high-menace chase leashes (~425) so
    /// disco orbs are hittable before the garrison wakes — otherwise sniping is useless.
    static let sniperMaxRange: Float = 520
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
    /// Visible flip-spot on enemy durians (world size; local radius is divided by spawn scale).
    static var durianFlipSpotWorldRadius: Float = 0.52
    /// World hit slop around the durian flip-spot. Body graze does not convert.
    static var durianFlipSpotHitRadius: Float = 1.05
    /// Radio chatter while the inbound countdown runs. `{n}` → 5…1.
    static var airstrikeInboundCallsign = "BASEPLATE TO BANANA ONE. COMING IN HOT IN {n}"
    static let airstrikeBombs: Int = 5
    static let airstrikeBlast: Float = 55
    static let airstrikeDamageBase: Float = 280
    static let airstrikeDamageFalloff: Float = 320
    /// Peel grenade blast radius (XZ / ground plane).
    static let grenadeBlast: Float = 36
    /// Direct peel AOE damage at ground zero (before structure scales).
    static let grenadeDamageCore: Float = 95
    static let grenadeDamageFalloff: Float = 70
    /// How many Meshy bananas lob out of the tail per peel volley.
    static let grenadeBananaCount: Int = 9
    /// Ammo spent per peel volley (hold G → release).
    static var grenadeAmmoPerVolley: Int = 1
    /// At or below this hull altitude, peels keep full blast / damage.
    static let grenadeFullPowerAltitude: Float = 3.5
    /// At this hull altitude (≈ jet ceiling), peels reach `grenadeAirPowerMin`.
    static let grenadeWeakAltitude: Float = 20
    /// Blast + damage multiplier when dropping from `grenadeWeakAltitude` or higher.
    static let grenadeAirPowerMin: Float = 0.38
    /// Shown in title-screen halftone when the player wrecks. Edit freely.
    static var playerDeathMessage = "YOUR WORLD IS OVER."
    static var playerOutOfLivesMessage = "OUT OF LIVES."
    static var playerRecyclerLostMessage = "RECYCLER LOST."
    /// Shown in title-screen halftone when all enemy bases are down. Edit freely.
    static var playerWinMessage = "YOU ARE WIN."

    // MARK: - Scrap yard (B menu)

    static let bagBrosScrapCost: Int = 300
    static let bagBrosBuildSeconds: Float = 15
    /// Mesh is fitted to banana-tank length; keep world scale 1.
    static let bagBrosSpawnScale: Float = 1.0
    static let bagBrosHoverAltitude: Float = 2.4
    /// Max live Bag Bros from scrap builds.
    static let bagBrosLiveCap: Int = 4
    /// Scrap-yard preview screen-span fit — same for every craft.
    static let bagBrosPreviewTarget: Float = 0.95

    // Fruit scrap-yard 3-packs (easy to raise per level).
    static let fruitPackSize: Int = 3
    static let strawberryScrapCost: Int = 400
    static let strawberryBuildSeconds: Float = 15
    static let strawberrySpawnScale: Float = 1.65
    /// Permanent scrap strawberries only (timed pill escorts do not count). Two packs.
    static let strawberryLiveCap: Int = 6
    /// Smaller than Bag Bros so the fruit hulls sit with air around them.
    static let strawberryPreviewTarget: Float = 0.58

    static let raspberryScrapCost: Int = 400
    static let raspberryBuildSeconds: Float = 15
    static let raspberrySpawnScale: Float = 1.9
    /// Shared with cave RASPBERRY BRIGADE loot. Two packs.
    static let raspberryLiveCap: Int = 6
    static let raspberryPreviewTarget: Float = 0.58

    static let lemonScrapCost: Int = 400
    static let lemonBuildSeconds: Float = 15
    static let lemonSpawnScale: Float = 1.65
    /// Scrap-bought followers only (palace garrison / cave cruisers do not count). One pack.
    static let lemonLiveCap: Int = 3
    static let lemonPreviewTarget: Float = 0.58
    // THE BOMB CONFIG    
    static let theBombScrapCost: Int = 300
    /// Between Bag Bros and the mothership bake.
    static let theBombBuildSeconds: Float = 15
    /// Mesh is fitted larger than the banana tank; keep world scale 1.
    static let theBombSpawnScale: Float = 1
    /// Banana tank hull is 8.2. THE BOMB reads clearly bigger.
    static let theBombHullLength: Float = 8.2 * 1.7
    /// Mothership-style escort, lower than the saucer (15.5).
    static let theBombHoverAltitude: Float = 8.5
    /// Hull height when diving onto a ram target.
    static let theBombDiveAltitude: Float = 2.6
    /// Start dipping when this close to the current ram target.
    static let theBombDiveRange: Float = 28
    /// Spawn just clear of the banana tank, then boost out on the centerline.
    static let theBombSpawnAhead: Float = 10
    static let theBombLaunchSpeed: Float = 70
    static let theBombLiveCap: Int = 1
    /// Buy-screen width of the car, in pixels.
    static let theBombPreviewTarget: Float = 192
    /// Built to stay in the fight. A fruit tank is 40–60; guns cannot chip this hull.
    static let theBombHP: Float = 800
    /// One solid hit per drive-through. Stops a parked overlap from emptying the charge.
    static let theBombRamCool: Float = 0.42
    /// Small hull nibble per bash. 32 rams and the craft is spent — guns cannot finish it.
    static var theBombBashLifeCost: Float { theBombHP / 32 }
    /// Two full-power tail peels at the point of impact. Contact only, and only 32 times —
    /// the mothership throws the same hit on a beam, forever.
    static var theBombRamDamage: Float {
        (grenadeDamageCore + grenadeDamageFalloff) * 2
    }
    /// Death blast — bigger than a recycler (12). About 1/3 of an airstrike nuke radius.
    static let theBombDeathBlastRadius: Float = 18
    /// Death AOE — one third of a banana nuke.
    static var theBombDeathDamageBase: Float { airstrikeDamageBase / 3 }
    static var theBombDeathDamageFalloff: Float { airstrikeDamageFalloff / 3 }
    /// Shorter shove than CLOBBERIN' — enough to see the victim skid.
    static let theBombKnockPush: Float = 4.2
    static let theBombKnockSpeed: Float = 18
    /// Brief speed cut so the hull does not ghost through the smash.
    static let theBombImpactSpeedFrac: Float = 0.35

    static let mothershipScrapCost: Int = 1000
    /// Scrap-yard bake time (1 minute).
    static let mothershipBuildSeconds: Float = 30
    /// Mobile scrap mothership — `base` mesh fits to 16; scale so hull ≈ 2× banana tank (8.2).
    static let mothershipSpawnScale: Float = (2 * 8.2) / 16
    /// High hover so beams rake down onto hostiles (× spawnScale ≈ 16u).
    static let mothershipHoverAltitude: Float = 15.5
    static let mothershipLiveCap: Int = 1
    /// Buy-screen width of the saucer, in pixels.
    /// In-world mothership stays 2× the banana tank.
    static let mothershipPreviewTarget: Float = 192
    /// Camera-local Y nudge in the scrap-yard hole (negative = lower).
    static let mothershipPreviewYOffset: Float = -0.22
    static var mothershipMuzzleForward: Float = 3.4
    static var mothershipMuzzleHeight: Float = 1.1
    /// Cadence between colored laser beams.
    static var mothershipFireCool: Float = 1.35
    /// Two full-power tail peels at ground zero (core + falloff).
    static var mothershipLaserDamage: Float {
        (grenadeDamageCore + grenadeDamageFalloff) * 2
    }
    /// Units/sec. Fast enough to read as a beam, not a lob.
    static var mothershipLaserSpeed: Float = 200
    /// Girth of the mustard rope at the nozzle.
    static var mothershipLaserRadius: Float = 0.95
    /// Rope length when the target is far. Clamped shorter so it doesn't spawn past them.
    static var mothershipLaserLength: Float = 48
    /// Extra reach around the rope for hull hits.
    static var mothershipLaserHitRadius: Float = 3.4
    /// First N sit-rep bases. The mothership stays locked until every one of them is down.
    static let mothershipUnlockCampaignIndex: Int = 6
    static let mothershipLockLine = "BEAT BASES 1-6 FIRST"
    /// Funky cruise. Stays ahead of a walking tank and catches a sprint.
    static let mothershipCruiseSpeed: Float = 52
    static let mothershipAccel: Float = 16

    static var metalCubeDamage: Float = 22
    static var metalCubeSpeed: Float = 42
    /// Bag Bros chrome shot radius / hit size (kept small — BB pellets, not beach balls).
    static var metalCubeRadius: Float = 0.28
    static var metalCubeHitRadius: Float = 0.45
    /// Extra world push past the mesh nose so metal balls clear the hull.
    static var bagBrosMuzzleForward: Float = 1.6
    static var bagBrosMuzzleHeight: Float = 0.55
    /// Under-reticle READY blink half-period (on or off).
    static let scrapReadyBlinkHalf: Float = 0.12
    /// Full on/off cycles for the READY prompt.
    static let scrapReadyBlinkCount: Int = 5
    /// Slow showroom spin (rad/sec) for scrap-yard pedestals.
    static let scrapYardSpinRate: Float = 0.55
}
