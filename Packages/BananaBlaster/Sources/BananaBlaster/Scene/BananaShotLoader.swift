import AppKit
import Foundation
import SceneKit
import simd

/// Meshy banana USDZ — used for gun shots and peel volleys.
enum BananaShotLoader {
    private static var template: SCNNode?
    private static var failed = false

    /// True once the USDZ (or procedural fallback) is ready this process.
    static var isCached: Bool { template != nil || failed }

    static func make(scale: Float = 1) -> SCNNode {
        if let template {
            let clone = template.clone()
            clone.scale = SCNVector3(scale, scale, scale)
            return clone
        }
        if failed {
            return proceduralFallback(scale: scale)
        }
        guard let url =
            Bundle.module.url(forResource: "banana_shot", withExtension: "usdz", subdirectory: "Projectiles")
            ?? Bundle.module.url(forResource: "banana_shot", withExtension: "usdz")
        else {
            failed = true
            NSLog("BananaBlaster: banana_shot.usdz missing — procedural fallback")
            return proceduralFallback(scale: scale)
        }
        do {
            let scene = try SCNScene(url: url, options: [.convertToYUp: true, .createNormalsIfAbsent: true])
            let visual = SCNNode()
            visual.name = "bananaCurve"
            for child in scene.rootNode.childNodes {
                visual.addChildNode(child.clone())
            }
            guard !visual.childNodes.isEmpty else {
                failed = true
                return proceduralFallback(scale: scale)
            }
            visual.enumerateHierarchy { node, _ in
                guard let mats = node.geometry?.materials else { return }
                for mat in mats {
                    mat.lightingModel = .physicallyBased
                    mat.fillMode = .fill
                    mat.isDoubleSided = true
                    if mat.metalness.contents == nil {
                        mat.metalness.contents = NSNumber(value: 0.05)
                    }
                    if mat.roughness.contents == nil {
                        mat.roughness.contents = NSNumber(value: 0.55)
                    }
                }
            }
            let (minB, maxB) = visual.boundingBox
            let size = SCNVector3(maxB.x - minB.x, maxB.y - minB.y, maxB.z - minB.z)
            let longest = max(size.x, max(size.y, size.z))
            // Normalize so length ~0.55 before caller scale.
            let norm: Float = longest > 0.001 ? 0.55 / Float(longest) : 1
            visual.scale = SCNVector3(norm, norm, norm)
            let mid = SCNVector3(
                (minB.x + maxB.x) * 0.5,
                (minB.y + maxB.y) * 0.5,
                (minB.z + maxB.z) * 0.5
            )
            visual.pivot = SCNMatrix4MakeTranslation(mid.x, mid.y, mid.z)
            // Point blossom / tip along +Z for simdLook localFront +Z.
            visual.eulerAngles.x = .pi / 2

            let root = SCNNode()
            root.name = "bananaBolt"
            root.addChildNode(visual)
            template = root
            NSLog("BananaBlaster: loaded banana_shot.usdz")
            let clone = root.clone()
            clone.scale = SCNVector3(scale, scale, scale)
            return clone
        } catch {
            failed = true
            NSLog("BananaBlaster: banana_shot load failed \(error)")
            return proceduralFallback(scale: scale)
        }
    }

    private static func proceduralFallback(scale: Float) -> SCNNode {
        let peel = NSColor(calibratedRed: 1.0, green: 0.84, blue: 0.12, alpha: 1)
        let mat = SCNMaterial()
        mat.lightingModel = .physicallyBased
        mat.diffuse.contents = peel
        mat.roughness.contents = NSNumber(value: 0.55)
        mat.metalness.contents = NSNumber(value: 0.02)
        let root = SCNNode()
        root.name = "bananaBolt"
        let curve = SCNNode()
        curve.name = "bananaCurve"
        let body = SCNCapsule(capRadius: CGFloat(0.09 * scale), height: CGFloat(0.5 * scale))
        body.materials = [mat]
        let n = SCNNode(geometry: body)
        n.eulerAngles.z = 0.7
        curve.addChildNode(n)
        root.addChildNode(curve)
        return root
    }
}
