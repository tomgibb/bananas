import AppKit
import Foundation
import SceneKit
import simd

struct TerrainSampler {
    let resolution: Int
    let worldSize: Float
    let heights: [Float]

    init(resolution: Int, worldSize: Float, heights: [Float]) {
        self.resolution = resolution
        self.worldSize = worldSize
        self.heights = heights
    }

    func height(x: Float, z: Float) -> Float {
        let half = worldSize * 0.5
        let u = (x + half) / worldSize
        let v = (z + half) / worldSize
        guard u >= 0, u <= 1, v >= 0, v <= 1 else { return 0 }
        let fx = u * Float(resolution - 1)
        let fz = v * Float(resolution - 1)
        let x0 = Int(floor(fx))
        let z0 = Int(floor(fz))
        let x1 = min(x0 + 1, resolution - 1)
        let z1 = min(z0 + 1, resolution - 1)
        let tx = fx - Float(x0)
        let tz = fz - Float(z0)
        let h00 = heights[z0 * resolution + x0]
        let h10 = heights[z0 * resolution + x1]
        let h01 = heights[z1 * resolution + x0]
        let h11 = heights[z1 * resolution + x1]
        return Math.lerp(Math.lerp(h00, h10, tx), Math.lerp(h01, h11, tx), tz)
    }

    func normal(x: Float, z: Float) -> SIMD3<Float> {
        let eps: Float = 1.4
        let hL = height(x: x - eps, z: z)
        let hR = height(x: x + eps, z: z)
        let hD = height(x: x, z: z - eps)
        let hU = height(x: x, z: z + eps)
        return normalize(SIMD3(hL - hR, 2 * eps, hD - hU))
    }
}

struct TerrainSolid {
    var x: Float
    var z: Float
    var bottom: Float
    var top: Float
    var halfW: Float
    var halfD: Float
    var yaw: Float
}

/// How a pad sits in the landscape — never a tiny accidental gully.
enum PadLandform {
    /// Broad impact bowl + rim; floor is a real plaza, not a ditch.
    case largeCrater
    /// Raised crown with a flat fighting deck.
    case hilltop
    /// Flat shelf with steep skirts.
    case mesa
}

enum TerrainBuilder {
    /// Pad apron radius — buildings + towers need a flat disk.
    private static let padFlatRadius: Float = 42
    /// How far pad landform stamps reach (must dwarf tiny ambient dips).
    private static let padSiteRadius: Float = 155
    /// Ambient features closer than this to a pad are skipped.
    private static let padClearance: Float = 175
    /// Minimum crater radius allowed anywhere near gameplay (ambient).
    private static let minAmbientCraterRadius: Float = 72
    /// Pad crater floors — always large enough to read as a base plaza.
    private static let padCraterRadius: Float = 118

