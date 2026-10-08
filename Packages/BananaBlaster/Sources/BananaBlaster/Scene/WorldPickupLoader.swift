import AppKit
import Foundation
import SceneKit
import simd

/// Floating land pills + open-map angler fish / croissant / coffee / hot-dog hazards.
enum WorldPickupLoader {
    enum LoaderError: Error {
        case missingResource
        case emptyScene
    }

    private static var pillTemplate: SCNNode?
    private static var fishTemplate: SCNNode?
    private static var croissantTemplate: SCNNode?
    private static var coffeeTemplate: SCNNode?
    private static var hotDogTemplate: SCNNode?
    private static var hotDogHullTemplate: SCNNode?
    private static var pillFailed = false
    private static var fishFailed = false
    private static var croissantFailed = false
    private static var coffeeFailed = false
    private static var hotDogFailed = false

    static var isWarm: Bool {
        (pillTemplate != nil || pillFailed)
            && (fishTemplate != nil || fishFailed)
            && (croissantTemplate != nil || croissantFailed)
            && (coffeeTemplate != nil || coffeeFailed)
            && (hotDogTemplate != nil || hotDogFailed)
    }

    static func preload() {
        // Drop any stale caches so facing / muzzle fixes always apply after rebuild.
        fishTemplate = nil
        fishFailed = false
        croissantTemplate = nil
        croissantFailed = false
        coffeeTemplate = nil
        coffeeFailed = false
        hotDogTemplate = nil
        hotDogHullTemplate = nil
        hotDogFailed = false
        _ = makePill()
        _ = makeAnglerFish()
        _ = makeCroissant()
        _ = makeCoffeeMaker()
        _ = makeHotDog()
        _ = makeHotDogHull()
    }

    static func makePill() -> SCNNode {
        if let pillTemplate {
            return pillTemplate.clone()
        }
        if pillFailed {
            return proceduralPill()
        }
        guard let url =
            Bundle.module.url(forResource: "pill", withExtension: "usdz", subdirectory: "Pickups")
            ?? Bundle.module.url(forResource: "pill", withExtension: "usdz")
        else {
            pillFailed = true
            NSLog("BananaBlaster: pill.usdz missing — procedural fallback")
            return proceduralPill()
        }
        do {
            // Slightly larger than the banana tank (~3.88 hull scale).
            let root = try loadNormalized(
                url: url,
                name: "pill",
                targetLen: 5.2,
                metal: 0.05,
                rough: 0.35,
                emit: 0.55,
                lightenPink: true
            )
            pillTemplate = root
            NSLog("BananaBlaster: cached pill.usdz")
            return root.clone()
        } catch {
            pillFailed = true
            NSLog("BananaBlaster: pill load failed \(error)")
            return proceduralPill()
        }
    }

    static func makeAnglerFish() -> SCNNode {
        if let fishTemplate {
            return fishTemplate.clone()
        }
        if fishFailed {
            return proceduralFish()
        }
        guard let url =
            Bundle.module.url(forResource: "model", withExtension: "obj", subdirectory: "Hazards/angler")
            ?? Bundle.module.url(forResource: "model", withExtension: "obj")
        else {
            fishFailed = true
            NSLog("BananaBlaster: angler model.obj missing — procedural fallback")
            return proceduralFish()
        }
        do {
            let root = try loadNormalized(
                url: url,
                name: "angler",
                targetLen: 10,
                metal: 0.08,
                rough: 0.55,
                emit: 0.08,
                lightenPink: false
            )
            // OBJ faces −Z; game forward is +Z — spin mesh so nose leads travel.
            if let visual = root.childNode(withName: "anglerVisual", recursively: false) {
                visual.eulerAngles.y = .pi
            }
            fishTemplate = root
            NSLog("BananaBlaster: cached angler fish")
            return root.clone()
        } catch {
            fishFailed = true
            NSLog("BananaBlaster: angler load failed \(error)")
            return proceduralFish()
        }
    }

    private static let pillPink = NSColor(calibratedRed: 1.0, green: 0.72, blue: 0.88, alpha: 1)
    private static let pillGlow = NSColor(calibratedRed: 1.0, green: 0.55, blue: 0.82, alpha: 1)

