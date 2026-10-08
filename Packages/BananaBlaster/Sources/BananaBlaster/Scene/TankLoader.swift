import AppKit
import Foundation
import SceneKit
import simd

enum TankLoader {
    enum LoaderError: Error {
        case missingResource
        case emptyScene
    }

    /// World-space longest-axis length for the Meshy Banana Blaster.
    /// Bump this to enlarge the player tank (was 4.4 ≈ old OBJ footprint).
    static var bananaBlasterTargetLen: Float = 8.2

    /// Hover ride height above terrain (a few feet — whole hull floats).
    static var bananaBlasterHoverClearance: Float = 1.95
    /// Set when the Meshy hover hull is active (vs wheeled OBJ fallback).
    private(set) static var usesHoverRide = false

    /// Soft drop-shadow radius under the hover hull (scaled by tank size).
    static var bananaBlasterHoverShadowRadius: Float = 2.6
    static var bananaBlasterHoverShadowOpacity: CGFloat = 0.62
    /// Altitude where the drop shadow has shrunk away.
    static var bananaBlasterHoverShadowFadeHeight: Float = 12

    private static var template: SCNNode?

    /// Soft black elliptical gaussian (premultiplied alpha).
    private static let hoverShadowImage: CGImage = {
        let dim = 256
        let bytesPerRow = dim * 4
        var pixels = [UInt8](repeating: 0, count: dim * dim * 4)
        let cx = Float(dim - 1) * 0.5
        let cy = Float(dim - 1) * 0.5
        let sigmaX = Float(dim) * 0.20
        let sigmaZ = Float(dim) * 0.16
        for y in 0..<dim {
            for x in 0..<dim {
                let dx = (Float(x) - cx) / sigmaX
                let dy = (Float(y) - cy) / sigmaZ
                let g = exp(-0.5 * (dx * dx + dy * dy))
                let a = max(0, min(1, g))
                let soft = a * a * (3 - 2 * a)
                let alpha = UInt8(soft * 255)
                let i = (y * dim + x) * 4
                pixels[i + 0] = 0
                pixels[i + 1] = 0
                pixels[i + 2] = 0
                pixels[i + 3] = alpha
            }
        }
        let data = CFDataCreate(nil, pixels, pixels.count)!
        let provider = CGDataProvider(data: data)!
        return CGImage(
            width: dim,
            height: dim,
            bitsPerComponent: 8,
            bitsPerPixel: 32,
            bytesPerRow: bytesPerRow,
            space: CGColorSpaceCreateDeviceRGB(),
            bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.premultipliedLast.rawValue),
            provider: provider,
            decode: nil,
            shouldInterpolate: true,
            intent: .defaultIntent
        )!
    }()

    /// True once the player hull is parsed this process.
    static var isCached: Bool { template != nil }

    /// Prefer Meshy Banana Blaster USDZ; fall back to legacy OBJ.
    static func loadBananaTank() throws -> SCNNode {
        if let template {
            let clone = template.clone()
            brightenPeelMaterials(on: clone)
            ensureHoverShadow(on: clone)
            return clone
        }
        if let url = Bundle.module.url(
            forResource: "bananaBlaster",
            withExtension: "usdz",
            subdirectory: "TankModel"
        ) ?? Bundle.module.url(forResource: "bananaBlaster", withExtension: "usdz") {
            return try loadUSDZ(url: url)
        }
        if let url = Bundle.module.url(
            forResource: "banana_tank",
            withExtension: "obj",
            subdirectory: "TankModel"
        ) ?? Bundle.module.url(forResource: "banana_tank", withExtension: "obj") {
            return try loadOBJ(url: url)
        }
        throw LoaderError.missingResource
    }

    private static func loadUSDZ(url: URL) throws -> SCNNode {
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

        // 90° CCW (from above) so nose / guns face +Z like the old tank.
        content.eulerAngles.y = .pi / 2

        brightenPeelMaterials(on: content)

        let visual = SCNNode()
        visual.name = "tankVisual"
        visual.addChildNode(content)

        let (minB, maxB) = visual.boundingBox
        let size = SCNVector3(maxB.x - minB.x, maxB.y - minB.y, maxB.z - minB.z)
        let longest = max(size.x, max(size.y, size.z))
        let targetLen = bananaBlasterTargetLen
        if longest > 0.01 {
            let s = targetLen / Float(longest)
            visual.scale = SCNVector3(s, s, s)
        }

        let midX = (minB.x + maxB.x) * 0.5
        let midZ = (minB.z + maxB.z) * 0.5
        visual.pivot = SCNMatrix4MakeTranslation(midX, minB.y, midZ)
        // Clearance is applied in GameSession via `bananaBlasterHoverClearance`.

        let root = SCNNode()
        root.name = "tank"
        root.addChildNode(visual)
        // Hover hull — gun/tail mounts only, no rubber tires.
        attachHardware(to: root, includeWheels: false)
        attachHoverShadow(to: root)
        usesHoverRide = true

        NSLog(
            "BananaBlaster: USDZ banana blaster loaded bounds y=%.2f..%.2f z=%.2f..%.2f target=%.2f",
            minB.y, maxB.y, minB.z, maxB.z, targetLen
        )
        template = root
        return root.clone()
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

        brightenPeelMaterials(on: visual)

        let scale: Float = 3.88
        visual.scale = SCNVector3(scale, scale, scale)

        let (minB, maxB) = visual.boundingBox
        let midX = (minB.x + maxB.x) * 0.5
        let midZ = (minB.z + maxB.z) * 0.5
        visual.pivot = SCNMatrix4MakeTranslation(midX, minB.y, midZ)

        let root = SCNNode()
        root.name = "tank"
        root.addChildNode(visual)
        attachHardware(to: root, includeWheels: true)
        usesHoverRide = false

        NSLog(
            "BananaBlaster: OBJ tank loaded bounds y=%.2f..%.2f z=%.2f..%.2f",
            minB.y, maxB.y, minB.z, maxB.z
        )
        template = root
        return root.clone()
    }

    /// Keep peel readable outdoors — Meshy chrome metalness goes black without IBL.
    private static func brightenPeelMaterials(on root: SCNNode) {
        let peelEmit = CGFloat(MissionConfig.tankPeelEmission)
        let diffuseBoost = CGFloat(MissionConfig.tankPeelDiffuseBoost)
        root.enumerateHierarchy { node, _ in
            guard let mats = node.geometry?.materials else { return }
            for mat in mats {
                mat.lightingModel = .physicallyBased
                mat.fillMode = .fill
                mat.isDoubleSided = true
                mat.metalness.contents = NSNumber(value: 0.08)
                mat.roughness.contents = NSNumber(value: 0.55)
                if mat.diffuse.contents == nil {
                    mat.diffuse.contents = NSColor(calibratedRed: 1, green: 0.85, blue: 0.2, alpha: 1)
                }
                mat.diffuse.intensity = diffuseBoost
                // Always re-apply — cached templates kept the old hotter emission.
                if let diff = mat.diffuse.contents {
                    mat.emission.contents = diff
                    mat.emission.intensity = peelEmit
                }
            }
        }
    }

    /// Soft drop shadow under the hull (stays on the dirt).
    private static func attachHoverShadow(to root: SCNNode) {
        ensureHoverShadow(on: root)
    }

    static func ensureHoverShadow(on root: SCNNode) {
        root.childNode(withName: "hoverShadow", recursively: false)?.removeFromParentNode()

        let sizeScale = bananaBlasterTargetLen / 4.4
        let r = CGFloat(bananaBlasterHoverShadowRadius * sizeScale)
        let plane = SCNPlane(width: r * 2.2, height: r * 2.9)
        let mat = SCNMaterial()
        mat.lightingModel = .constant
        mat.diffuse.contents = hoverShadowImage
        mat.transparent.contents = hoverShadowImage
        mat.transparencyMode = .aOne
        mat.blendMode = .alpha
        mat.isDoubleSided = true
        mat.writesToDepthBuffer = false
        mat.readsFromDepthBuffer = false
        mat.diffuse.magnificationFilter = .linear
        mat.diffuse.minificationFilter = .linear
        mat.diffuse.mipFilter = .linear
        plane.materials = [mat]

        let node = SCNNode(geometry: plane)
        node.name = "hoverShadow"
        node.castsShadow = false
        node.renderingOrder = 30
        node.opacity = bananaBlasterHoverShadowOpacity
        root.addChildNode(node)
    }

    /// Keep a flat drop shadow on the ground; shrink + fade as the tank climbs.
    static func updateHoverShadow(on tank: SCNNode, groundY: Float, altitude: Float) {
        guard let shadow = tank.childNode(withName: "hoverShadow", recursively: false) else {
            if usesHoverRide { ensureHoverShadow(on: tank) }
            return
        }
        let fadeH = max(0.5, bananaBlasterHoverShadowFadeHeight)
        let t = min(1, max(0, altitude / fadeH))

        // World point on the dirt directly under the tank.
        let world = SIMD3(
            tank.simdWorldPosition.x,
            groundY + 0.18,
            tank.simdWorldPosition.z
        )
        shadow.simdPosition = tank.simdConvertPosition(world, from: nil)
        // Stay flat on the ground even when the hull pitches / rolls.
        let flat = simd_quatf(angle: -.pi / 2, axis: SIMD3(1, 0, 0))
        shadow.simdOrientation = simd_mul(simd_inverse(tank.simdOrientation), flat)

        // Higher → smaller puddle (classic drop shadow), not larger.
        let size = 1.0 - t * 0.78
        shadow.simdScale = SIMD3(size, size, 1)
        let op = bananaBlasterHoverShadowOpacity * CGFloat(1 - t)
        shadow.opacity = op
        shadow.isHidden = op < 0.03
    }

    /// True when this hull is the Meshy hover blaster (has a ground puddle).
    static func isHoverHull(_ tank: SCNNode) -> Bool {
        tank.childNode(withName: "hoverShadow", recursively: false) != nil
    }

    /// Terrain floor for the player tank (hover blaster rides above dirt).
    static func rideHeight(groundY: Float, tank: SCNNode) -> Float {
        groundY + (usesHoverRide || isHoverHull(tank) ? bananaBlasterHoverClearance : 0)
    }

    static func attachHardware(to root: SCNNode, includeWheels: Bool = true) {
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
        eye.position = SCNVector3(0, 1.95, 0.42)
        root.addChildNode(eye)

        let tail = SCNNode()
        tail.name = "tailMuzzle"
        tail.position = SCNVector3(0, 1.08, -1.92)
        root.addChildNode(tail)

        if includeWheels {
            attachWheels(to: root)
        }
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
