import AppKit
import QuartzCore
import SceneKit
import simd

/// Staged attached damage on the Meshy banana tank — looks hurt, stays together.
struct TankDamageFX {
    private var stage: Int = 0
    private var smokeNode: SCNNode?
    private var flapNodes: [SCNNode] = []
    private var scorchNodes: [SCNNode] = []
    private var baselineDiffuse: [ObjectIdentifier: Any] = [:]
    private var flapPhase: Float = 0
    private var flashTimer: Float = 0

    mutating func captureBaselines(from visual: SCNNode?) {
        baselineDiffuse.removeAll()
        visual?.enumerateHierarchy { node, _ in
            guard let mats = node.geometry?.materials else { return }
            for mat in mats {
                if let contents = mat.diffuse.contents {
                    baselineDiffuse[ObjectIdentifier(mat)] = contents
                }
            }
        }
    }

    mutating func update(health: Float, tank: SCNNode, visual: SCNNode?, dt: Float, force: Bool = false) {
        flapPhase += dt
        if flashTimer > 0 {
            flashTimer -= dt
            if flashTimer <= 0 {
                restoreDiffuse(visual)
                reapplyStageLook(visual)
            }
        }

        let next: Int
        if health <= 0 {
            next = 4
        } else if health <= 20 {
            next = 3
        } else if health <= 35 {
            next = 2
        } else if health < 75 {
            next = 1
        } else {
            next = 0
        }

        if next != stage || force {
            applyStage(next, tank: tank, visual: visual)
            stage = next
        }

        // Sway hanging flaps.
        for (i, flap) in flapNodes.enumerated() {
            flap.eulerAngles.z = CGFloat(sin(flapPhase * 3.2 + Float(i)) * 0.18)
            flap.eulerAngles.x = CGFloat(cos(flapPhase * 2.1 + Float(i)) * 0.08)
        }
    }

    mutating func flashHit(visual: SCNNode?) {
        // Orange emission on yellow PBR reads as gold. Bruise the paint instead.
        flashTimer = 0.09
        visual?.enumerateHierarchy { node, _ in
            guard let mats = node.geometry?.materials else { return }
            for mat in mats {
                mat.emission.contents = nil
                mat.multiply.contents = NSColor(calibratedRed: 0.38, green: 0.12, blue: 0.08, alpha: 1)
            }
        }
    }

    mutating func applyWreck(tank: SCNNode, visual: SCNNode?) {
        applyStage(4, tank: tank, visual: visual)
        stage = 4
        tank.eulerAngles.z = 0.22
        tank.eulerAngles.x = 0.08
    }

    mutating func reset(tank: SCNNode, visual: SCNNode?) {
        clearFX(from: tank)
        restoreDiffuse(visual)
        tank.eulerAngles.z = 0
        tank.eulerAngles.x = 0
        tank.opacity = 1
        stage = 0
        flashTimer = 0
    }

    private func reapplyStageLook(_ visual: SCNNode?) {
        guard stage >= 1 else { return }
        darkenMaterials(visual, amount: stage >= 3 ? 0.45 : 0.28)
    }

    private mutating func applyStage(_ stage: Int, tank: SCNNode, visual: SCNNode?) {
        clearFX(from: tank)
        restoreDiffuse(visual)
        tank.eulerAngles.z = 0
        tank.opacity = 1

        guard stage >= 1 else { return }

        // Scorch / darken materials.
        darkenMaterials(visual, amount: stage >= 3 ? 0.45 : 0.28)
        addScorch(to: tank)

        if stage >= 2 {
            addSmoke(to: tank, heavy: stage >= 4)
        }
        if stage >= 3 {
            addFlaps(to: tank)
        }
        if stage >= 4 {
            tank.eulerAngles.z = 0.22
            tank.opacity = 0.92
        }
    }

    private mutating func clearFX(from tank: SCNNode) {
        if let smoke = smokeNode {
            smoke.removeAllParticleSystems()
            smoke.removeFromParentNode()
        }
        smokeNode = nil
        for n in flapNodes { n.removeFromParentNode() }
        flapNodes.removeAll()
        for n in scorchNodes { n.removeFromParentNode() }
        scorchNodes.removeAll()
        _ = tank
    }

    private func restoreDiffuse(_ visual: SCNNode?) {
        visual?.enumerateHierarchy { node, _ in
            guard let mats = node.geometry?.materials else { return }
            for mat in mats {
                mat.emission.contents = nil
                mat.multiply.contents = nil
                if let base = baselineDiffuse[ObjectIdentifier(mat)] {
                    mat.diffuse.contents = base
                }
            }
        }
    }

    private func darkenMaterials(_ visual: SCNNode?, amount: CGFloat) {
        let shade = NSColor(calibratedWhite: CGFloat(1) - amount * 0.85, alpha: 1)
        visual?.enumerateHierarchy { node, _ in
            guard let mats = node.geometry?.materials else { return }
            for mat in mats {
                mat.multiply.contents = shade
            }
        }
    }

    private mutating func addScorch(to tank: SCNNode) {
        let mat = SCNMaterial()
        mat.lightingModel = .constant
        mat.diffuse.contents = NSColor(calibratedWhite: 0.08, alpha: 0.55)
        mat.transparency = 0.45
        mat.writesToDepthBuffer = false
        let spots: [(Float, Float, Float)] = [
            (0.4, 1.1, 0.6),
            (-0.55, 0.9, -0.3),
            (0.1, 1.3, -0.8),
        ]
        for s in spots {
            let plane = SCNPlane(width: 0.55, height: 0.4)
            plane.materials = [mat]
            let n = SCNNode(geometry: plane)
            n.position = SCNVector3(s.0, s.1, s.2)
            n.eulerAngles.x = -.pi / 2.4
            tank.addChildNode(n)
            scorchNodes.append(n)
        }
    }