    private static func loadNormalized(
        url: URL,
        name: String,
        targetLen: Float,
        metal: Float,
        rough: Float,
        emit: CGFloat,
        lightenPink: Bool
    ) throws -> SCNNode {
        let scene = try SCNScene(
            url: url,
            options: [
                .convertToYUp: true,
                .createNormalsIfAbsent: true,
            ]
        )
        let content = SCNNode()
        content.name = "\(name)Mesh"
        for child in scene.rootNode.childNodes {
            content.addChildNode(child.clone())
        }
        guard !content.childNodes.isEmpty else { throw LoaderError.emptyScene }

        content.enumerateHierarchy { node, _ in
            guard let mats = node.geometry?.materials else { return }
            for mat in mats {
                mat.lightingModel = .physicallyBased
                mat.fillMode = .fill
                mat.isDoubleSided = true
                if mat.metalness.contents == nil {
                    mat.metalness.contents = NSNumber(value: metal)
                } else if let n = mat.metalness.contents as? NSNumber, n.floatValue > 0.35 {
                    mat.metalness.contents = NSNumber(value: min(n.floatValue, 0.28))
                }
                if mat.roughness.contents == nil {
                    mat.roughness.contents = NSNumber(value: rough)
                }
                if lightenPink {
                    mat.diffuse.contents = pillPink
                    mat.emission.contents = pillGlow
                    mat.emission.intensity = emit
                    mat.multiply.contents = nil
                } else if mat.emission.contents == nil, let diff = mat.diffuse.contents {
                    mat.emission.contents = diff
                    mat.emission.intensity = emit
                }
            }
        }

        let visual = SCNNode()
        visual.name = "\(name)Visual"
        visual.addChildNode(content)

        let (minB, maxB) = visual.boundingBox
        let size = SCNVector3(maxB.x - minB.x, maxB.y - minB.y, maxB.z - minB.z)
        let longest = max(size.x, max(size.y, size.z))
        if longest > 0.01 {
            let s = targetLen / Float(longest)
            visual.scale = SCNVector3(s, s, s)
        }
        let midX = (minB.x + maxB.x) * 0.5
        let midZ = (minB.z + maxB.z) * 0.5
        visual.pivot = SCNMatrix4MakeTranslation(midX, minB.y, midZ)

        let root = SCNNode()
        root.name = name
        root.addChildNode(visual)
        return root
    }

    private static func proceduralPill() -> SCNNode {
        let root = SCNNode()
        root.name = "pill"
        let visual = SCNNode()
        visual.name = "pillVisual"
        let g = SCNCapsule(capRadius: 1.1, height: 3.6)
        let m = SCNMaterial()
        m.lightingModel = .physicallyBased
        m.diffuse.contents = pillPink
        m.emission.contents = pillGlow
        m.emission.intensity = 0.7
        m.metalness.contents = NSNumber(value: 0.05)
        m.roughness.contents = NSNumber(value: 0.35)
        g.materials = [m]
        let n = SCNNode(geometry: g)
        n.eulerAngles.z = .pi / 2
        n.position = SCNVector3(0, 1.1, 0)
        visual.addChildNode(n)
        root.addChildNode(visual)
        return root
    }

    private static func proceduralFish() -> SCNNode {
        let root = SCNNode()
        root.name = "angler"
        let visual = SCNNode()
        visual.name = "anglerVisual"
        let body = SCNSphere(radius: 2.4)
        body.segmentCount = 14
        let mat = SCNMaterial()
        mat.lightingModel = .physicallyBased
        mat.diffuse.contents = NSColor(calibratedRed: 0.18, green: 0.35, blue: 0.28, alpha: 1)
        mat.emission.contents = NSColor(calibratedRed: 0.2, green: 0.55, blue: 0.35, alpha: 1)
        mat.emission.intensity = 0.2
        body.materials = [mat]
        let bodyNode = SCNNode(geometry: body)
        bodyNode.scale = SCNVector3(1.6, 1.0, 2.2)
        bodyNode.position = SCNVector3(0, 2.2, 0)
        visual.addChildNode(bodyNode)

        let lamp = SCNSphere(radius: 0.35)
        let lm = SCNMaterial()
        lm.lightingModel = .constant
        lm.diffuse.contents = NSColor(calibratedRed: 0.6, green: 1.0, blue: 0.4, alpha: 1)
        lm.emission.contents = NSColor(calibratedRed: 0.6, green: 1.0, blue: 0.4, alpha: 1)
        lm.emission.intensity = 1.2
        lamp.materials = [lm]
        let lampNode = SCNNode(geometry: lamp)
        lampNode.position = SCNVector3(0, 4.2, 2.8)
        visual.addChildNode(lampNode)
        root.addChildNode(visual)
        return root
    }

