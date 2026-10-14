import Foundation
import SceneKit
import simd

enum BananaMesh {
    static func makeGeometry() -> SCNGeometry {
        let segments = 24
        let radial = 10
        var positions: [SCNVector3] = []
        var normals: [SCNVector3] = []
        var indices: [Int32] = []

        for i in 0...segments {
            let t = Float(i) / Float(segments)
            let angle = (-0.85 + 1.7 * t) * Float.pi
            let spine = SIMD3<Float>(
                cos(angle) * 1.1,
                sin(t * Float.pi) * 0.22,
                sin(angle) * 0.55
            )
            let radius = 0.06 + 0.18 * sin(t * Float.pi)

            let nextT = min(1, t + 0.02)
            let nextAngle = (-0.85 + 1.7 * nextT) * Float.pi
            let next = SIMD3<Float>(
                cos(nextAngle) * 1.1,
                sin(nextT * Float.pi) * 0.22,
                sin(nextAngle) * 0.55
            )
            let tangent = simd_normalize(next - spine)
            var normal = simd_normalize(simd_cross(tangent, SIMD3(0, 1, 0)))
            if simd_length(normal) < 0.001 { normal = SIMD3(1, 0, 0) }
            let binormal = simd_normalize(simd_cross(normal, tangent))

            for j in 0..<radial {
                let a = Float(j) / Float(radial) * Float.pi * 2
                let offset = (cos(a) * normal + sin(a) * binormal) * radius
                let p = spine + offset
                positions.append(SCNVector3(p.x, p.y, p.z))
                let n = simd_normalize(offset)
                normals.append(SCNVector3(n.x, n.y, n.z))
            }
        }

        for i in 0..<segments {
            for j in 0..<radial {
                let a = Int32(i * radial + j)
                let b = Int32(i * radial + (j + 1) % radial)
                let c = Int32((i + 1) * radial + j)
                let d = Int32((i + 1) * radial + (j + 1) % radial)
                indices.append(contentsOf: [a, c, b, b, c, d])
            }
        }

        return SCNGeometry(
            sources: [
                SCNGeometrySource(vertices: positions),
                SCNGeometrySource(normals: normals),
            ],
            elements: [SCNGeometryElement(indices: indices, primitiveType: .triangles)]
        )
    }
}
