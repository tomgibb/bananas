import Foundation
import simd

enum Palettes {
    private typealias Stop = (Float, SIMD3<Float>)

    static func rgbaBytes(for effect: VisualizerEffect, index: Int) -> [UInt8] {
        bake(stops(for: effect, index: index % 4))
    }

    static func name(for effect: VisualizerEffect, index: Int) -> String {
        names(for: effect)[index % 4]
    }

    private static func names(for effect: VisualizerEffect) -> [String] {
        switch effect {
        case .plasma: return ["VGA Rainbow", "Ice", "Acid", "Sunset"]
        case .fire: return ["Classic", "Blue Flame", "Poison", "White Hot"]
        case .tunnel: return ["Chrome", "Nebula", "Amber", "Vector"]
        case .julia: return ["Escape", "Candy", "Ink", "Gold"]
        case .mandel: return ["Deep Field", "Ember", "Sea", "Mono"]
        case .rotozoom: return ["XOR VGA", "CGA", "Hot Iron", "Mint"]
        case .metaballs: return ["Lava Lamp", "Slime", "Mercury", "Candy"]
        case .starfield: return ["Warp Blue", "Night", "Magenta", "Amber"]
        case .water: return ["Pool", "Oil", "Night Lake", "Toxic"]
        case .voxel: return ["Desert", "Alien", "Snow", "Dusk"]
        case .ifs: return ["Flame", "Fern", "Ice Crystal", "Ember"]
        case .copper: return ["Amiga", "Steel", "Candy Cane", "Phosphor"]
        case .moire: return ["Interference", "Print", "UV", "Paper"]
        case .twister: return ["Chrome Twist", "Rainbow", "Shadow", "Neon"]
        case .kaleido: return ["Jewel", "Prism", "Dark Club", "Pastel"]
        case .glenz: return ["Translucent", "Ruby", "Jade", "Gold Leaf"]
        case .scope: return ["CRT Green", "Amber Terminal", "Ice Trace", "Hot Trace"]
        case .feedback: return ["Video Soup", "VHS", "Laser", "Ghost"]
        }
    }

