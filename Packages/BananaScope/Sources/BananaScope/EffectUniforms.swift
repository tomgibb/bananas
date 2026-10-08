import Foundation

/// Packed uniform block shared with Visualizer.metal.txt (bands + peak holds).
struct EffectUniforms {
    var time: Float = 0
    var paletteOffset: Float = 0
    var resX: Float = 1
    var resY: Float = 1
    var energy: Float = 0
    var bass: Float = 0
    var mid: Float = 0
    var treble: Float = 0
    var beatPulse: Float = 0
    var syncAmount: Float = 0
    var param0: Float = 0
    var param1: Float = 0
    var param2: Float = 0
    var param3: Float = 0
    var pad0: Float = 0
    var pad1: Float = 0
    var b0: Float = 0
    var b1: Float = 0
    var b2: Float = 0
    var b3: Float = 0
    var b4: Float = 0
    var b5: Float = 0
    var b6: Float = 0
    var b7: Float = 0
    var b8: Float = 0
    var b9: Float = 0
    var b10: Float = 0
    var b11: Float = 0
    var b12: Float = 0
    var b13: Float = 0
    var b14: Float = 0
    var b15: Float = 0
    var p0: Float = 0
    var p1: Float = 0
    var p2: Float = 0
    var p3: Float = 0
    var p4: Float = 0
    var p5: Float = 0
    var p6: Float = 0
    var p7: Float = 0
    var p8: Float = 0
    var p9: Float = 0
    var p10: Float = 0
    var p11: Float = 0
    var p12: Float = 0
    var p13: Float = 0
    var p14: Float = 0
    var p15: Float = 0

    mutating func setBands(_ bands: [Float]) {
        func at(_ index: Int) -> Float {
            index < bands.count ? bands[index] : 0
        }
        b0 = at(0); b1 = at(1); b2 = at(2); b3 = at(3)
        b4 = at(4); b5 = at(5); b6 = at(6); b7 = at(7)
        b8 = at(8); b9 = at(9); b10 = at(10); b11 = at(11)
        b12 = at(12); b13 = at(13); b14 = at(14); b15 = at(15)
    }

    mutating func setPeaks(_ peaks: [Float]) {
        func at(_ index: Int) -> Float {
            index < peaks.count ? peaks[index] : 0
        }
        p0 = at(0); p1 = at(1); p2 = at(2); p3 = at(3)
        p4 = at(4); p5 = at(5); p6 = at(6); p7 = at(7)
        p8 = at(8); p9 = at(9); p10 = at(10); p11 = at(11)
        p12 = at(12); p13 = at(13); p14 = at(14); p15 = at(15)
    }
}

enum Uniforms {
    static var stride: Int { MemoryLayout<EffectUniforms>.stride }
}
