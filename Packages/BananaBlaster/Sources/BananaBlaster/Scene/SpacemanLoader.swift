import AppKit
import Foundation
import SceneKit
import simd

/// On-foot pilot from `Resources/OnFoot/spaceman.usdz` (Meshy biped walk + skin).
///
/// Important: keep the USD hierarchy intact. Cloning mesh/armature separately (or
/// setting `pivot` on a skinned ancestor) detonates the bind pose in SceneKit.
enum SpacemanLoader {
    private static var template: SCNNode?
    private static var failed = false

    static func make() -> SCNNode {
        if let template {
            let clone = template.clone()
            setWalking(clone, walking: false)
            return clone
        }
        if !failed, let loaded = loadUSDZ() {
            template = loaded
            let clone = loaded.clone()
            setWalking(clone, walking: false)
            return clone
        }
        failed = true
        return makePlaceholder()
    }

    /// Drive the walk cycle from on-foot speed. Freezes the legs when idle.
    /// Only touches the player on a state change — rewriting it every frame restarts the clip at frame 0.
    static func setWalking(_ root: SCNNode, walking: Bool, speedScale: Float = 1) {
        guard let player = firstAnimationPlayer(in: root) else { return }
        let want = CGFloat(max(0.45, min(1.6, speedScale)))
        if walking {
            let starting = player.paused || player.speed < 0.05
            if starting {
                player.animation.repeatCount = .greatestFiniteMagnitude
                player.animation.isRemovedOnCompletion = false
                player.animation.usesSceneTimeBase = false
            }
            player.speed = want
            if starting {
                player.paused = false
                player.play()
            }
        } else if !player.paused {
            player.paused = true
        }
    }

    private static func loadUSDZ() -> SCNNode? {
        let url =
            Bundle.module.url(forResource: "spaceman", withExtension: "usdz", subdirectory: "OnFoot")
            ?? Bundle.module.url(forResource: "spaceman", withExtension: "usdz")
        guard let url else { return nil }
        do {
            // File is already Y-up from Blender — don't convert again.
            let scene = try SCNScene(
                url: url,
                options: [
                    .createNormalsIfAbsent: true,
                ]
            )

            // Clone the WHOLE root so skinner ↔ bones stay linked.
            let model = scene.rootNode.clone()
            model.name = "spacemanMesh"

            model.enumerateHierarchy { node, _ in
                guard let mats = node.geometry?.materials else { return }
                for mat in mats {
                    // Keep textures; just ensure fill shading.
                    mat.fillMode = .fill
                    mat.isDoubleSided = true
                    if mat.lightingModel == .constant { continue }
                    mat.lightingModel = .physicallyBased
                }
            }

            // Pause any embedded walk clips until the player moves.
            setWalking(model, walking: false)

            let (minB, maxB) = model.boundingBox
            let height = Float(maxB.y - minB.y)
            let scale: Float = height > 0.01 ? (1.7 / height) : 1

            // Outer transform only — never pivot a skinned subtree.
            let visual = SCNNode()
            visual.name = "spacemanVisual"
            visual.scale = SCNVector3(scale, scale, scale)
            // Mesh face is +Z (headfront sits in front of the hips). Root look uses localFront +Z.
            // Feet on origin, centered in XZ (in model local space, before scale).
            model.position = SCNVector3(
                -CGFloat((minB.x + maxB.x) * 0.5),
                -CGFloat(minB.y),
                -CGFloat((minB.z + maxB.z) * 0.5)
            )
            visual.addChildNode(model)

            let root = SCNNode()
            root.name = "spaceman"
            root.addChildNode(visual)

            var skinners = 0
            root.enumerateHierarchy { n, _ in if n.skinner != nil { skinners += 1 } }
            let hasWalk = firstAnimationPlayer(in: root) != nil
            NSLog(
                "BananaBlaster: loaded spaceman.usdz skinners=%d walk=%@ h=%.2f",
                skinners,
                hasWalk ? "yes" : "no",
                height
            )
            return root
        } catch {
            NSLog("BananaBlaster: spaceman load failed \(error)")
            return nil
        }
    }

    private static func firstAnimationPlayer(in root: SCNNode) -> SCNAnimationPlayer? {
        var found: SCNAnimationPlayer?
        root.enumerateHierarchy { node, stop in
            for key in node.animationKeys {
                if let player = node.animationPlayer(forKey: key) {
                    found = player
                    stop.pointee = true
                    return
                }
            }
        }
        return found
    }

    private static func makePlaceholder() -> SCNNode {
        let root = SCNNode()
        root.name = "spaceman"

        let suit = NSColor(calibratedWhite: 0.82, alpha: 1)
        let trim = NSColor(calibratedRed: 1.0, green: 0.84, blue: 0.12, alpha: 1)
        let visor = NSColor(calibratedRed: 0.25, green: 0.55, blue: 0.95, alpha: 1)

        let body = SCNCapsule(capRadius: 0.22, height: 0.85)
        let bodyMat = SCNMaterial()
        bodyMat.lightingModel = .physicallyBased
        bodyMat.diffuse.contents = suit
        bodyMat.metalness.contents = NSNumber(value: 0.15)
        bodyMat.roughness.contents = NSNumber(value: 0.55)
        body.materials = [bodyMat]
        let bodyNode = SCNNode(geometry: body)
        bodyNode.name = "body"
        bodyNode.position = SCNVector3(0, 0.55, 0)
        root.addChildNode(bodyNode)

        let helm = SCNSphere(radius: 0.24)
        helm.segmentCount = 16
        let helmMat = SCNMaterial()
        helmMat.lightingModel = .physicallyBased
        helmMat.diffuse.contents = suit
        helm.materials = [helmMat]
        let helmNode = SCNNode(geometry: helm)
        helmNode.position = SCNVector3(0, 1.15, 0)
        root.addChildNode(helmNode)

        let glass = SCNSphere(radius: 0.16)
        glass.segmentCount = 12
        let glassMat = SCNMaterial()
        glassMat.lightingModel = .constant
        glassMat.diffuse.contents = visor
        glassMat.emission.contents = visor
        glassMat.emission.intensity = 0.45
        glass.materials = [glassMat]
        let glassNode = SCNNode(geometry: glass)
        glassNode.scale = SCNVector3(1, 0.85, 0.55)
        glassNode.position = SCNVector3(0, 1.15, 0.14)
        root.addChildNode(glassNode)

        let pack = SCNBox(width: 0.28, height: 0.35, length: 0.16, chamferRadius: 0.03)
        let packMat = SCNMaterial()
        packMat.lightingModel = .physicallyBased
        packMat.diffuse.contents = trim
        pack.materials = [packMat]
        let packNode = SCNNode(geometry: pack)
        packNode.position = SCNVector3(0, 0.7, -0.22)
        root.addChildNode(packNode)

        return root
    }
}
