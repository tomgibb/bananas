import AppKit

/// Tunable cockpit HUD look. Defaults match the mockup layout.
/// Tweak these — `HUDView` reads them each draw.
enum HUDTheme {
    // MARK: Primary peel yellow (labels, accents)

    static var peelR: CGFloat = 1.0
    static var peelG: CGFloat = 0.84
    static var peelB: CGFloat = 0.12

    // MARK: Dim / secondary peel

    static var peelDimR: CGFloat = 0.82
    static var peelDimG: CGFloat = 0.62
    static var peelDimB: CGFloat = 0.08

    // MARK: Banana flesh (radar rings)

    static var fleshR: CGFloat = 0.98
    static var fleshG: CGFloat = 0.93
    static var fleshB: CGFloat = 0.72

    /// Angled HUD panels — off = fill only, no outline.
    static var drawBoxBorders: Bool = false

    // MARK: Geneva sizes (type roles)
    // Chrome = 16 grid · Status/CTA = exact 24 · Moment = halftone (not Geneva)

    /// Chrome: status bars / right stacks / scope / tips (grid-snapped Geneva).
    static var labelSize: CGFloat = 16
    /// Status / CTA: under-reticle banners, BOARD (E), PRESS SPACE, RESTART, cave — exact 24.
    static var statusPromptSize: CGFloat = 24
    /// Drop from reticle diamond center to status prompt baseline.
    static var reticlePromptDrop: CGFloat = 58

    // MARK: Status bars (HULL / SPRING / CANNON)

    static var hullBarR: CGFloat = 0.55
    static var hullBarG: CGFloat = 0.85
    static var hullBarB: CGFloat = 0.95

    static var springBarR: CGFloat = 0.55
    static var springBarG: CGFloat = 0.92
    static var springBarB: CGFloat = 0.72

    static var cannonBarR: CGFloat = 0.95
    static var cannonBarG: CGFloat = 0.45
    static var cannonBarB: CGFloat = 0.72

    /// Scrap factory bake bar — chrome silver.
    static var buildBarR: CGFloat = 0.78
    static var buildBarG: CGFloat = 0.80
    static var buildBarB: CGFloat = 0.84

    /// Banana Palace HP under the status stack — peel yellow.
    static var bananaHQBarR: CGFloat = 1.0
    static var bananaHQBarG: CGFloat = 0.88
    static var bananaHQBarB: CGFloat = 0.15

    /// Shared width for HULL / SPRING / CANNON so full bars line up.
    static var barWidth: CGFloat = 132
    /// Height unit — HULL = 3×, SPRING / CANNON = 2×.
    static var barHeight: CGFloat = 5
    /// Empty-bar track — higher white = lighter unused portion.
    static var barTrackWhite: CGFloat = 0.38
    static var barTrackAlpha: CGFloat = 0.65

    /// Hull at or below this % triggers the red screen-edge pulse.
    static var lowHullThreshold: Float = 35

    // MARK: Reticle (light teal)

    static var reticleR: CGFloat = 0.55
    static var reticleG: CGFloat = 0.92
    static var reticleB: CGFloat = 0.88

    // MARK: Right-stack weapon colors

    static var zombieTextR: CGFloat = 0.45
    static var zombieTextG: CGFloat = 0.95
    static var zombieTextB: CGFloat = 0.55

    static var bigBananaTextR: CGFloat = 0.55
    static var bigBananaTextG: CGFloat = 0.82
    static var bigBananaTextB: CGFloat = 0.98

    // MARK: Opacity

    static var textAlpha: CGFloat = 1.0
    static var textDimAlpha: CGFloat = 1.0
    static var borderAlpha: CGFloat = 1.0
    static var panelAlpha: CGFloat = 0.42
    static var glassAlpha: CGFloat = 0.55
    static var radarDiscAlpha: CGFloat = 0.9

    // MARK: Stroke weight

    static var borderWidth: CGFloat = 1.6

    // MARK: Soft glow (0 blur or 0 alpha = off)

    static var glowBlur: CGFloat = 0
    static var glowAlpha: CGFloat = 0

    // MARK: Panel metal tint

    static var metalR: CGFloat = 0.07
    static var metalG: CGFloat = 0.07
    static var metalB: CGFloat = 0.08

    // MARK: Derived colors

    static var peel: NSColor {
        NSColor(calibratedRed: peelR, green: peelG, blue: peelB, alpha: 1)
    }

    static var peelDim: NSColor {
        NSColor(calibratedRed: peelDimR, green: peelDimG, blue: peelDimB, alpha: 1)
    }

    static var peelText: NSColor {
        peel.withAlphaComponent(textAlpha)
    }

    static var peelTextDim: NSColor {
        peelDim.withAlphaComponent(textDimAlpha)
    }

    static var peelStroke: NSColor {
        peel.withAlphaComponent(borderAlpha)
    }

    static var flesh: NSColor {
        NSColor(calibratedRed: fleshR, green: fleshG, blue: fleshB, alpha: 1)
    }

    static var fleshStroke: NSColor {
        flesh.withAlphaComponent(borderAlpha > 0 ? borderAlpha : textAlpha)
    }

    static var hullBar: NSColor {
        NSColor(calibratedRed: hullBarR, green: hullBarG, blue: hullBarB, alpha: 1)
    }

    static var springBar: NSColor {
        NSColor(calibratedRed: springBarR, green: springBarG, blue: springBarB, alpha: 1)
    }

    static var cannonBar: NSColor {
        NSColor(calibratedRed: cannonBarR, green: cannonBarG, blue: cannonBarB, alpha: 1)
    }

    static var buildBar: NSColor {
        NSColor(calibratedRed: buildBarR, green: buildBarG, blue: buildBarB, alpha: 1)
    }

    static var bananaHQBar: NSColor {
        NSColor(calibratedRed: bananaHQBarR, green: bananaHQBarG, blue: bananaHQBarB, alpha: 1)
    }

    static var reticle: NSColor {
        NSColor(calibratedRed: reticleR, green: reticleG, blue: reticleB, alpha: 1)
    }

    static var zombieText: NSColor {
        NSColor(calibratedRed: zombieTextR, green: zombieTextG, blue: zombieTextB, alpha: 1)
    }

    static var bigBananaText: NSColor {
        NSColor(calibratedRed: bigBananaTextR, green: bigBananaTextG, blue: bigBananaTextB, alpha: 1)
    }

    static var labelWhite: NSColor {
        NSColor(calibratedWhite: 0.95, alpha: textAlpha)
    }

    static var metal: NSColor {
        NSColor(calibratedRed: metalR, green: metalG, blue: metalB, alpha: panelAlpha)
    }

    static var glass: NSColor {
        NSColor(calibratedRed: 0.08, green: 0.1, blue: 0.12, alpha: glassAlpha)
    }

    static func glowShadow() -> NSShadow {
        let s = NSShadow()
        s.shadowOffset = .zero
        if glowBlur > 0.01, glowAlpha > 0.01 {
            s.shadowBlurRadius = glowBlur
            s.shadowColor = peel.withAlphaComponent(glowAlpha)
        } else {
            s.shadowBlurRadius = 0
            s.shadowColor = nil
        }
        return s
    }
}
