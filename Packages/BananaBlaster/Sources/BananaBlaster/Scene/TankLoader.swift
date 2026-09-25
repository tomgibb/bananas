import AppKit
import Foundation
import SceneKit
import simd

enum TankLoader {
    enum LoaderError: Error {
        case missingResource
        case emptyScene
    }

    private static var template: SCNNode?

    /// True once the Meshy OBJ is parsed this process.
    static var isCached: Bool { template != nil }

    /// Prefer the exported OBJ (SceneKit-native). Orientation is already
    /// blossom-tip / guns → +Z in that file.
    static func loadBananaTank() throws -> SCNNode {
        if let template {
            return template.clone()
        }
        if let url = Bundle.module.url(
            forResource: "banana_tank",
            withExtension: "obj",
            subdirectory: "TankModel"
        ) {
            return try loadOBJ(url: url)
        }
        // Flattened resource layout fallback.
        if let url = Bundle.module.url(forResource: "banana_tank", withExtension: "obj") {
            return try loadOBJ(url: url)
        }
        throw LoaderError.missingResource
    }

    private static func loadOBJ(url: URL) throws -> SCNNode {
        let scene = try SCNScene(
            url: url,
            options: [
                .checkConsistency: true,
                .convertToYUp: true,
                .createNormalsIfAbsent: true,
            ]
        )

        let visual = SCNNode()
        visual.name = "tankVisual"
        for child in scene.rootNode.childNodes {
            visual.addChildNode(child.clone())
        }
        guard !visual.childNodes.isEmpty else { throw LoaderError.emptyScene }

        // Force readable PBR (Meshy metalness is often wrong for organic mats).
        visual.enumerateHierarchy { node, _ in
            guard let mats = node.geometry?.materials else { return }
            for mat in mats {
                mat.lightingModel = .physicallyBased
                mat.fillMode = .fill
                mat.isDoubleSided = true
                mat.metalness.contents = NSNumber(value: 0.08)
                mat.roughness.contents = NSNumber(value: 0.62)
                if mat.diffuse.contents == nil {
                    mat.diffuse.contents = NSColor(calibratedRed: 1, green: 0.85, blue: 0.2, alpha: 1)
                }
            }
        }

        let scale: Float = 3.88
        visual.scale = SCNVector3(scale, scale, scale)

        let (minB, maxB) = visual.boundingBox
        let midX = (minB.x + maxB.x) * 0.5
        let midZ = (minB.z + maxB.z) * 0.5
        visual.pivot = SCNMatrix4MakeTranslation(midX, minB.y, midZ)

        let root = SCNNode()
        root.name = "tank"
        root.addChildNode(visual)
        attachHardware(to: root)

        NSLog(
            "BananaBlaster: OBJ tank loaded bounds y=%.2f..%.2f z=%.2f..%.2f",
            minB.y, maxB.y, minB.z, maxB.z
        )
        template = root
        return root.clone()
    }

    static func attachHardware(to root: SCNNode) {
        if root.childNode(withName: "gunMount", recursively: false) != nil { return }

        let gunMount = SCNNode()
        gunMount.name = "gunMount"
        gunMount.position = SCNVector3(0, 1.22, 0.35)
        root.addChildNode(gunMount)

        let left = SCNNode()
        left.name = "muzzleL"
        left.position = SCNVector3(-0.78, 0.06, 1.55)
        gunMount.addChildNode(left)

        let right = SCNNode()
        right.name = "muzzleR"
        right.position = SCNVector3(0.78, 0.06, 1.55)
        gunMount.addChildNode(right)

        let eye = SCNNode()
        eye.name = "cockpitEye"
        eye.position = SCNVector3(0, 1.4, 0.42)
        root.addChildNode(eye)

        let tail = SCNNode()
        tail.name = "tailMuzzle"
        tail.position = SCNVector3(0, 1.08, -1.92)
        root.addChildNode(tail)

        attachWheels(to: root)
    }

    private static func attachWheels(to root: SCNNode) {
        let rubber = SCNMaterial()
        rubber.lightingModel = .physicallyBased
        rubber.diffuse.contents = NSColor(calibratedWhite: 0.07, alpha: 1)
        rubber.roughness.contents = NSNumber(value: 0.88)
        rubber.metalness.contents = NSNumber(value: 0.04)

        let hubMat = SCNMaterial()
        hubMat.lightingModel = .physicallyBased
        hubMat.diffuse.contents = NSColor(calibratedWhite: 0.22, alpha: 1)
        hubMat.metalness.contents = NSNumber(value: 0.45)
        hubMat.roughness.contents = NSNumber(value: 0.4)

        let tire = SCNCylinder(radius: 0.34, height: 0.2)
        tire.materials = [rubber]
        let hub = SCNCylinder(radius: 0.14, height: 0.22)
        hub.materials = [hubMat]

        let spots: [(String, Float, Float)] = [
            ("wheelFL", -1.12, 1.28),
            ("wheelFR", 1.12, 1.28),
            ("wheelRL", -1.12, -1.18),
            ("wheelRR", 1.12, -1.18),
        ]
        for (name, x, z) in spots {
            let w = SCNNode()
            w.name = name
            w.position = SCNVector3(x, 0.34, z)
            w.eulerAngles.z = .pi / 2
            let tireNode = SCNNode(geometry: tire)
            tireNode.name = "tireSpin"
            w.addChildNode(tireNode)
            let hubNode = SCNNode(geometry: hub)
            w.addChildNode(hubNode)
            root.addChildNode(w)
        }
    }
}