    private static func stops(for effect: VisualizerEffect, index: Int) -> [Stop] {
        let sets: [[Stop]]
        switch effect {
        case .plasma:
            sets = [
                rainbow,
                [(0, rgb(0, 0, 10)), (0.25, rgb(0, 40, 120)), (0.5, rgb(80, 200, 255)), (0.75, rgb(255, 255, 255)), (1, rgb(20, 0, 80))],
                [(0, rgb(0, 0, 0)), (0.3, rgb(20, 180, 0)), (0.55, rgb(255, 255, 0)), (0.8, rgb(255, 0, 180)), (1, rgb(40, 0, 80))],
                [(0, rgb(20, 0, 40)), (0.3, rgb(220, 40, 20)), (0.6, rgb(255, 160, 40)), (1, rgb(255, 255, 200))],
            ]
        case .fire:
            sets = [
                [(0, rgb(0, 0, 0)), (0.2, rgb(80, 0, 0)), (0.45, rgb(220, 30, 0)), (0.7, rgb(255, 160, 0)), (1, rgb(255, 255, 230))],
                [(0, rgb(0, 0, 8)), (0.25, rgb(0, 20, 80)), (0.5, rgb(0, 120, 255)), (0.8, rgb(180, 240, 255)), (1, rgb(255, 255, 255))],
                [(0, rgb(0, 8, 0)), (0.3, rgb(0, 80, 10)), (0.55, rgb(40, 200, 0)), (0.8, rgb(220, 255, 40)), (1, rgb(255, 255, 220))],
                [(0, rgb(0, 0, 0)), (0.35, rgb(60, 20, 20)), (0.6, rgb(200, 80, 40)), (0.82, rgb(255, 220, 180)), (1, rgb(255, 255, 255))],
            ]
        case .tunnel:
            sets = [
                [(0, rgb(0, 0, 0)), (0.4, rgb(80, 80, 90)), (0.7, rgb(200, 210, 220)), (1, rgb(255, 255, 255))],
                [(0, rgb(8, 0, 20)), (0.35, rgb(80, 0, 120)), (0.65, rgb(0, 80, 255)), (1, rgb(255, 180, 255))],
                [(0, rgb(10, 0, 0)), (0.4, rgb(180, 60, 0)), (0.75, rgb(255, 200, 40)), (1, rgb(255, 255, 220))],
                [(0, rgb(0, 0, 0)), (0.5, rgb(0, 220, 80)), (1, rgb(220, 255, 220))],
            ]
        case .julia:
            sets = [
                [(0, rgb(0, 0, 20)), (0.4, rgb(0, 60, 160)), (0.7, rgb(255, 120, 40)), (1, rgb(255, 255, 200))],
                [(0, rgb(20, 0, 40)), (0.35, rgb(255, 0, 120)), (0.65, rgb(0, 220, 255)), (1, rgb(255, 255, 255))],
                [(0, rgb(0, 0, 0)), (0.5, rgb(40, 40, 50)), (0.8, rgb(180, 180, 200)), (1, rgb(255, 255, 255))],
                [(0, rgb(10, 0, 0)), (0.4, rgb(160, 80, 0)), (0.75, rgb(255, 200, 40)), (1, rgb(255, 255, 230))],
            ]
        case .mandel:
            sets = [
                [(0, rgb(0, 0, 0)), (0.25, rgb(0, 0, 80)), (0.5, rgb(0, 100, 180)), (0.75, rgb(255, 180, 40)), (1, rgb(255, 255, 255))],
                [(0, rgb(0, 0, 0)), (0.4, rgb(120, 0, 0)), (0.7, rgb(255, 80, 0)), (1, rgb(255, 240, 180))],
                [(0, rgb(0, 0, 10)), (0.4, rgb(0, 60, 90)), (0.7, rgb(0, 180, 160)), (1, rgb(220, 255, 255))],
                [(0, rgb(0, 0, 0)), (0.6, rgb(80, 80, 80)), (1, rgb(255, 255, 255))],
            ]
        case .rotozoom:
            sets = [
                [(0, rgb(0, 0, 0)), (0.33, rgb(255, 0, 0)), (0.66, rgb(0, 255, 0)), (1, rgb(0, 0, 255))],
                [(0, rgb(0, 0, 170)), (0.5, rgb(0, 255, 255)), (1, rgb(255, 255, 255))],
                [(0, rgb(0, 0, 0)), (0.4, rgb(180, 20, 0)), (0.75, rgb(255, 160, 0)), (1, rgb(255, 255, 200))],
                [(0, rgb(0, 20, 10)), (0.5, rgb(0, 220, 140)), (1, rgb(220, 255, 230))],
            ]
        case .metaballs:
            sets = [
                [(0, rgb(20, 0, 30)), (0.4, rgb(180, 0, 80)), (0.7, rgb(255, 80, 0)), (1, rgb(255, 240, 120))],
                [(0, rgb(0, 10, 0)), (0.45, rgb(40, 180, 0)), (0.75, rgb(200, 255, 40)), (1, rgb(255, 255, 220))],
                [(0, rgb(10, 10, 16)), (0.5, rgb(120, 130, 150)), (1, rgb(240, 245, 255))],
                [(0, rgb(40, 0, 60)), (0.4, rgb(255, 0, 160)), (0.75, rgb(255, 200, 40)), (1, rgb(255, 255, 255))],
            ]
        case .starfield:
            sets = [
                [(0, rgb(0, 0, 8)), (0.5, rgb(0, 40, 120)), (0.8, rgb(80, 160, 255)), (1, rgb(255, 255, 255))],
                [(0, rgb(0, 0, 0)), (0.7, rgb(20, 20, 40)), (1, rgb(255, 255, 255))],
                [(0, rgb(10, 0, 20)), (0.5, rgb(160, 0, 120)), (1, rgb(255, 200, 255))],
                [(0, rgb(8, 2, 0)), (0.5, rgb(160, 60, 0)), (1, rgb(255, 240, 180))],
            ]
        case .water:
            sets = [
                [(0, rgb(0, 10, 40)), (0.4, rgb(0, 80, 160)), (0.75, rgb(80, 200, 255)), (1, rgb(220, 255, 255))],
                [(0, rgb(10, 0, 20)), (0.45, rgb(80, 0, 60)), (0.75, rgb(40, 180, 80)), (1, rgb(255, 240, 80))],
                [(0, rgb(0, 0, 8)), (0.5, rgb(0, 20, 50)), (1, rgb(120, 180, 220))],
                [(0, rgb(0, 20, 0)), (0.5, rgb(0, 180, 40)), (1, rgb(220, 255, 80))],
            ]
        case .voxel:
            sets = [
                [(0, rgb(20, 8, 0)), (0.35, rgb(160, 80, 20)), (0.65, rgb(220, 180, 80)), (1, rgb(255, 255, 220))],
                [(0, rgb(10, 0, 30)), (0.4, rgb(0, 160, 80)), (0.7, rgb(255, 80, 160)), (1, rgb(255, 255, 180))],
                [(0, rgb(8, 12, 24)), (0.5, rgb(140, 170, 200)), (1, rgb(255, 255, 255))],
                [(0, rgb(20, 0, 40)), (0.4, rgb(220, 40, 20)), (0.75, rgb(255, 160, 40)), (1, rgb(255, 240, 200))],
            ]
        case .ifs:
            sets = [
                [(0, rgb(0, 0, 0)), (0.3, rgb(120, 0, 0)), (0.6, rgb(255, 80, 0)), (0.85, rgb(255, 220, 40)), (1, rgb(255, 255, 255))],
                [(0, rgb(0, 8, 0)), (0.4, rgb(0, 120, 20)), (0.75, rgb(180, 255, 80)), (1, rgb(255, 255, 230))],
                [(0, rgb(0, 0, 20)), (0.4, rgb(0, 80, 160)), (0.75, rgb(160, 220, 255)), (1, rgb(255, 255, 255))],
                [(0, rgb(10, 0, 0)), (0.45, rgb(200, 40, 0)), (0.8, rgb(255, 180, 40)), (1, rgb(255, 255, 220))],
            ]
        case .copper:
            sets = [
                [(0, rgb(0, 0, 0)), (0.25, rgb(80, 20, 0)), (0.5, rgb(220, 120, 20)), (0.75, rgb(255, 220, 80)), (1, rgb(255, 255, 240))],
                [(0, rgb(0, 0, 10)), (0.4, rgb(40, 60, 90)), (0.75, rgb(180, 200, 220)), (1, rgb(255, 255, 255))],
                [(0, rgb(40, 0, 0)), (0.5, rgb(255, 40, 80)), (1, rgb(255, 255, 255))],
                [(0, rgb(0, 8, 0)), (0.5, rgb(0, 220, 40)), (1, rgb(200, 255, 200))],
            ]
        case .moire:
            sets = [
                [(0, rgb(0, 0, 0)), (0.5, rgb(255, 255, 255)), (1, rgb(0, 0, 0))],
                [(0, rgb(20, 16, 8)), (0.5, rgb(200, 180, 140)), (1, rgb(40, 30, 20))],
                [(0, rgb(10, 0, 30)), (0.5, rgb(0, 255, 180)), (1, rgb(255, 0, 200))],
                [(0, rgb(240, 240, 230)), (0.5, rgb(20, 20, 20)), (1, rgb(240, 240, 230))],
            ]
        case .twister:
            sets = [
                [(0, rgb(10, 10, 16)), (0.4, rgb(120, 130, 150)), (0.75, rgb(240, 245, 255)), (1, rgb(80, 80, 90))],
                rainbow,
                [(0, rgb(0, 0, 0)), (0.4, rgb(40, 40, 48)), (0.7, rgb(160, 160, 180)), (1, rgb(255, 255, 255))],
                [(0, rgb(0, 0, 20)), (0.4, rgb(255, 0, 120)), (0.75, rgb(0, 255, 220)), (1, rgb(255, 255, 255))],
            ]
        case .kaleido:
            sets = [
                [(0, rgb(10, 0, 20)), (0.3, rgb(80, 0, 160)), (0.6, rgb(0, 180, 255)), (1, rgb(255, 255, 200))],
                [(0, rgb(0, 0, 0)), (0.33, rgb(255, 0, 80)), (0.66, rgb(0, 255, 180)), (1, rgb(80, 80, 255))],
                [(0, rgb(0, 0, 0)), (0.5, rgb(80, 0, 40)), (1, rgb(255, 40, 120))],
                [(0, rgb(40, 20, 40)), (0.4, rgb(255, 160, 200)), (0.75, rgb(160, 220, 255)), (1, rgb(255, 255, 230))],
            ]
        case .glenz:
            sets = [
                [(0, rgb(0, 0, 20)), (0.45, rgb(40, 80, 200)), (0.8, rgb(180, 220, 255)), (1, rgb(255, 255, 255))],
                [(0, rgb(20, 0, 0)), (0.5, rgb(200, 0, 40)), (1, rgb(255, 200, 200))],
                [(0, rgb(0, 20, 8)), (0.5, rgb(0, 180, 80)), (1, rgb(200, 255, 220))],
                [(0, rgb(20, 10, 0)), (0.5, rgb(200, 150, 20)), (1, rgb(255, 250, 200))],
            ]
        case .scope:
            sets = [
                [(0, rgb(0, 8, 0)), (0.5, rgb(0, 180, 40)), (1, rgb(180, 255, 180))],
                [(0, rgb(12, 6, 0)), (0.5, rgb(220, 140, 20)), (1, rgb(255, 240, 160))],
                [(0, rgb(0, 8, 16)), (0.5, rgb(40, 180, 255)), (1, rgb(220, 255, 255))],
                [(0, rgb(16, 0, 0)), (0.5, rgb(255, 60, 20)), (1, rgb(255, 240, 180))],
            ]
        case .feedback:
            sets = [
                [(0, rgb(0, 0, 0)), (0.35, rgb(80, 0, 80)), (0.65, rgb(0, 180, 255)), (1, rgb(255, 255, 200))],
                [(0, rgb(8, 4, 0)), (0.4, rgb(80, 40, 20)), (0.75, rgb(200, 180, 80)), (1, rgb(255, 240, 200))],
                [(0, rgb(0, 0, 0)), (0.4, rgb(255, 0, 60)), (0.75, rgb(255, 255, 0)), (1, rgb(255, 255, 255))],
                [(0, rgb(0, 0, 8)), (0.5, rgb(40, 80, 120)), (1, rgb(200, 230, 255))],
            ]
        }
        return sets[index]
    }