    static func makeCroissant() -> SCNNode {
        if let croissantTemplate {
            return croissantTemplate.clone()
        }
        if croissantFailed {
            return proceduralCroissant()
        }
        guard let url =
            Bundle.module.url(forResource: "croissant", withExtension: "usdz", subdirectory: "Pickups")
            ?? Bundle.module.url(forResource: "croissant", withExtension: "usdz")
        else {
            croissantFailed = true
            NSLog("BananaBlaster: croissant.usdz missing — procedural fallback")
            return proceduralCroissant()
        }
        do {
            let root = try loadNormalized(
                url: url,
                name: "croissant",
                targetLen: 7.8,
                metal: 0.12,
                rough: 0.48,
                emit: 0.48,
                lightenPink: false
            )
            croissantTemplate = root
            NSLog("BananaBlaster: cached croissant.usdz")
            return root.clone()
        } catch {
            croissantFailed = true
            NSLog("BananaBlaster: croissant load failed \(error)")
            return proceduralCroissant()
        }
    }

    private static func proceduralCroissant() -> SCNNode {
        let root = SCNNode()
        root.name = "croissant"
        let visual = SCNNode()
        visual.name = "croissantVisual"
        let gold = NSColor(calibratedRed: 0.92, green: 0.68, blue: 0.22, alpha: 1)
        let crust = NSColor(calibratedRed: 0.72, green: 0.42, blue: 0.12, alpha: 1)
        let mat = SCNMaterial()
        mat.lightingModel = .physicallyBased
        mat.diffuse.contents = gold
        mat.emission.contents = crust
        mat.emission.intensity = 0.52
        mat.metalness.contents = NSNumber(value: 0.1)
        mat.roughness.contents = NSNumber(value: 0.5)
        let torus = SCNTorus(ringRadius: 2.0, pipeRadius: 0.7)
        torus.materials = [mat]
        let n = SCNNode(geometry: torus)
        n.eulerAngles.x = .pi / 2
        n.eulerAngles.z = 0.35
        n.scale = SCNVector3(1.15, 0.55, 1)
        n.position = SCNVector3(0, 1.6, 0)
        visual.addChildNode(n)
        root.addChildNode(visual)
        return root
    }

    static func makeCoffeeMaker() -> SCNNode {
        if let coffeeTemplate {
            return coffeeTemplate.clone()
        }
        if coffeeFailed {
            return proceduralCoffeeMaker()
        }
        guard let url =
            Bundle.module.url(forResource: "coffeeMaker", withExtension: "usdz", subdirectory: "Pickups")
            ?? Bundle.module.url(forResource: "coffeeMaker", withExtension: "usdz")
        else {
            coffeeFailed = true
            NSLog("BananaBlaster: coffeeMaker.usdz missing — procedural fallback")
            return proceduralCoffeeMaker()
        }
        do {
            let root = try loadNormalized(
                url: url,
                name: "coffeeMaker",
                targetLen: 6.8,
                metal: 0.18,
                rough: 0.4,
                emit: 0.44,
                lightenPink: false
            )
            coffeeTemplate = root
            NSLog("BananaBlaster: cached coffeeMaker.usdz")
            return root.clone()
        } catch {
            coffeeFailed = true
            NSLog("BananaBlaster: coffeeMaker load failed \(error)")
            return proceduralCoffeeMaker()
        }
    }

