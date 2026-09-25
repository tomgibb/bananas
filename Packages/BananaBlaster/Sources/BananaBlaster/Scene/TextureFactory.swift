import AppKit
import CoreGraphics

enum TextureFactory {
    /// Lunar regolith — cool gray dust with crater grit, ~10% darker than a mid Moon albedo.
    static func dirt(size: Int = 512) -> NSImage {
        pixels(size: size) { x, y, n in
            let nx = Float(x) / Float(n)
            let ny = Float(n - 1 - y) / Float(n)
            var v = fbm(nx * 8, ny * 8)
            v += fbm(nx * 28, ny * 28) * 0.35
            let rock = fbm(nx * 3 + 9, ny * 3 + 2)
            let mare = fbm(nx * 1.6 - 4, ny * 1.6 + 7)
            // Mid Moon highland/mare gray, then pull 10% darker.
            var gray = 0.42 + v * 0.22 + rock * 0.10 - mare * 0.08
            gray = max(0.08, min(0.72, gray)) * 0.90
            // Slight cool cast like Apollo surface photos (not Mars dust).
            let r = gray * 0.98
            let g = gray * 0.96
            let b = gray * 0.94 + 0.008
            return (r, g, b)
        }
    }

    static func stars(size: Int = 512) -> NSImage {
        pixels(size: size) { x, y, n in
            let h = hash(x &* 374_761 &+ y &* 668_265)
            if h > 0.997 {
                let s = 0.6 + hash(x &* 13 &+ y) * 0.4
                return (s, s, s + 0.05)
            }
            if h > 0.993 {
                let s = 0.25 + hash(y &* 7 &+ x) * 0.2
                return (s * 0.8, s * 0.85, s)
            }
            return (0.02, 0.03, 0.05)
        }
    }

    static func gasGiant(size: Int = 512) -> NSImage {
        pixels(size: size) { x, y, n in
            let nx = Float(x) / Float(n)
            let ny = Float(y) / Float(n)
            let band = sin((ny + fbm(nx * 4, ny * 2) * 0.08) * 28)
            let storm = fbm(nx * 6 + 2, ny * 6)
            let r = 0.62 + band * 0.18 + storm * 0.08
            let g = 0.42 + band * 0.1
            let b = 0.28 + storm * 0.12
            return (r, g, b)
        }
    }

    static func metal(size: Int = 128) -> NSImage {
        pixels(size: size) { x, y, n in
            let nx = Float(x) / Float(n)
            let ny = Float(y) / Float(n)
            let v = 0.18 + fbm(nx * 10, ny * 10) * 0.12
            return (v, v + 0.04, v + 0.05)
        }
    }

    /// Scratched dusty plate. `tint` is olive / rust / gunmetal.
    static func armor(tint: NSColor, size: Int = 256) -> NSImage {
        let rgb = tint.usingColorSpace(.genericRGB) ?? tint
        let tr = Float(rgb.redComponent)
        let tg = Float(rgb.greenComponent)
        let tb = Float(rgb.blueComponent)
        return pixels(size: size) { x, y, n in
            let nx = Float(x) / Float(n)
            let ny = Float(y) / Float(n)
            let grain = fbm(nx * 14, ny * 14)
            let scratch = fbm(nx * 40 + 3, ny * 6)
            let dirt = fbm(nx * 5 - 2, ny * 5 + 8)
            let shade = 0.72 + grain * 0.22 - scratch * 0.12 - dirt * 0.08
            return (tr * shade, tg * shade, tb * shade)
        }
    }

    /// Soft wood grain for lander legs.
    static func wood(size: Int = 256) -> NSImage {
        pixels(size: size) { x, y, n in
            let nx = Float(x) / Float(n)
            let ny = Float(y) / Float(n)
            let rings = sin((nx * 9 + fbm(nx * 3, ny * 14) * 0.35) * .pi * 2)
            let grain = fbm(nx * 2, ny * 22)
            let shade = 0.55 + rings * 0.12 + grain * 0.18
            return (0.42 * shade, 0.28 * shade, 0.14 * shade)
        }
    }