    private static let rainbow: [Stop] = [
        (0, rgb(0, 0, 0)),
        (0.17, rgb(0, 0, 255)),
        (0.33, rgb(255, 0, 255)),
        (0.5, rgb(255, 0, 0)),
        (0.67, rgb(255, 255, 0)),
        (0.83, rgb(0, 255, 0)),
        (1, rgb(0, 255, 255)),
    ]

    private static func rgb(_ r: Float, _ g: Float, _ b: Float) -> SIMD3<Float> {
        SIMD3(r / 255, g / 255, b / 255)
    }

    private static func bake(_ stops: [Stop]) -> [UInt8] {
        let ordered = stops.sorted { $0.0 < $1.0 }
        var bytes = [UInt8](repeating: 255, count: 256 * 4)
        for i in 0..<256 {
            let t = Float(i) / 255
            var color = ordered.last?.1 ?? SIMD3<Float>(repeating: 0)
            if t <= ordered[0].0 {
                color = ordered[0].1
            } else {
                for s in 1..<ordered.count {
                    if t <= ordered[s].0 {
                        let a = ordered[s - 1]
                        let b = ordered[s]
                        let span = max(b.0 - a.0, 1e-5)
                        let u = (t - a.0) / span
                        color = mix(a.1, b.1, t: u)
                        break
                    }
                }
            }
            bytes[i * 4 + 0] = u8(color.x)
            bytes[i * 4 + 1] = u8(color.y)
            bytes[i * 4 + 2] = u8(color.z)
            bytes[i * 4 + 3] = 255
        }
        return bytes
    }

    private static func mix(_ a: SIMD3<Float>, _ b: SIMD3<Float>, t: Float) -> SIMD3<Float> {
        a + (b - a) * t
    }

    private static func u8(_ v: Float) -> UInt8 {
        UInt8(max(0, min(255, v * 255)))
    }
}