    private static func proceduralCoffeeMaker() -> SCNNode {
        let root = SCNNode()
        root.name = "coffeeMaker"
        let visual = SCNNode()
        visual.name = "coffeeMakerVisual"
        let chrome = NSColor(calibratedRed: 0.75, green: 0.72, blue: 0.68, alpha: 1)
        let brew = NSColor(calibratedRed: 0.28, green: 0.14, blue: 0.08, alpha: 1)
        let body = SCNCylinder(radius: 1.35, height: 3.0)
        let bm = SCNMaterial()
        bm.lightingModel = .physicallyBased
        bm.diffuse.contents = chrome
        bm.emission.contents = chrome
        bm.emission.intensity = 0.30
        bm.metalness.contents = NSNumber(value: 0.55)
        bm.roughness.contents = NSNumber(value: 0.28)
        body.materials = [bm]
        let bodyNode = SCNNode(geometry: body)
        bodyNode.position = SCNVector3(0, 1.7, 0)
        visual.addChildNode(bodyNode)
        let pot = SCNSphere(radius: 0.85)
        let pm = SCNMaterial()
        pm.lightingModel = .physicallyBased
        pm.diffuse.contents = brew
        pm.emission.contents = brew
        pm.emission.intensity = 0.6
        pot.materials = [pm]
        let potNode = SCNNode(geometry: pot)
        potNode.scale = SCNVector3(1, 0.85, 1)
        potNode.position = SCNVector3(0, 1.0, 1.05)
        visual.addChildNode(potNode)
        root.addChildNode(visual)
        return root
    }

    /// World pickup — mustard hot dog floating over the dirt.
    static func makeHotDog() -> SCNNode {
        if let hotDogTemplate {
            return hotDogTemplate.clone()
        }
        let pickupLen = MissionConfig.hotDogPickupTargetLen
        if hotDogFailed {
            return proceduralHotDog(name: "hotDog", targetLen: pickupLen)
        }
        guard let url =
            Bundle.module.url(forResource: "hotDog", withExtension: "usdz", subdirectory: "Pickups")
            ?? Bundle.module.url(forResource: "hotDog", withExtension: "usdz")
        else {
            hotDogFailed = true
            NSLog("BananaBlaster: hotDog.usdz missing — procedural fallback")
            return proceduralHotDog(name: "hotDog", targetLen: pickupLen)
        }
        do {
            let root = try loadNormalized(
                url: url,
                name: "hotDog",
                targetLen: pickupLen,
                metal: 0.06,
                rough: 0.55,
                emit: 0.42,
                lightenPink: false
            )
            orientHotDogNoseForward(root)
            hotDogTemplate = root
            NSLog("BananaBlaster: cached hotDog.usdz")
            return root.clone()
        } catch {
            hotDogFailed = true
            NSLog("BananaBlaster: hotDog load failed \(error)")
            return proceduralHotDog(name: "hotDog", targetLen: pickupLen)
        }
    }

    /// Player hull while MUSTARD MODE is active.
    /// Built without SceneKit pivots — nose is hard-aligned to local +Z (drive forward).
    static func makeHotDogHull() -> SCNNode {
        if let hotDogHullTemplate {
            return hotDogHullTemplate.clone()
        }
        let hullLen = TankLoader.bananaBlasterTargetLen * 1.05
        if hotDogFailed, hotDogTemplate == nil {
            return proceduralHotDog(name: "hotDogHull", targetLen: hullLen)
        }
        guard let url =
            Bundle.module.url(forResource: "hotDog", withExtension: "usdz", subdirectory: "Pickups")
            ?? Bundle.module.url(forResource: "hotDog", withExtension: "usdz")
        else {
            return proceduralHotDog(name: "hotDogHull", targetLen: hullLen)
        }
        do {
            let root = try loadHotDogNoseForward(url: url, name: "hotDogHull", targetLen: hullLen)
            hotDogHullTemplate = root
            NSLog(
                "BananaBlaster: hotDogHull nose-forward tipZ=%.2f",
                root.boundingBox.max.z
            )
            return root.clone()
        } catch {
            return proceduralHotDog(name: "hotDogHull", targetLen: hullLen)
        }
    }