    private mutating func addSmoke(to tank: SCNNode, heavy: Bool) {
        let anchor = SCNNode()
        anchor.name = "damageSmoke"
        anchor.position = SCNVector3(0.2, 2.0, -0.5)
        tank.addChildNode(anchor)
        smokeNode = anchor

        let particle = SCNParticleSystem()
        particle.particleImage = Self.softSmokeSprite()
        particle.birthRate = heavy ? 22 : 12
        particle.particleLifeSpan = heavy ? 2.2 : 1.8
        particle.particleLifeSpanVariation = 0.55
        particle.warmupDuration = 0.8
        particle.emitterShape = SCNSphere(radius: 0.18)
        particle.birthLocation = .volume
        particle.spreadingAngle = 18
        particle.emittingDirection = SCNVector3(0.08, 1, 0.04)
        particle.particleVelocity = heavy ? 0.55 : 0.4
        particle.particleVelocityVariation = 0.12
        particle.acceleration = SCNVector3(0.02, 0.28, 0.01)
        particle.particleAngularVelocity = 12
        particle.particleAngularVelocityVariation = 18
        particle.particleSize = heavy ? 0.85 : 0.65
        particle.particleSizeVariation = 0.25
        particle.blendMode = .alpha
        particle.isLocal = true
        particle.loops = true
        particle.orientationMode = .billboardScreenAligned
        particle.sortingMode = .distance
        particle.isLightingEnabled = false
        particle.particleColor = NSColor(calibratedWhite: 0.72, alpha: heavy ? 0.28 : 0.2)
        particle.particleColorVariation = SCNVector4(0.04, 0.04, 0.04, 0.06)
        particle.propertyControllers = [
            SCNParticleSystem.ParticleProperty.size: SCNParticlePropertyController(animation: {
                let a = CAKeyframeAnimation(keyPath: "size")
                a.values = [0.35, heavy ? 1.15 : 0.9, heavy ? 1.6 : 1.25]
                a.keyTimes = [0, 0.4, 1]
                a.timingFunctions = [
                    CAMediaTimingFunction(name: .easeOut),
                    CAMediaTimingFunction(name: .easeIn),
                ]
                return a
            }()),
            SCNParticleSystem.ParticleProperty.opacity: SCNParticlePropertyController(animation: {
                let a = CAKeyframeAnimation(keyPath: "opacity")
                a.values = [0.0, heavy ? 0.38 : 0.28, heavy ? 0.22 : 0.16, 0.0]
                a.keyTimes = [0, 0.18, 0.55, 1]
                a.timingFunctions = [
                    CAMediaTimingFunction(name: .easeOut),
                    CAMediaTimingFunction(name: .linear),
                    CAMediaTimingFunction(name: .easeIn),
                ]
                return a
            }()),
        ]
        anchor.addParticleSystem(particle)
    }

    /// Soft radial gradient so puffs blend instead of looking like hard squares.
    private static let softSmokeImage: NSImage = {
        let size = NSSize(width: 64, height: 64)
        let image = NSImage(size: size)
        image.lockFocus()
        if let ctx = NSGraphicsContext.current?.cgContext {
            ctx.clear(CGRect(origin: .zero, size: size))
            let colors = [
                NSColor(calibratedWhite: 1, alpha: 0.55).cgColor,
                NSColor(calibratedWhite: 1, alpha: 0.18).cgColor,
                NSColor(calibratedWhite: 1, alpha: 0).cgColor,
            ] as CFArray
            let locations: [CGFloat] = [0, 0.45, 1]
            if let space = CGColorSpace(name: CGColorSpace.sRGB),
               let gradient = CGGradient(colorsSpace: space, colors: colors, locations: locations)
            {
                let c = CGPoint(x: size.width * 0.5, y: size.height * 0.5)
                ctx.drawRadialGradient(
                    gradient,
                    startCenter: c,
                    startRadius: 0,
                    endCenter: c,
                    endRadius: size.width * 0.48,
                    options: []
                )
            }
        }
        image.unlockFocus()
        return image
    }()

    private static func softSmokeSprite() -> NSImage { softSmokeImage }

    private mutating func addFlaps(to tank: SCNNode) {
        let peel = NSColor(calibratedRed: 1.0, green: 0.84, blue: 0.12, alpha: 1)
        let mat = SCNMaterial()
        mat.lightingModel = .physicallyBased
        mat.diffuse.contents = peel
        mat.roughness.contents = NSNumber(value: 0.6)
        mat.isDoubleSided = true

        let specs: [(Float, Float, Float, Float)] = [
            (0.95, 1.0, 0.2, 0.4),
            (-0.85, 0.85, -0.5, -0.5),
        ]
        for s in specs {
            let geo = SCNBox(width: 0.55, height: 0.08, length: 0.9, chamferRadius: 0.02)
            geo.materials = [mat]
            let n = SCNNode(geometry: geo)
            n.position = SCNVector3(s.0, s.1, s.2)
            n.eulerAngles.z = CGFloat(s.3)
            tank.addChildNode(n)
            flapNodes.append(n)
        }
    }
}
