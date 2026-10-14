import AppKit
import SceneKit
import simd

enum FruitKind: CaseIterable {
    case apple, orange, pear, strawberry, raspberry, lemon, watermelon, banana, grape,
         bagBros, mothership, durian, theBomb, marauder

    var isHeavy: Bool {
        self == .watermelon || self == .grape || self == .mothership || self == .durian
    }

    var peelColor: NSColor {
        switch self {
        case .apple: NSColor(calibratedRed: 0.78, green: 0.18, blue: 0.16, alpha: 1)
        case .orange: NSColor(calibratedRed: 1.0, green: 0.48, blue: 0.12, alpha: 1)
        case .pear: NSColor(calibratedRed: 0.55, green: 0.72, blue: 0.22, alpha: 1)
        case .strawberry: NSColor(calibratedRed: 0.92, green: 0.18, blue: 0.22, alpha: 1)
        case .raspberry: NSColor(calibratedRed: 0.85, green: 0.12, blue: 0.38, alpha: 1)
        case .lemon: NSColor(calibratedRed: 0.98, green: 0.88, blue: 0.18, alpha: 1)
        case .watermelon: NSColor(calibratedRed: 0.28, green: 0.55, blue: 0.22, alpha: 1)
        case .banana: NSColor(calibratedRed: 1.0, green: 0.88, blue: 0.14, alpha: 1)
        case .grape: NSColor(calibratedRed: 0.62, green: 0.22, blue: 0.78, alpha: 1)
        case .bagBros: NSColor(calibratedRed: 0.55, green: 0.42, blue: 0.28, alpha: 1)
        case .mothership: NSColor(calibratedRed: 0.75, green: 0.2, blue: 0.55, alpha: 1)
        case .durian: NSColor(calibratedRed: 0.55, green: 0.58, blue: 0.22, alpha: 1)
        case .theBomb: NSColor(calibratedRed: 0.93, green: 0.91, blue: 0.84, alpha: 1)
        case .marauder: NSColor(calibratedRed: 0.42, green: 0.32, blue: 0.22, alpha: 1)
        }
    }

    var fleshColor: NSColor {
        switch self {
        case .apple: NSColor(calibratedRed: 0.98, green: 0.92, blue: 0.72, alpha: 1)
        case .orange: NSColor(calibratedRed: 1.0, green: 0.62, blue: 0.18, alpha: 1)
        case .pear: NSColor(calibratedRed: 0.93, green: 0.95, blue: 0.7, alpha: 1)
        case .strawberry: NSColor(calibratedRed: 0.95, green: 0.28, blue: 0.32, alpha: 1)
        case .raspberry: NSColor(calibratedRed: 0.85, green: 0.15, blue: 0.45, alpha: 1)
        case .lemon: NSColor(calibratedRed: 1.0, green: 0.96, blue: 0.55, alpha: 1)
        case .watermelon: NSColor(calibratedRed: 0.92, green: 0.18, blue: 0.28, alpha: 1)
        case .banana: NSColor(calibratedRed: 1.0, green: 0.92, blue: 0.45, alpha: 1)
        case .grape: NSColor(calibratedRed: 0.72, green: 0.35, blue: 0.85, alpha: 1)
        case .bagBros: NSColor(calibratedRed: 0.72, green: 0.62, blue: 0.48, alpha: 1)
        case .mothership: NSColor(calibratedRed: 0.9, green: 0.45, blue: 0.7, alpha: 1)
        case .durian: NSColor(calibratedRed: 0.95, green: 0.82, blue: 0.35, alpha: 1)
        case .theBomb: NSColor(calibratedRed: 1.0, green: 0.55, blue: 0.12, alpha: 1)
        case .marauder: NSColor(calibratedRed: 0.72, green: 0.28, blue: 0.12, alpha: 1)
        }
    }

    var accentColor: NSColor {
        switch self {
        case .watermelon: NSColor(calibratedRed: 0.75, green: 0.85, blue: 0.55, alpha: 1)
        case .strawberry: NSColor(calibratedRed: 0.2, green: 0.55, blue: 0.15, alpha: 1)
        case .raspberry: NSColor(calibratedRed: 0.55, green: 0.15, blue: 0.72, alpha: 1)
        case .pear: NSColor(calibratedRed: 0.35, green: 0.55, blue: 0.12, alpha: 1)
        case .banana: NSColor(calibratedWhite: 0.12, alpha: 1)
        case .grape: NSColor(calibratedRed: 0.28, green: 0.08, blue: 0.4, alpha: 1)
        case .bagBros: NSColor(calibratedRed: 0.35, green: 0.38, blue: 0.42, alpha: 1)
        case .mothership: NSColor(calibratedRed: 0.95, green: 0.85, blue: 0.2, alpha: 1)
        case .durian: NSColor(calibratedRed: 0.35, green: 0.32, blue: 0.18, alpha: 1)
        case .theBomb: NSColor(calibratedRed: 0.15, green: 0.15, blue: 0.16, alpha: 1)
        case .marauder: NSColor(calibratedRed: 0.85, green: 0.35, blue: 0.08, alpha: 1)
        default: NSColor(calibratedWhite: 0.18, alpha: 1)
        }
    }
}

