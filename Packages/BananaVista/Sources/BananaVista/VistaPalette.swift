import AppKit

/// 256-entry CLUT for painting shapes — classic Mac palette energy, not a floor texture.
enum VistaPalette {
    static let swatchCount = 256
    static let columns = 32
    static let rows = 8

    static let colors: [NSColor] = makeCLUT()

    static func nsColor(at index: Int) -> NSColor {
        let i = ((index % swatchCount) + swatchCount) % swatchCount
        return colors[i]
    }

    private static func makeCLUT() -> [NSColor] {
        var colors: [NSColor] = []
        // 6×6×6 Web-safe-ish cube (216).
        for r in 0..<6 {
            for g in 0..<6 {
                for b in 0..<6 {
                    colors.append(NSColor(
                        calibratedRed: CGFloat(r) / 5,
                        green: CGFloat(g) / 5,
                        blue: CGFloat(b) / 5,
                        alpha: 1
                    ))
                }
            }
        }
        // Saturated primaries / secondaries for the “hip” rows.
        let accents: [(CGFloat, CGFloat, CGFloat)] = [
            (1, 0, 0), (1, 0.5, 0), (1, 1, 0), (0.5, 1, 0),
            (0, 1, 0), (0, 1, 0.5), (0, 1, 1), (0, 0.5, 1),
            (0, 0, 1), (0.5, 0, 1), (1, 0, 1), (1, 0, 0.5),
            (1, 0.85, 0.2), (0.95, 0.45, 0.75), (0.45, 0.85, 0.3), (0.2, 0.55, 0.95),
        ]
        for a in accents {
            colors.append(NSColor(calibratedRed: a.0, green: a.1, blue: a.2, alpha: 1))
        }
        // Fill remaining with a gray ramp to 256. Stay in calibrated RGB —
        // `calibratedWhite` throws on `.redComponent`.
        while colors.count < swatchCount {
            let t = min(1, max(0, CGFloat(colors.count - 216 - accents.count) / CGFloat(max(1, swatchCount - 216 - accents.count - 1))))
            colors.append(NSColor(calibratedRed: t, green: t, blue: t, alpha: 1))
        }
        return Array(colors.prefix(swatchCount))
    }

    /// RGB components. Grayscale colors are converted first; `.redComponent` throws on them.
    static func components(_ color: NSColor) -> (CGFloat, CGFloat, CGFloat) {
        if let rgb = color.usingColorSpace(.deviceRGB) ?? color.usingColorSpace(.genericRGB) {
            return (rgb.redComponent, rgb.greenComponent, rgb.blueComponent)
        }
        let white = color.whiteComponent
        return (white, white, white)
    }
}
