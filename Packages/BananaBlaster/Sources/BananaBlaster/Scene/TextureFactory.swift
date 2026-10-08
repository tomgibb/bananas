import AppKit
import CoreGraphics
import Foundation

enum TextureFactory {
    /// Drop-in albedo names (first match wins). Replace the file, restart Instant Action.
    private static let lunarAlbedoNames = ["lunarRegolith", "terrain", "dirt"]
    private static let lunarAlbedoExtensions = ["jpg", "jpeg", "png", "tif", "tiff"]

    /// `~/Library/Application Support/Bananas/BananaBlaster/Terrain/`
    /// Swap `lunarRegolith.jpg` (or .png/.tif) there — no rebuild needed.
    static var lunarTerrainOverrideDirectory: URL {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? URL(fileURLWithPath: NSTemporaryDirectory())
        return base
            .appendingPathComponent("Bananas", isDirectory: true)
            .appendingPathComponent("BananaBlaster", isDirectory: true)
            .appendingPathComponent("Terrain", isDirectory: true)
    }

    /// Seamless lunar crater albedo: override folder → bundle → procedural.
    static func lunarAlbedo() -> Any {
        if let url = resolveLunarAlbedoURL() {
            NSLog("BananaBlaster: terrain albedo ← %@", url.path)
            return url
        }
        NSLog(
            "BananaBlaster: no lunar albedo — put lunarRegolith.jpg in %@",
            lunarTerrainOverrideDirectory.path
        )
        return dirt()
    }

    /// Aspect (width/height) of the active lunar tile — keeps UVs from stretching.
    static var lunarAlbedoAspect: Float {
        if let url = resolveLunarAlbedoURL(), let img = NSImage(contentsOf: url) {
            let s = img.size
            if s.height > 0 { return Float(s.width / s.height) }
        }
        return 1024 / 642
    }

    /// Prefer Application Support override; seed it from the bundle once if empty.
    private static func resolveLunarAlbedoURL() -> URL? {
        let fm = FileManager.default
        let dir = lunarTerrainOverrideDirectory
        try? fm.createDirectory(at: dir, withIntermediateDirectories: true)

        if let override = firstImage(in: dir) {
            return override
        }

        // First run / empty folder — copy bundled default so the drop folder is obvious.
        if let bundled = bundledLunarAlbedoURL() {
            let dest = dir.appendingPathComponent(bundled.lastPathComponent)
            if !fm.fileExists(atPath: dest.path) {
                try? fm.copyItem(at: bundled, to: dest)
            }
            if fm.fileExists(atPath: dest.path) {
                return dest
            }
            return bundled
        }
        return firstImage(in: dir)
    }

    private static func bundledLunarAlbedoURL() -> URL? {
        for name in lunarAlbedoNames {
            for ext in lunarAlbedoExtensions {
                if let url =
                    Bundle.module.url(forResource: name, withExtension: ext, subdirectory: "Terrain")
                    ?? Bundle.module.url(forResource: name, withExtension: ext)
                {
                    return url
                }
            }
        }
        return nil
    }

    private static func firstImage(in directory: URL) -> URL? {
        let fm = FileManager.default
        // Prefer canonical names, then any supported image in the folder.
        for name in lunarAlbedoNames {
            for ext in lunarAlbedoExtensions {
                let url = directory.appendingPathComponent("\(name).\(ext)")
                if fm.fileExists(atPath: url.path) { return url }
            }
        }
        guard let items = try? fm.contentsOfDirectory(
            at: directory,
            includingPropertiesForKeys: nil,
            options: [.skipsHiddenFiles]
        ) else { return nil }
        let exts = Set(lunarAlbedoExtensions)
        return items.first { exts.contains($0.pathExtension.lowercased()) }
    }

    /// Procedural lunar dust fallback / boulder grit.
    /// Darkness is `MissionConfig.terrainDirtMult` (lower = darker).
    static func dirt(size: Int = 512) -> NSImage {
        let mult = max(0.05, MissionConfig.terrainDirtMult)
        return pixels(size: size) { x, y, n in
            let nx = Float(x) / Float(n)
            let ny = Float(n - 1 - y) / Float(n)
            var v = fbm(nx * 8, ny * 8)
            v += fbm(nx * 28, ny * 28) * 0.35
            let rock = fbm(nx * 3 + 9, ny * 3 + 2)
            let mare = fbm(nx * 1.6 - 4, ny * 1.6 + 7)
            var gray = 0.42 + v * 0.22 + rock * 0.10 - mare * 0.08
            gray = max(0.04, min(0.68, gray)) * mult
            // Slight cool cast like Apollo surface photos (not Mars dust).
            let r = gray * 0.98
            let g = gray * 0.96
            let b = gray * 0.94 + 0.005
            return (r, g, b)
        }
    }

    /// Near-black void with true single-pixel stars (no soft blobs).
    /// Pair with nearest-neighbor sampling on the sky material so SceneKit doesn't blur them.
    static func stars(size: Int = 2048) -> NSImage {
        starsLayer(size: size, seed: 0, brightCut: 0.99972, dimCut: 0.99935, bright: 0.9, dim: 0.45, bg: 0.005)
    }

    /// Far / deep field — denser, dimmer pinpricks on near-black (opaque sky base).
    static func starsFar(size: Int = 2048) -> NSImage {
        starsLayer(size: size, seed: 11, brightCut: 0.99955, dimCut: 0.9989, bright: 0.42, dim: 0.18, bg: 0.005)
    }

    /// Near field — sparser, brighter stars on pure black for additive compositing.
    static func starsNear(size: Int = 2048) -> NSImage {
        starsLayer(size: size, seed: 29, brightCut: 0.99982, dimCut: 0.99955, bright: 1.0, dim: 0.55, bg: 0)
    }

    private static func starsLayer(
        size: Int,
        seed: Int,
        brightCut: Float,
        dimCut: Float,
        bright: Float,
        dim: Float,
        bg: Float
    ) -> NSImage {
        pixels(size: size) { x, y, n in
            let h = hash(x &* 374_761 &+ y &* 668_265 &+ seed &* 97_351)
            if h > brightCut {
                let s = bright * (0.85 + hash(x &* 13 &+ y &+ seed) * 0.15)
                return (s, s, min(1, s + 0.05))
            }
            if h > dimCut {
                let s = dim * (0.7 + hash(y &* 7 &+ x &+ seed) * 0.3)
                return (s * 0.72, s * 0.80, s)
            }
            return (bg, bg, bg * 1.1)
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