/// BZ98-style armored fruit tanks — boxy hull, treads, turret; fruit paint only.
enum FruitTankBuilder {
    /// `menace` scales armor spikes / darkness on later pads.
    static func make(_ kind: FruitKind, menace: Int = 0) -> SCNNode {
        // Allied banana scouts are procedural yellow armor — never Meshy enemy hulls.
        if kind == .banana {
            return makeArmored(.banana, menace: 0)
        }
        if kind == .bagBros, let imported = EnemyModelLoader.loadBagBros() {
            return imported
        }
        if kind == .theBomb, let imported = EnemyModelLoader.loadFruit(kind) {
            return imported
        }
        if kind == .marauder, let imported = EnemyModelLoader.loadFruit(kind) {
            return imported
        }
        if kind == .mothership, let imported = EnemyModelLoader.loadBase() {
            return imported
        }
        // Meshy citrus sky cruiser (lemon unit) + other imported fruit hulls.
        if (kind == .apple || kind == .orange || kind == .grape
            || kind == .strawberry || kind == .raspberry || kind == .lemon
            || kind == .watermelon || kind == .durian),
           let imported = EnemyModelLoader.loadFruit(kind)
        {
            return imported
        }
        if kind == .lemon {
            return makeLemonTank()
        }
        if kind == .bagBros {
            return makeArmored(.bagBros, menace: 0)
        }
        if kind == .theBomb {
            return makeArmored(.theBomb, menace: 0)
        }
        if kind == .marauder {
            return makeArmored(.marauder, menace: max(menace, 2))
        }
        if kind == .mothership {
            return makeArmored(.grape, menace: 2)
        }
        return makeArmored(kind, menace: menace)
    }

    /// Bright citrus oval with stem + nipple tips — fallback if the Meshy sky cruiser is missing.
    private static func makeLemonTank() -> SCNNode {
        let root = SCNNode()
        root.name = "target"

        let rind = NSColor(calibratedRed: 1.0, green: 0.9, blue: 0.12, alpha: 1)
        let rindDeep = NSColor(calibratedRed: 0.92, green: 0.78, blue: 0.08, alpha: 1)
        let flesh = NSColor(calibratedRed: 1.0, green: 0.97, blue: 0.55, alpha: 1)
        let stemBrown = NSColor(calibratedRed: 0.35, green: 0.22, blue: 0.08, alpha: 1)
        let leafGreen = NSColor(calibratedRed: 0.28, green: 0.55, blue: 0.12, alpha: 1)

        let peelMat = peel(rind)
        peelMat.roughness.contents = NSNumber(value: 0.55)
        let tipMat = peel(rindDeep)
        let fleshMat = peel(flesh)
        let stemMat = peel(stemBrown)
        let leafMat = peel(leafGreen)
        let gunMat = metal()

        // Prolate lemon body (long axis = +Z, nose forward).
        let body = SCNSphere(radius: 0.62)
        body.segmentCount = 28
        body.materials = [peelMat]
        let bodyNode = SCNNode(geometry: body)
        bodyNode.name = "body"
        bodyNode.scale = SCNVector3(0.72, 0.78, 1.28)
        bodyNode.position = SCNVector3(0, 0.72, 0)
        root.addChildNode(bodyNode)

        // Pointed blossom / stem ends.
        for z in [-0.78, 0.78] as [CGFloat] {
            let tip = SCNSphere(radius: 0.2)
            tip.segmentCount = 16
            tip.materials = [tipMat]
            let tipNode = SCNNode(geometry: tip)
            tipNode.scale = SCNVector3(0.65, 0.65, 1.15)
            tipNode.position = SCNVector3(0, 0.72, z)
            root.addChildNode(tipNode)
        }

        // Stem stub + tiny leaf on top.
        let stem = SCNCylinder(radius: 0.045, height: 0.16)
        stem.materials = [stemMat]
        let stemNode = SCNNode(geometry: stem)
        stemNode.position = SCNVector3(0, 1.22, -0.12)
        root.addChildNode(stemNode)

        let leaf = SCNCapsule(capRadius: 0.05, height: 0.28)
        leaf.materials = [leafMat]
        let leafNode = SCNNode(geometry: leaf)
        leafNode.eulerAngles.z = 0.9
        leafNode.eulerAngles.y = 0.4
        leafNode.position = SCNVector3(0.12, 1.28, -0.1)
        root.addChildNode(leafNode)

        // Subtle cheek highlight so it reads juicy, not plastic.
        let blush = SCNSphere(radius: 0.22)
        blush.segmentCount = 12
        blush.materials = [fleshMat]
        let blushNode = SCNNode(geometry: blush)
        blushNode.scale = SCNVector3(0.55, 0.7, 0.9)
        blushNode.position = SCNVector3(0.28, 0.78, 0.1)
        blushNode.opacity = 0.35
        root.addChildNode(blushNode)

        // Tiny tread base so it still rolls like a scout.
        addTreads(to: root, width: 0.95, length: 1.15)

        // Twin peashooters poking out the nose.
        let barrel = SCNCylinder(radius: 0.045, height: 0.55)
        barrel.materials = [gunMat]
        for x in [-0.16, 0.16] as [CGFloat] {
            let g = SCNNode(geometry: barrel)
            g.eulerAngles.x = .pi / 2
            g.position = SCNVector3(x, 0.78, 0.95)
            root.addChildNode(g)
        }

        return root
    }

