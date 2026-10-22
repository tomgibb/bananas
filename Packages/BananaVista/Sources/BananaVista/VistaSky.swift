import AppKit
import Foundation

/// Sky presets — Poolsuite / ultraleisure soft vacation energy.
enum VistaSkyKind: String, Codable, CaseIterable, Sendable {
    case dusk
    case noon
    case night
    case neonHorizon
    case acidWash
    case chromeVoid
    case liquid

    var title: String {
        switch self {
        case .dusk: return "Dusk"
        case .noon: return "Noon"
        case .night: return "Night"
        case .neonHorizon: return "Pool Pink"
        case .acidWash: return "Coral"
        case .chromeVoid: return "Haze"
        case .liquid: return "Suite"
        }
    }
}

struct VistaSkyRecipe: Equatable, Sendable {
    var seed: UInt64
    var freqA: Float
    var freqB: Float
    var ripple: Float
    var warp: Float
    var hue0: Float
    var hueSweep: Float
    var sat: Float
    var val: Float
    var glow: Float
    /// Soft band count for suite blends.
    var bands: Float
    var grid: Float
    var scan: Float
    var sun: Float
    /// 0 pink pool, 1 peach sunset, 2 aqua lounge, 3 lavender evening.
    var palette: Int

    static func random(seed: UInt64? = nil) -> VistaSkyRecipe {
        var rng = VistaRNG(seed: seed ?? UInt64.random(in: 1...UInt64.max))
        return VistaSkyRecipe(
            seed: rng.seed,
            freqA: rng.next(1.2, 4.0),
            freqB: rng.next(1.4, 4.5),
            ripple: rng.next(1.5, 5.0),
            warp: rng.next(0.15, 0.7),
            hue0: rng.next(0.85, 1.05).truncatingRemainder(dividingBy: 1),
            hueSweep: rng.next(0.08, 0.28),
            sat: rng.next(0.35, 0.7),
            val: rng.next(0.75, 1.0),
            glow: rng.next(0.35, 0.85),
            bands: rng.next(3, 6),
            grid: rng.next(0, 0.25),
            scan: rng.next(0, 0.12),
            sun: rng.next(0.45, 1.0),
            palette: Int(rng.next(0, 3.99))
        )
    }
}

struct VistaRNG {
    private(set) var state: UInt64
    var seed: UInt64 { state == 0 ? 1 : state }

    init(seed: UInt64) {
        state = seed == 0 ? 0xA5A5_F00D_C0DE : seed
    }

    mutating func nextUInt64() -> UInt64 {
        state ^= state >> 12
        state ^= state << 25
        state ^= state >> 27
        return state &* 0x2545F4914F6CDD1D
    }

    mutating func next(_ lo: Float, _ hi: Float) -> Float {
        let u = Float(nextUInt64() % 10_000) / 10_000
        return lo + (hi - lo) * u
    }
}

enum VistaSkyGenerator {
    static func image(
        kind: VistaSkyKind,
        recipe: VistaSkyRecipe,
        accentA: NSColor? = nil,
        accentB: NSColor? = nil,
        size: CGSize = NSSize(width: 512, height: 320)
    ) -> NSImage {
        let a = accentA ?? rgb(1.0, 0.72, 0.82)
        let b = accentB ?? rgb(0.45, 0.82, 0.88)
        switch kind {
        case .liquid:
            return poolsuiteSky(recipe: recipe, accentA: a, accentB: b, size: size)
        case .dusk:
            // softGradient angle 90 runs bottom→top; SceneKit sky maps image top toward horizon,
            // so a (Top) at loc 0 and b (Bottom) at loc 1 = sky top → sky bottom.
            return softGradient(
                stops: [
                    (a.blended(withFraction: 0.55, of: .black) ?? a, 0),
                    (a, 0.45),
                    (b.blended(withFraction: 0.25, of: .white) ?? b, 0.62),
                    (b, 1),
                ],
                size: size,
                sun: true,
                sunColor: a.blended(withFraction: 0.3, of: .white) ?? a
            )
        case .noon:
            return softGradient(
                stops: [
                    (a.blended(withFraction: 0.2, of: .white) ?? a, 0),
                    (NSColor(calibratedWhite: 0.95, alpha: 1), 0.5),
                    (b, 1),
                ],
                size: size,
                sun: true,
                sunColor: rgb(1.0, 0.95, 0.75)
            )
        case .night:
            return softGradient(
                stops: [
                    (a.blended(withFraction: 0.75, of: .black) ?? a, 0),
                    (a.blended(withFraction: 0.45, of: .black) ?? a, 0.55),
                    (b.blended(withFraction: 0.65, of: .black) ?? b, 1),
                ],
                size: size,
                sun: false,
                stars: true
            )
        case .neonHorizon: // Top (a) → Bottom (b)
            return softGradient(
                stops: [
                    (a, 0),
                    (a.blended(withFraction: 0.25, of: .white) ?? a, 0.4),
                    (b.blended(withFraction: 0.2, of: .white) ?? b, 0.7),
                    (b, 1),
                ],
                size: size,
                sun: true,
                sunColor: rgb(1.0, 0.9, 0.7)
            )
        case .acidWash:
            return softGradient(
                stops: [
                    (a, 0),
                    (a.blended(withFraction: 0.35, of: .white) ?? a, 0.3),
                    (b, 0.52),
                    (b.blended(withFraction: 0.2, of: .black) ?? b, 1),
                ],
                size: size,
                sun: true,
                sunColor: a.blended(withFraction: 0.4, of: .white) ?? a
            )
        case .chromeVoid:
            return softGradient(
                stops: [
                    (a.blended(withFraction: 0.35, of: .white) ?? a, 0),
                    (NSColor(calibratedWhite: 0.92, alpha: 1), 0.5),
                    (b.blended(withFraction: 0.4, of: .white) ?? b, 1),
                ],
                size: size,
                sun: false
            )
        }
    }