    static func make(
        worldSize: Float = 2400,
        resolution: Int = 180,
        seed: UInt64 = 23
    ) -> (node: SCNNode, sampler: TerrainSampler, solids: [TerrainSolid]) {
        var rng = SeededRNG(seed: seed)
        let half = worldSize * 0.5
        let step = worldSize / Float(resolution - 1)

        let padAnchors = allPadAnchors()
        let padSites = makePadSites(anchors: padAnchors, rng: &rng)
        let features = makeAmbientFeatures(half: half, padAnchors: padAnchors, rng: &rng)

        var heights = [Float](repeating: 0, count: resolution * resolution)
        for z in 0..<resolution {
            for x in 0..<resolution {
                let wx = -half + Float(x) * step
                let wz = -half + Float(z) * step
                var h = sampleAmbient(wx: wx, wz: wz, features: features)
                h = applyPadSites(h: h, wx: wx, wz: wz, sites: padSites)
                h = flattenAprons(h: h, wx: wx, wz: wz, sites: padSites)
                // Soft bowl near map center for the approach corridor.
                let dist = sqrt(wx * wx + wz * wz)
                if dist < 55 {
                    let centerTarget = averageNearbyPadFloor(sites: padSites, fallback: h)
                    h = Math.lerp(centerTarget * 0.35, h, dist / 55)
                }
                heights[z * resolution + x] = max(0, h)
            }
        }

        var vertices = [SCNVector3]()
        var normals = [SCNVector3]()
        var uvs = [SIMD2<Float>]()
        var indices = [Int32]()
        vertices.reserveCapacity(resolution * resolution)

        let uvScale = max(40, MissionConfig.terrainUVScale)
        let aspect = max(0.5, TextureFactory.lunarAlbedoAspect)
        let uvVScale = uvScale / aspect

        for z in 0..<resolution {
            for x in 0..<resolution {
                let wx = -half + Float(x) * step
                let wz = -half + Float(z) * step
                let wy = heights[z * resolution + x]
                vertices.append(SCNVector3(wx, wy, wz))
                uvs.append(SIMD2(wx / uvScale, wz / uvVScale))

                let hL = heightAt(heights, resolution, x: max(x - 1, 0), z: z)
                let hR = heightAt(heights, resolution, x: min(x + 1, resolution - 1), z: z)
                let hD = heightAt(heights, resolution, x: x, z: max(z - 1, 0))
                let hU = heightAt(heights, resolution, x: x, z: min(z + 1, resolution - 1))
                let n = normalize(SIMD3(hL - hR, 2 * step, hD - hU))
                normals.append(SCNVector3(n.x, n.y, n.z))
            }
        }

        for z in 0..<(resolution - 1) {
            for x in 0..<(resolution - 1) {
                let i0 = Int32(z * resolution + x)
                let i1 = i0 + 1
                let i2 = i0 + Int32(resolution)
                let i3 = i2 + 1
                indices.append(contentsOf: [i0, i2, i1, i1, i2, i3])
            }
        }

        var uvPacked = [Float]()
        uvPacked.reserveCapacity(uvs.count * 2)
        for uv in uvs {
            uvPacked.append(uv.x)
            uvPacked.append(uv.y)
        }

        let srcV = SCNGeometrySource(vertices: vertices)
        let srcN = SCNGeometrySource(normals: normals)
        let srcUV = SCNGeometrySource(
            data: Data(bytes: uvPacked, count: uvPacked.count * 4),
            semantic: .texcoord,
            vectorCount: uvs.count,
            usesFloatComponents: true,
            componentsPerVector: 2,
            bytesPerComponent: 4,
            dataOffset: 0,
            dataStride: 8
        )
        let element = SCNGeometryElement(indices: indices, primitiveType: .triangles)
        let geometry = SCNGeometry(sources: [srcV, srcN, srcUV], elements: [element])

        let mat = SCNMaterial()
        mat.lightingModel = .physicallyBased
        mat.diffuse.contents = TextureFactory.lunarAlbedo()
        mat.diffuse.wrapS = .repeat
        mat.diffuse.wrapT = .repeat
        mat.diffuse.magnificationFilter = .linear
        mat.diffuse.minificationFilter = .linear
        mat.diffuse.mipFilter = .linear
        let dirtMult = max(0.05, min(1.2, MissionConfig.terrainDirtMult))
        mat.multiply.contents = NSColor(
            calibratedWhite: CGFloat(dirtMult),
            alpha: 1
        )
        mat.roughness.contents = NSNumber(value: 0.94)
        mat.metalness.contents = NSNumber(value: 0.02)
        geometry.materials = [mat]

        let node = SCNNode(geometry: geometry)
        node.name = "terrain"

        var rockRng = SeededRNG(seed: seed ^ 0x9E37_79B9)
        let rockTex: Any = TextureFactory.lunarAlbedo()
        var solids: [TerrainSolid] = []
        for _ in 0..<120 {
            let rx = rockRng.nextFloat(in: -half + 40 ... half - 40)
            let rz = rockRng.nextFloat(in: -half + 40 ... half - 40)
            if sqrt(rx * rx + rz * rz) < 48 { continue }
            if nearAnyPad(rx, rz, anchors: padAnchors, radius: 48) { continue }
            var nearCave = false
            for site in CaveSite.allCases {
                let mx = site.mouthXZ
                let d = sqrt(pow(rx - mx.x, 2) + pow(rz - mx.y, 2))
                if d < 14 { nearCave = true; break }
            }
            if nearCave { continue }
            let w = rockRng.nextFloat(in: 6 ... 16)
            let h = rockRng.nextFloat(in: 4.5 ... 14)
            let d = rockRng.nextFloat(in: 6 ... 15)
            let yaw = rockRng.nextFloat(in: 0 ... .pi)
            let gy = heightAtWorld(heights, resolution, worldSize, x: rx, z: rz)

            let boulder = SCNNode()
            boulder.name = "rock"
            boulder.position = SCNVector3(rx, gy + h * 0.28, rz)
            boulder.eulerAngles.y = CGFloat(yaw)
            let rm = SCNMaterial()
            rm.lightingModel = .blinn
            rm.diffuse.contents = rockTex
            rm.roughness.contents = NSNumber(value: 0.92)
            let coreR = max(w, d) * 0.42
            let core = SCNSphere(radius: CGFloat(coreR))
            core.segmentCount = 14
            core.materials = [rm]
            let coreNode = SCNNode(geometry: core)
            coreNode.scale = SCNVector3(w / (coreR * 2), h / (coreR * 2.2), d / (coreR * 2))
            boulder.addChildNode(coreNode)
            for _ in 0..<3 {
                let lumpR = rockRng.nextFloat(in: coreR * 0.25 ... coreR * 0.55)
                let lump = SCNSphere(radius: CGFloat(lumpR))
                lump.segmentCount = 10
                lump.materials = [rm]
                let lumpNode = SCNNode(geometry: lump)
                lumpNode.position = SCNVector3(
                    rockRng.nextFloat(in: -w * 0.35 ... w * 0.35),
                    rockRng.nextFloat(in: -h * 0.15 ... h * 0.25),
                    rockRng.nextFloat(in: -d * 0.35 ... d * 0.35)
                )
                lumpNode.scale = SCNVector3(
                    rockRng.nextFloat(in: 0.7 ... 1.3),
                    rockRng.nextFloat(in: 0.55 ... 1.0),
                    rockRng.nextFloat(in: 0.7 ... 1.3)
                )
                boulder.addChildNode(lumpNode)
            }
            let flat = boulder.flattenedClone()
            flat.name = "rock"
            node.addChildNode(flat)
            solids.append(TerrainSolid(
                x: rx,
                z: rz,
                bottom: gy,
                top: gy + h * 0.84,
                halfW: w * 0.5,
                halfD: d * 0.5,
                yaw: yaw
            ))
        }

        let sampler = TerrainSampler(resolution: resolution, worldSize: worldSize, heights: heights)
        return (node, sampler, solids)
    }