    private static func makeArmored(_ kind: FruitKind, menace: Int) -> SCNNode {
        let root = SCNNode()
        root.name = "target"
        var peelColor = kind.peelColor
        if menace >= 1 {
            peelColor = peelColor.blended(withFraction: 0.35, of: NSColor.black) ?? peelColor
        }
        if menace >= 2 {
            peelColor = peelColor.blended(withFraction: 0.25, of: NSColor(calibratedRed: 0.2, green: 0.02, blue: 0.02, alpha: 1))
                ?? peelColor
        }
        let armor = peel(peelColor)
        let plate = metal()
        let accent = peel(kind.accentColor)
        let heavy = kind.isHeavy || menace >= 2

        let hullW: CGFloat = heavy ? 1.55 : 1.28
        let hullH: CGFloat = heavy ? 0.72 : 0.58
        let hullL: CGFloat = heavy ? 2.15 : 1.85

        let hull = SCNBox(width: hullW, height: hullH, length: hullL, chamferRadius: 0.03)
        hull.materials = [armor]
        let hullNode = SCNNode(geometry: hull)
        hullNode.name = "body"
        hullNode.position = SCNVector3(0, hullH * 0.5 + 0.28, 0)
        root.addChildNode(hullNode)

        let skirt = SCNBox(width: 0.12, height: 0.32, length: hullL * 0.92, chamferRadius: 0.02)
        skirt.materials = [accent]
        for x in [-hullW * 0.52, hullW * 0.52] as [CGFloat] {
            let s = SCNNode(geometry: skirt)
            s.position = SCNVector3(x, 0.42, 0)
            root.addChildNode(s)
        }

        addTreads(to: root, width: hullW, length: hullL)

        let turretW: CGFloat = heavy ? 0.95 : 0.78
        let turret = SCNBox(width: turretW, height: 0.38, length: 0.85, chamferRadius: 0.03)
        turret.materials = [armor]
        let turretNode = SCNNode(geometry: turret)
        turretNode.name = "turret"
        turretNode.position = SCNVector3(0, hullH + 0.48, -0.05)
        root.addChildNode(turretNode)

        let cupola = SCNBox(width: 0.35, height: 0.18, length: 0.35, chamferRadius: 0.04)
        cupola.materials = [plate]
        let cup = SCNNode(geometry: cupola)
        cup.position = SCNVector3(0, hullH + 0.72, -0.12)
        root.addChildNode(cup)

        let barrelLen: CGFloat = heavy ? 1.15 : 0.95
        let barrel = SCNCylinder(radius: heavy ? 0.07 : 0.055, height: barrelLen)
        barrel.materials = [plate]
        for x in [-0.22, 0.22] as [CGFloat] {
            let g = SCNNode(geometry: barrel)
            g.eulerAngles.x = .pi / 2
            g.position = SCNVector3(x, hullH + 0.48, 0.55 + barrelLen * 0.35)
            root.addChildNode(g)
        }

        let bumper = SCNBox(width: hullW * 0.9, height: 0.14, length: 0.18, chamferRadius: 0.02)
        bumper.materials = [plate]
        let bump = SCNNode(geometry: bumper)
        bump.position = SCNVector3(0, 0.38, hullL * 0.48)
        root.addChildNode(bump)

        let lampGeo = SCNSphere(radius: 0.06)
        let lm = SCNMaterial()
        lm.lightingModel = .constant
        let lampColor = NSColor(calibratedRed: 0.55, green: 0.48, blue: 0.32, alpha: 1)
        lm.diffuse.contents = lampColor
        lm.emission.contents = lampColor
        lm.emission.intensity = 0.4
        lampGeo.materials = [lm]
        for x in [-hullW * 0.28, hullW * 0.28] as [CGFloat] {
            let n = SCNNode(geometry: lampGeo)
            n.position = SCNVector3(x, 0.48, hullL * 0.5)
            root.addChildNode(n)
        }

        if kind == .watermelon {
            let stripe = SCNBox(width: hullW * 1.02, height: 0.08, length: 0.14, chamferRadius: 0.01)
            stripe.materials = [accent]
            for z in [-0.45, 0.05, 0.55] as [CGFloat] {
                let s = SCNNode(geometry: stripe)
                s.position = SCNVector3(0, hullH * 0.5 + 0.28, z)
                root.addChildNode(s)
            }
        }

        if menace >= 1 {
            addMenaceSpikes(to: root, hullW: hullW, hullH: hullH, hullL: hullL, count: menace >= 2 ? 8 : 4)
        }

        root.scale = SCNVector3(1.0, 1.0, 1.0)
        return root
    }