    /// Soft Poolsuite vacation sky — pastel bands tinted by vibe colors.
    private static func poolsuiteSky(
        recipe: VistaSkyRecipe,
        accentA: NSColor,
        accentB: NSColor,
        size: CGSize
    ) -> NSImage {
        let w = max(64, Int(size.width))
        let h = max(64, Int(size.height))
        guard let rep = NSBitmapImageRep(
            bitmapDataPlanes: nil,
            pixelsWide: w,
            pixelsHigh: h,
            bitsPerSample: 8,
            samplesPerPixel: 4,
            hasAlpha: true,
            isPlanar: false,
            colorSpaceName: .deviceRGB,
            bytesPerRow: w * 4,
            bitsPerPixel: 32
        ), let data = rep.bitmapData else {
            return NSImage(size: size)
        }

        let stops = suitePalette(recipe.palette, accentA: accentA, accentB: accentB)
        let sunAmt = recipe.sun
        let glow = recipe.glow
        let seedPhase = Float(recipe.seed % 10_000) * 0.0013
        let sunX = 0.55 + 0.18 * sin(seedPhase * 2.1)
        let sunY = 0.62 + 0.06 * cos(seedPhase * 1.7)
        let sunR: Float = 0.07 + 0.05 * sunAmt
        let fa = recipe.freqA
        let fb = recipe.freqB

        for y in 0..<h {
            for x in 0..<w {
                let u = Float(x) / Float(w)
                let v = Float(y) / Float(h)
                let skyV = 1 - v // 1 = zenith

                // Soft vertical blend through palette stops
                var t = max(0, min(1, 1 - skyV))
                // Gentle wavy horizon (leisure, not plasma)
                t += 0.04 * sin(u * fa * .pi + seedPhase) * recipe.warp
                t += 0.03 * sin((u + skyV) * fb * .pi)
                t = max(0, min(1, t))

                var color = sampleStops(stops, t: t)

                // Warm horizon bloom
                let horizon = exp(-pow((skyV - 0.45) * 5, 2)) * glow
                color = mixRGB(color.0, color.1, color.2, (1.0, 0.85, 0.7), horizon * 0.45)

                // Soft sun disc
                let sdx = u - sunX
                let sdy = skyV - sunY
                let sunDist = sqrt(sdx * sdx + sdy * sdy)
                if sunDist < sunR {
                    let core = 1 - sunDist / sunR
                    color = mixRGB(color.0, color.1, color.2, (1.0, 0.95, 0.75), core)
                } else if sunDist < sunR * 2.2 {
                    let halo = 1 - (sunDist - sunR) / (sunR * 1.2)
                    color = mixRGB(color.0, color.1, color.2, (1.0, 0.8, 0.85), halo * 0.35 * sunAmt)
                }

                // Soft sun stripes (poolsuite / vapor leisure)
                if skyV < sunY && abs(u - sunX) < 0.22 * sunAmt {
                    let stripe = sin((sunY - skyV) * 38 + seedPhase)
                    if stripe > 0.25 {
                        let fall = max(Float(0), 1 - abs(u - sunX) / (0.22 * sunAmt))
                        color = mixRGB(color.0, color.1, color.2, (1.0, 0.9, 0.65), fall * 0.28 * sunAmt)
                    }
                }

                // Very light grain
                let grain = sin(Float(x * 19 + y * 47) + seedPhase * 11) * 0.015
                color.0 = min(1, max(0, color.0 + CGFloat(grain)))
                color.1 = min(1, max(0, color.1 + CGFloat(grain)))
                color.2 = min(1, max(0, color.2 + CGFloat(grain)))

                let i = (y * w + x) * 4
                data[i] = UInt8(min(255, max(0, Int(color.0 * 255))))
                data[i + 1] = UInt8(min(255, max(0, Int(color.1 * 255))))
                data[i + 2] = UInt8(min(255, max(0, Int(color.2 * 255))))
                data[i + 3] = 255
            }
        }

        let img = NSImage(size: size)
        img.addRepresentation(rep)
        return img
    }