    // MARK: - Pad sites

    private struct PadSite {
        var xz: SIMD2<Float>
        var landform: PadLandform
        /// Absolute floor / deck height the apron flattens toward.
        var floorY: Float
    }

    private static func allPadAnchors() -> [SIMD2<Float>] {
        [BaseBuilder.homeXZ] + AssaultPad.allCases.map(\.xz)
    }

    private static func makePadSites(anchors: [SIMD2<Float>], rng: inout SeededRNG) -> [PadSite] {
        anchors.enumerated().map { index, xz in
            let landform: PadLandform
            if index == 0 {
                // Home — always a hilltop so the Banana Palace reads as a keep.
                landform = .hilltop
            } else if xz == AssaultPad.bananaPatch.xz {
                // Starter fight — large crater plaza (never a tiny gully).
                landform = .largeCrater
            } else if xz == AssaultPad.skySentinel.xz {
                landform = .mesa
            } else {
                switch Int(rng.next() % 3) {
                case 0: landform = .largeCrater
                case 1: landform = .hilltop
                default: landform = .mesa
                }
            }

            let floorY: Float
            switch landform {
            case .largeCrater:
                floorY = rng.nextFloat(in: 4 ... 10)
            case .hilltop:
                floorY = rng.nextFloat(in: 22 ... 34)
            case .mesa:
                floorY = rng.nextFloat(in: 18 ... 28)
            }
            return PadSite(xz: xz, landform: landform, floorY: floorY)
        }
    }

    private static func applyPadSites(h: Float, wx: Float, wz: Float, sites: [PadSite]) -> Float {
        var out = h
        for site in sites {
            let d = hypot(wx - site.xz.x, wz - site.xz.y)
            let outer = padSiteRadius
            if d > outer * 1.35 { continue }
            let stamped = padLandformHeight(wx: wx, wz: wz, site: site)
            let blend: Float
            if d < padFlatRadius {
                blend = 1
            } else if d < outer {
                let t = (d - padFlatRadius) / (outer - padFlatRadius)
                blend = 1 - t * t * (3 - 2 * t)
            } else {
                let t = (d - outer) / (outer * 0.35)
                blend = max(0, 1 - t)
            }
            out = Math.lerp(out, stamped, blend)
        }
        return out
    }

