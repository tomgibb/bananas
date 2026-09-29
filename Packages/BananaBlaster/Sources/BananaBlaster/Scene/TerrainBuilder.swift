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

enum TerrainBuilder {
    static func make(worldSize: Float = 2400, resolution: Int = 180) -> (node: SCNNode, sampler: TerrainSampler, solids: [TerrainSolid]) {
        var heights = [Float](repeating: 0, count: resolution * resolution)
        let half = worldSize * 0.5
        let step = worldSize / Float(resolution - 1)

        for z in 0..<resolution {
            for x in 0..<resolution {
                let wx = -half + Float(x) * step
                let wz = -half + Float(z) * step
                var h = sin(wx * 0.012) * cos(wz * 0.011) * 11
                h += sin(wx * 0.028 + 0.8) * 5.5
                h += cos(wz * 0.024 - 1.1) * 5
                h += exp(-pow((wx - 280) / 70, 2) - pow((wz + 180) / 58, 2)) * 28
                h += exp(-pow((wx + 340) / 80, 2) - pow((wz - 220) / 64, 2)) * 26
                h += exp(-pow((wx + 80) / 90, 2) - pow((wz + 420) / 72, 2)) * 22
                h += exp(-pow((wx - 200) / 76, 2) - pow((wz - 360) / 68, 2)) * 20
                // Flatten Instant Action pads: home + three enemy assault pads.
                let homePad = sqrt(pow(wx - BaseBuilder.homeXZ.x, 2) + pow(wz - BaseBuilder.homeXZ.y, 2))
                if homePad < 42 {
                    h *= homePad / 42
                }
                for pad in AssaultPad.allCases {
                    let d = sqrt(pow(wx - pad.xz.x, 2) + pow(wz - pad.xz.y, 2))
                    if d < 42 {
                        h *= d / 42
                    }
                }
                // Flatten small aprons at cave mouths.
                for site in CaveSite.allCases {
                    let mx = site.mouthXZ
                    let d = sqrt(pow(wx - mx.x, 2) + pow(wz - mx.y, 2))
                    if d < 14 {
                        h *= d / 14
                    }
                }
                // Soft bowl near map center for the approach corridor.
                let dist = sqrt(wx * wx + wz * wz)
                if dist < 55 {
                    h *= dist / 55
                }
                heights[z * resolution + x] = max(0, h)
            }
        }

        var vertices = [SCNVector3]()
        var normals = [SCNVector3]()
        var uvs = [SIMD2<Float>]()
        var indices = [Int32]()
        vertices.reserveCapacity(resolution * resolution)

        for z in 0..<resolution {
            for x in 0..<resolution {
                let wx = -half + Float(x) * step
                let wz = -half + Float(z) * step
                let wy = heights[z * resolution + x]
                vertices.append(SCNVector3(wx, wy, wz))
                uvs.append(SIMD2(wx / 18, wz / 18))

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
        mat.diffuse.contents = TextureFactory.dirt()
        mat.diffuse.wrapS = .repeat
        mat.diffuse.wrapT = .repeat
        mat.roughness.contents = NSNumber(value: 0.92)
        mat.metalness.contents = NSNumber(value: 0.02)
        geometry.materials = [mat]

        let node = SCNNode(geometry: geometry)
        node.name = "terrain"

        var rng = SeededRNG(seed: 23)
        let rockTex = TextureFactory.dirt(size: 256)
        var solids: [TerrainSolid] = []
        for _ in 0..<120 {
            let rx = rng.nextFloat(in: -half + 40 ... half - 40)
            let rz = rng.nextFloat(in: -half + 40 ... half - 40)
            if sqrt(rx * rx + rz * rz) < 48 { continue }
            // Keep Instant Action pads clear of rocks.
            let homeD = sqrt(pow(rx - BaseBuilder.homeXZ.x, 2) + pow(rz - BaseBuilder.homeXZ.y, 2))
            if homeD < 48 { continue }
            var onPad = false
            for pad in AssaultPad.allCases {
                let d = sqrt(pow(rx - pad.xz.x, 2) + pow(rz - pad.xz.y, 2))
                if d < 48 { onPad = true; break }
            }
            if onPad { continue }
            var nearCave = false
            for site in CaveSite.allCases {
                let mx = site.mouthXZ
                let d = sqrt(pow(rx - mx.x, 2) + pow(rz - mx.y, 2))
                if d < 14 { nearCave = true; break }
            }
            if nearCave { continue }
            let w = rng.nextFloat(in: 6 ... 16)
            let h = rng.nextFloat(in: 4.5 ... 14)
            let d = rng.nextFloat(in: 6 ... 15)
            let yaw = rng.nextFloat(in: 0 ... .pi)
            let gy = heightAtWorld(heights, resolution, worldSize, x: rx, z: rz)

            // Boulder cluster — squashed spheres, not crates.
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
                let lumpR = rng.nextFloat(in: coreR * 0.25 ... coreR * 0.55)
                let lump = SCNSphere(radius: CGFloat(lumpR))
                lump.segmentCount = 10
                lump.materials = [rm]
                let lumpNode = SCNNode(geometry: lump)
                lumpNode.position = SCNVector3(
                    rng.nextFloat(in: -w * 0.35 ... w * 0.35),
                    rng.nextFloat(in: -h * 0.15 ... h * 0.25),
                    rng.nextFloat(in: -d * 0.35 ... d * 0.35)
                )
                lumpNode.scale = SCNVector3(
                    rng.nextFloat(in: 0.7 ... 1.3),
                    rng.nextFloat(in: 0.55 ... 1.0),
                    rng.nextFloat(in: 0.7 ... 1.3)
                )
                boulder.addChildNode(lumpNode)
            }
            node.addChildNode(boulder)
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