    /// Load + scale + yaw so the bun's long axis is +Z and the tip sits at +maxZ.
    /// Parent-space AABBs only — a node's own scale/pivot is never trusted for tip math.
    private static func loadHotDogNoseForward(
        url: URL,
        name: String,
        targetLen: Float
    ) throws -> SCNNode {
        let scene = try SCNScene(
            url: url,
            options: [
                .convertToYUp: true,
                .createNormalsIfAbsent: true,
            ]
        )
        let mesh = SCNNode()
        mesh.name = "\(name)Mesh"
        for child in scene.rootNode.childNodes {
            mesh.addChildNode(child.clone())
        }
        guard !mesh.childNodes.isEmpty else { throw LoaderError.emptyScene }

        mesh.enumerateHierarchy { node, _ in
            guard let mats = node.geometry?.materials else { return }
            for mat in mats {
                mat.lightingModel = .physicallyBased
                mat.fillMode = .fill
                mat.isDoubleSided = true
                if mat.metalness.contents == nil {
                    mat.metalness.contents = NSNumber(value: 0.06)
                }
                if mat.roughness.contents == nil {
                    mat.roughness.contents = NSNumber(value: 0.55)
                }
                if mat.emission.contents == nil, let diff = mat.diffuse.contents {
                    mat.emission.contents = diff
                    mat.emission.intensity = 0.38
                }
            }
        }

        // Probe parent sees mesh scale/position in its boundingBox.
        let probe = SCNNode()
        probe.addChildNode(mesh)

        var (minB, maxB) = probe.boundingBox
        let rawLong = max(
            Float(maxB.x - minB.x),
            max(Float(maxB.y - minB.y), Float(maxB.z - minB.z))
        )
        if rawLong > 0.01 {
            let s = targetLen / rawLong
            mesh.scale = SCNVector3(s, s, s)
        }

        // Center on XZ / sit on y=0 (measure from probe so scale counts).
        (minB, maxB) = probe.boundingBox
        mesh.position = SCNVector3(
            mesh.position.x - (minB.x + maxB.x) * 0.5,
            mesh.position.y - minB.y,
            mesh.position.z - (minB.z + maxB.z) * 0.5
        )

        let spinner = SCNNode()
        spinner.name = "\(name)Spinner"
        mesh.removeFromParentNode()
        spinner.addChildNode(mesh)

        let root = SCNNode()
        root.name = name
        let visual = SCNNode()
        visual.name = "\(name)Visual"
        visual.addChildNode(spinner)
        root.addChildNode(visual)

        // Pick the 90° yaw that makes Z the long axis and +Z the tip.
        var bestYaw: CGFloat = 0
        var bestScore: Float = -Float.greatestFiniteMagnitude
        for k in 0..<4 {
            let yaw = CGFloat(k) * (.pi / 2)
            spinner.eulerAngles.y = yaw
            let (bmin, bmax) = root.boundingBox
            let sx = Float(bmax.x - bmin.x)
            let sz = Float(bmax.z - bmin.z)
            let score = sz * 3 - sx + Float(bmax.z) * 2 - abs(Float(bmin.x + bmax.x))
            if score > bestScore {
                bestScore = score
                bestYaw = yaw
            }
        }
        spinner.eulerAngles.y = bestYaw

        // Re-center after yaw (measure root AABB, nudge spinner).
        (minB, maxB) = root.boundingBox
        spinner.position = SCNVector3(
            spinner.position.x - (minB.x + maxB.x) * 0.5,
            spinner.position.y - minB.y,
            spinner.position.z - (minB.z + maxB.z) * 0.5
        )

        (minB, maxB) = root.boundingBox
        let tipZ = Float(maxB.z)
        NSLog(
            "BananaBlaster: hotDog hull AABB x=%.1f..%.1f z=%.1f..%.1f tipZ=%.2f yaw=%.0f°",
            minB.x, maxB.x, minB.z, maxB.z, tipZ, bestYaw * 180 / .pi
        )
        // Guaranteed: length along Z, tip at +tipZ. Fail loud in logs if still sideways.
        let sx = Float(maxB.x - minB.x)
        let sz = Float(maxB.z - minB.z)
        if sx > sz {
            NSLog("BananaBlaster: hotDog hull still sideways — forcing extra +90°")
            spinner.eulerAngles.y += .pi / 2
            (minB, maxB) = root.boundingBox
            spinner.position = SCNVector3(
                spinner.position.x - (minB.x + maxB.x) * 0.5,
                spinner.position.y - minB.y,
                spinner.position.z - (minB.z + maxB.z) * 0.5
            )
        }
        return root
    }