    private static func padLandformHeight(wx: Float, wz: Float, site: PadSite) -> Float {
        let dx = wx - site.xz.x
        let dz = wz - site.xz.y
        let d = hypot(dx, dz)
        switch site.landform {
        case .largeCrater:
            let craterDelta = crater(wx, wz, site.xz.x, site.xz.y, padCraterRadius, 20, 16)
            // Floor of the bowl settles on floorY; rim rises above.
            return site.floorY + craterDelta + 20
        case .hilltop:
            let rise = hill(wx, wz, site.xz.x, site.xz.y, 95, 88, site.floorY)
            // Soft crown so the flatten apron sits on a real summit.
            let crown = max(0, 1 - d / 55)
            return rise + crown * 4
        case .mesa:
            return mesa(wx, wz, site.xz.x, site.xz.y, 78, 70, site.floorY)
        }
    }

    /// Flatten building disks toward each pad's designed floor — never toward y=0.
    private static func flattenAprons(h: Float, wx: Float, wz: Float, sites: [PadSite]) -> Float {
        var out = h
        for site in sites {
            let d = hypot(wx - site.xz.x, wz - site.xz.y)
            if d < padFlatRadius {
                let t = d / padFlatRadius
                // Center → floorY; rim eases back to stamped landform.
                out = Math.lerp(site.floorY, out, t * t)
            }
        }
        for cave in CaveSite.allCases {
            let mx = cave.mouthXZ
            let d = hypot(wx - mx.x, wz - mx.y)
            if d < 14 {
                // Soft apron — ease toward a gentle local height, not y=0.
                let t = d / 14
                let apron = out * (0.55 + 0.45 * t)
                out = Math.lerp(apron, out, t)
            }
        }
        return out
    }

    private static func averageNearbyPadFloor(sites: [PadSite], fallback: Float) -> Float {
        guard !sites.isEmpty else { return fallback }
        let sum = sites.reduce(Float(0)) { $0 + $1.floorY }
        return sum / Float(sites.count)
    }

    // MARK: - Ambient features (seeded each game)

    private enum FeatureKind {
        case hill
        case valley
        case ridge
        case mesa
        case crater
    }

    private struct AmbientFeature {
        var kind: FeatureKind
        var cx: Float
        var cz: Float
        var a: Float
        var b: Float
        var amp: Float
        var extra: Float
    }

    private static func makeAmbientFeatures(
        half: Float,
        padAnchors: [SIMD2<Float>],
        rng: inout SeededRNG
    ) -> [AmbientFeature] {
        var features: [AmbientFeature] = []
        let margin: Float = 80

        func place(
            _ kind: FeatureKind,
            count: Int,
            size: ClosedRange<Float>,
            amp: ClosedRange<Float>,
            extra: ClosedRange<Float> = 0 ... 0,
            minRadius: Float = 0
        ) {
            var placed = 0
            var attempts = 0
            while placed < count && attempts < count * 18 {
                attempts += 1
                let cx = rng.nextFloat(in: -half + margin ... half - margin)
                let cz = rng.nextFloat(in: -half + margin ... half - margin)
                let a = rng.nextFloat(in: size)
                let b = kind == .ridge
                    ? rng.nextFloat(in: size.lowerBound * 0.2 ... size.lowerBound * 0.45)
                    : rng.nextFloat(in: size)
                let reach = max(a, b, minRadius) + 20
                if nearAnyPad(cx, cz, anchors: padAnchors, radius: padClearance + reach * 0.35) {
                    continue
                }
                if hypot(cx, cz) < 70 { continue }
                features.append(AmbientFeature(
                    kind: kind,
                    cx: cx,
                    cz: cz,
                    a: max(a, minRadius),
                    b: max(b, minRadius * 0.7),
                    amp: rng.nextFloat(in: amp),
                    extra: rng.nextFloat(in: extra)
                ))
                placed += 1
            }
        }

        place(.hill, count: 8, size: 65 ... 100, amp: 22 ... 36)
        place(.valley, count: 5, size: 50 ... 260, amp: 12 ... 20)
        place(.ridge, count: 7, size: 90 ... 145, amp: 55 ... 85)
        place(.mesa, count: 4, size: 40 ... 75, amp: 36 ... 52)
        // Ambient craters stay medium+ — no tiny bowls that look like base ditches.
        place(
            .crater,
            count: 8,
            size: minAmbientCraterRadius ... 120,
            amp: 14 ... 24,
            extra: 10 ... 16,
            minRadius: minAmbientCraterRadius
        )

        return features
    }