    /// Bright candy-apple peel with soft speckles and a faint highlight.
    static func applePeel(size: Int = 256) -> NSImage {
        pixels(size: size) { x, y, n in
            let nx = Float(x) / Float(n)
            let ny = Float(y) / Float(n)
            let speck = fbm(nx * 18, ny * 18)
            let blush = fbm(nx * 4 + 2, ny * 3 - 1)
            let highlight = exp(-pow((nx - 0.32) * 3.2, 2) - pow((ny - 0.28) * 3.8, 2))
            var r = 0.92 + speck * 0.06 + blush * 0.04 + highlight * 0.12
            var g = 0.08 + speck * 0.04 + blush * 0.03 + highlight * 0.18
            var b = 0.10 + speck * 0.02 + highlight * 0.08
            // Occasional darker freckle
            if hash(x &* 91 &+ y &* 17) > 0.985 {
                r *= 0.72
                g *= 0.55
                b *= 0.55
            }
            return (min(1, r), min(1, g), min(1, b))
        }
    }

    private static func pixels(size: Int, pick: (Int, Int, Int) -> (Float, Float, Float)) -> NSImage {
        let bytes = size * size * 4
        var data = [UInt8](repeating: 0, count: bytes)
        for y in 0..<size {
            for x in 0..<size {
                let (r, g, b) = pick(x, y, size)
                let i = (y * size + x) * 4
                data[i] = UInt8(clamping: Int(max(0, min(1, r)) * 255))
                data[i + 1] = UInt8(clamping: Int(max(0, min(1, g)) * 255))
                data[i + 2] = UInt8(clamping: Int(max(0, min(1, b)) * 255))
                data[i + 3] = 255
            }
        }
        let cs = CGColorSpaceCreateDeviceRGB()
        let image: CGImage? = data.withUnsafeMutableBytes { raw in
            guard let ctx = CGContext(
                data: raw.baseAddress,
                width: size,
                height: size,
                bitsPerComponent: 8,
                bytesPerRow: size * 4,
                space: cs,
                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
            ) else { return nil }
            return ctx.makeImage()
        }
        guard let cg = image else {
            return NSImage(size: NSSize(width: size, height: size))
        }
        return NSImage(cgImage: cg, size: NSSize(width: size, height: size))
    }

    private static func hash(_ n: Int) -> Float {
        var x = UInt32(truncatingIfNeeded: n)
        x &+= 0x6D2B79F5
        x = (x ^ (x >> 15)) &* 0x85EBCA6B
        x = (x ^ (x >> 13)) &* 0xC2B2AE35
        x = x ^ (x >> 16)
        return Float(x) / Float(UInt32.max)
    }

    private static func noise(_ x: Float, _ y: Float) -> Float {
        let xi = Int(floor(x))
        let yi = Int(floor(y))
        let xf = x - floor(x)
        let yf = y - floor(y)
        let u = xf * xf * (3 - 2 * xf)
        let v = yf * yf * (3 - 2 * yf)
        let a = hash(xi &* 374_761 &+ yi &* 668_265)
        let b = hash((xi + 1) &* 374_761 &+ yi &* 668_265)
        let c = hash(xi &* 374_761 &+ (yi + 1) &* 668_265)
        let d = hash((xi + 1) &* 374_761 &+ (yi + 1) &* 668_265)
        return a + (b - a) * u + (c - a) * v + (a - b - c + d) * u * v
    }

    private static func fbm(_ x: Float, _ y: Float) -> Float {
        var a: Float = 0.5
        var f: Float = 1
        var s: Float = 0
        for _ in 0..<5 {
            s += noise(x * f, y * f) * a
            a *= 0.5
            f *= 2.05
        }
        return s
    }
}