    private static func addMenaceSpikes(
        to root: SCNNode,
        hullW: CGFloat,
        hullH: CGFloat,
        hullL: CGFloat,
        count: Int
    ) {
        let spike = SCNCone(topRadius: 0.02, bottomRadius: 0.09, height: 0.42)
        spike.materials = [metal()]
        for i in 0..<count {
            let t = CGFloat(i) / CGFloat(max(1, count - 1))
            let n = SCNNode(geometry: spike)
            n.position = SCNVector3(
                (i % 2 == 0 ? -1 : 1) * hullW * 0.52,
                hullH * 0.5 + 0.45,
                -hullL * 0.35 + hullL * 0.7 * t
            )
            n.eulerAngles.z = (i % 2 == 0 ? 1 : -1) * 0.85
            root.addChildNode(n)
        }
        // Tusks up front
        for x in [-0.35, 0.35] as [CGFloat] {
            let tusk = SCNNode(geometry: spike)
            tusk.position = SCNVector3(x, 0.55, hullL * 0.52)
            tusk.eulerAngles.x = -1.1
            root.addChildNode(tusk)
        }
    }

    private static func addTreads(to root: SCNNode, width: CGFloat, length: CGFloat) {
        let black = metal()
        let track = SCNBox(width: 0.28, height: 0.38, length: length * 0.88, chamferRadius: 0.04)
        track.materials = [black]
        for x in [-width * 0.55, width * 0.55] as [CGFloat] {
            let t = SCNNode(geometry: track)
            t.position = SCNVector3(x, 0.22, 0)
            root.addChildNode(t)
        }
        let wheel = SCNCylinder(radius: 0.16, height: 0.12)
        wheel.materials = [black]
        let zs: [CGFloat] = [-length * 0.32, -length * 0.08, length * 0.16, length * 0.35]
        for x in [-width * 0.55, width * 0.55] as [CGFloat] {
            for z in zs {
                let w = SCNNode(geometry: wheel)
                w.eulerAngles.z = .pi / 2
                w.position = SCNVector3(x, 0.16, z)
                root.addChildNode(w)
            }
        }
    }

    private static func peel(_ color: NSColor) -> SCNMaterial {
        let m = SCNMaterial()
        m.lightingModel = .physicallyBased
        m.diffuse.contents = color
        m.diffuse.intensity = 1.15
        m.emission.contents = color
        m.emission.intensity = CGFloat(MissionConfig.fruitHullEmission * 0.85)
        m.roughness.contents = NSNumber(value: 0.58)
        m.metalness.contents = NSNumber(value: 0.06)
        m.fillMode = .fill
        return m
    }

    private static func metal() -> SCNMaterial {
        let m = SCNMaterial()
        m.lightingModel = .physicallyBased
        m.diffuse.contents = NSColor(calibratedWhite: 0.12, alpha: 1)
        m.metalness.contents = NSNumber(value: 0.38)
        m.roughness.contents = NSNumber(value: 0.55)
        m.fillMode = .fill
        return m
    }
}