    private static func sampleAmbient(wx: Float, wz: Float, features: [AmbientFeature]) -> Float {
        // Low-frequency undulation — phase comes from feature list seed indirectly via positions.
        var h = sin(wx * 0.012) * cos(wz * 0.011) * 14
        h += sin(wx * 0.028 + 0.8) * 7
        h += cos(wz * 0.024 - 1.1) * 6.5
        h += sin(wx * 0.007 - wz * 0.009) * 9

        for f in features {
            switch f.kind {
            case .hill:
                h += hill(wx, wz, f.cx, f.cz, f.a, f.b, f.amp)
            case .valley:
                h -= hill(wx, wz, f.cx, f.cz, f.a, f.b, f.amp)
            case .ridge:
                h += ridge(wx, wz, f.cx, f.cz, f.a, f.b, f.amp)
            case .mesa:
                h += mesa(wx, wz, f.cx, f.cz, f.a, f.b, f.amp)
            case .crater:
                h += crater(wx, wz, f.cx, f.cz, f.a, f.amp, f.extra)
            }
        }
        return h
    }

    private static func nearAnyPad(_ x: Float, _ z: Float, anchors: [SIMD2<Float>], radius: Float) -> Bool {
        for p in anchors {
            if hypot(x - p.x, z - p.y) < radius { return true }
        }
        return false
    }

    // MARK: - Primitives

    private static func hill(
        _ wx: Float, _ wz: Float,
        _ cx: Float, _ cz: Float,
        _ sx: Float, _ sz: Float,
        _ amp: Float
    ) -> Float {
        exp(-pow((wx - cx) / sx, 2) - pow((wz - cz) / sz, 2)) * amp
    }

    /// Elongated ridge / cliff wall.
    private static func ridge(
        _ wx: Float, _ wz: Float,
        _ cx: Float, _ cz: Float,
        _ sx: Float, _ sz: Float,
        _ amp: Float
    ) -> Float {
        let nx = (wx - cx) / max(1, sx)
        let nz = (wz - cz) / max(1, sz)
        let g = exp(-(nx * nx * 1.8 + nz * nz))
        return g * amp
    }

    /// Flat-top shelf with steep skirts.
    private static func mesa(
        _ wx: Float, _ wz: Float,
        _ cx: Float, _ cz: Float,
        _ halfW: Float, _ halfD: Float,
        _ amp: Float
    ) -> Float {
        let dx = abs(wx - cx) / max(1, halfW)
        let dz = abs(wz - cz) / max(1, halfD)
        let m = max(dx, dz)
        if m > 1.55 { return 0 }
        let edge = max(0, 1 - m)
        let top = pow(edge, 0.28)
        let skirt: Float = m < 1 ? 1 : exp(-(m - 1) * 5.5)
        return top * skirt * amp
    }

    /// Bowl + raised rim.
    private static func crater(
        _ wx: Float, _ wz: Float,
        _ cx: Float, _ cz: Float,
        _ radius: Float,
        _ depth: Float,
        _ rim: Float
    ) -> Float {
        let d = sqrt(pow(wx - cx, 2) + pow(wz - cz, 2))
        let n = d / max(1, radius)
        if n > 1.45 { return 0 }
        var h: Float = 0
        if n < 1 {
            h -= (1 - n * n) * depth
        }
        h += exp(-pow((n - 1.0) / 0.16, 2)) * rim
        return h
    }

    private static func heightAt(_ heights: [Float], _ res: Int, x: Int, z: Int) -> Float {
        heights[z * res + x]
    }

    private static func heightAtWorld(
        _ heights: [Float],
        _ res: Int,
        _ worldSize: Float,
        x: Float,
        z: Float
    ) -> Float {
        TerrainSampler(resolution: res, worldSize: worldSize, heights: heights).height(x: x, z: z)
    }
}

struct SeededRNG {
    private var state: UInt64
    init(seed: UInt64) { state = seed == 0 ? 1 : seed }

    mutating func next() -> UInt64 {
        state ^= state << 13
        state ^= state >> 7
        state ^= state << 17
        return state
    }

    mutating func nextFloat(in range: ClosedRange<Float>) -> Float {
        let u = Float(next() % 10_000) / 10_000
        return range.lowerBound + (range.upperBound - range.lowerBound) * u
    }
}