    private static func suitePalette(
        _ index: Int,
        accentA: NSColor,
        accentB: NSColor
    ) -> [(CGFloat, CGFloat, CGFloat)] {
        let a = VistaPalette.components(accentA)
        let b = VistaPalette.components(accentB)
        let midA = mixRGB(a.0, a.1, a.2, (1, 1, 1), 0.25)
        let midB = mixRGB(b.0, b.1, b.2, (1, 1, 1), 0.2)
        // Recipe palette still picks the stop order; accents own the hues.
        switch index % 4 {
        case 0: return [a, midA, midB, b]
        case 1: return [b, a, midA, midB]
        case 2: return [midB, b, a, midA]
        default: return [mixRGB(a.0, a.1, a.2, (0, 0, 0), 0.35), a, midA, b]
        }
    }

    private static func sampleStops(
        _ stops: [(CGFloat, CGFloat, CGFloat)],
        t: Float
    ) -> (CGFloat, CGFloat, CGFloat) {
        guard stops.count >= 2 else { return stops.first ?? (1, 1, 1) }
        let scaled = max(0, min(0.999, t)) * Float(stops.count - 1)
        let idx = Int(scaled)
        let frac = scaled - Float(idx)
        let a = stops[idx]
        let b = stops[min(stops.count - 1, idx + 1)]
        return mixRGB(a.0, a.1, a.2, b, frac)
    }

    private static func softGradient(
        stops: [(NSColor, CGFloat)],
        size: CGSize,
        sun: Bool,
        sunColor: NSColor = NSColor(calibratedRed: 1, green: 0.9, blue: 0.7, alpha: 1),
        stars: Bool = false
    ) -> NSImage {
        let img = NSImage(size: size)
        img.lockFocus()
        let colors = stops.map(\.0)
        let locations = stops.map(\.1)
        NSGradient(colors: colors, atLocations: locations, colorSpace: .deviceRGB)?
            .draw(in: NSRect(origin: .zero, size: size), angle: 90)
        if sun {
            let cx = size.width * 0.62
            let cy = size.height * 0.58
            let r = min(size.width, size.height) * 0.08
            NSGradient(starting: sunColor, ending: sunColor.withAlphaComponent(0))?
                .draw(in: NSBezierPath(ovalIn: NSRect(x: cx - r * 2, y: cy - r * 2, width: r * 4, height: r * 4)),
                      relativeCenterPosition: .zero)
            sunColor.setFill()
            NSBezierPath(ovalIn: NSRect(x: cx - r * 0.55, y: cy - r * 0.55, width: r * 1.1, height: r * 1.1)).fill()
        }
        if stars {
            NSColor.white.withAlphaComponent(0.7).setFill()
            var rng = VistaRNG(seed: 0x57A2)
            for _ in 0..<60 {
                let x = CGFloat(rng.next(0, Float(size.width)))
                let y = CGFloat(rng.next(Float(size.height) * 0.45, Float(size.height)))
                let s = CGFloat(rng.next(0.5, 1.5))
                NSRect(x: x, y: y, width: s, height: s).fill()
            }
        }
        img.unlockFocus()
        return img
    }

    private static func mixRGB(
        _ r: CGFloat,
        _ g: CGFloat,
        _ b: CGFloat,
        _ other: (CGFloat, CGFloat, CGFloat),
        _ t: Float
    ) -> (CGFloat, CGFloat, CGFloat) {
        let tt = CGFloat(max(0, min(1, t)))
        return (
            r + (other.0 - r) * tt,
            g + (other.1 - g) * tt,
            b + (other.2 - b) * tt
        )
    }

    private static func rgb(_ r: CGFloat, _ g: CGFloat, _ b: CGFloat) -> NSColor {
        NSColor(calibratedRed: r, green: g, blue: b, alpha: 1)
    }
}