    /// World pickups — same nose-forward orientation as the player hull.
    private static func orientHotDogNoseForward(_ root: SCNNode) {
        // Pickups can keep the simple path; player hull uses loadHotDogNoseForward.
        guard let visual = root.childNodes.first(where: { $0.name?.hasSuffix("Visual") == true })
            ?? root.childNodes.first
        else { return }
        visual.eulerAngles = SCNVector3(0, 0, 0)
        var (minB, maxB) = root.boundingBox
        if Float(maxB.x - minB.x) > Float(maxB.z - minB.z) {
            visual.eulerAngles.y = .pi / 2
        }
        (minB, maxB) = root.boundingBox
        if abs(Float(minB.z)) > abs(Float(maxB.z)) {
            visual.eulerAngles.y += .pi
        }
    }

    private static func proceduralHotDog(name: String, targetLen: Float) -> SCNNode {
        let root = SCNNode()
        root.name = name
        let visual = SCNNode()
        visual.name = "\(name)Visual"
        let bun = NSColor(calibratedRed: 0.82, green: 0.55, blue: 0.22, alpha: 1)
        let dog = NSColor(calibratedRed: 0.72, green: 0.28, blue: 0.18, alpha: 1)
        let mustard = NSColor(calibratedRed: 0.92, green: 0.78, blue: 0.12, alpha: 1)
        func mat(_ c: NSColor, emit: Float = 0.36) -> SCNMaterial {
            let m = SCNMaterial()
            m.lightingModel = .physicallyBased
            m.diffuse.contents = c
            m.emission.contents = c
            m.emission.intensity = CGFloat(emit)
            m.metalness.contents = NSNumber(value: 0.05)
            m.roughness.contents = NSNumber(value: 0.55)
            return m
        }
        let bunGeo = SCNCapsule(capRadius: 0.85, height: 4.2)
        bunGeo.materials = [mat(bun)]
        let bunNode = SCNNode(geometry: bunGeo)
        bunNode.eulerAngles.z = .pi / 2
        bunNode.position = SCNVector3(0, 1.0, 0)
        visual.addChildNode(bunNode)
        let dogGeo = SCNCapsule(capRadius: 0.55, height: 3.6)
        dogGeo.materials = [mat(dog, emit: 0.42)]
        let dogNode = SCNNode(geometry: dogGeo)
        dogNode.eulerAngles.z = .pi / 2
        dogNode.position = SCNVector3(0, 1.25, 0)
        visual.addChildNode(dogNode)
        let squirt = SCNCapsule(capRadius: 0.12, height: 3.2)
        squirt.materials = [mat(mustard, emit: 0.68)]
        let squirtNode = SCNNode(geometry: squirt)
        squirtNode.eulerAngles.z = .pi / 2
        squirtNode.position = SCNVector3(0, 1.55, 0)
        visual.addChildNode(squirtNode)
        let (minB, maxB) = visual.boundingBox
        let size = SCNVector3(maxB.x - minB.x, maxB.y - minB.y, maxB.z - minB.z)
        let longest = max(size.x, max(size.y, size.z))
        if longest > 0.01 {
            let s = targetLen / Float(longest)
            visual.scale = SCNVector3(s, s, s)
        }
        root.addChildNode(visual)
        if name == "hotDogHull" {
            let (bmin, bmax) = root.boundingBox
            let muzzle = SCNNode()
            muzzle.name = "mustardMuzzle"
            muzzle.position = SCNVector3(
                (bmin.x + bmax.x) * 0.5,
                bmin.y + (bmax.y - bmin.y) * 0.65,
                bmax.z + 0.15
            )
            root.addChildNode(muzzle)
        }
        return root
    }

    /// Drop cached hull so nose-forward rebuild picks up code changes.
    static func invalidateHotDogHullCache() {
        hotDogHullTemplate = nil
    }
}
