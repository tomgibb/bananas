import AppKit

/// Cockpit chrome in banana-tank colors: peel yellow, black guns, white lamps.
final class HUDView: NSView {
    var health: Float = 100
    var jumpReady: Float = 1
    var shieldFrac: Float = 0
    var speed: Float = 0
    var nextGunLeft = true
    var gunHeat: Float = 0
    var gunOverheated = false
    var paused = false
    var showClickHint = true
    var cockpit = false
    var score: Int = 0
    var heading: Float = 0
    var blips: [GameSession.RadarBlip] = []
    var grenadeCharge: Float = 0
    var zombieCharges: Int = 3
    var zombieCool: Float = 0
    var enemyBaseFrac: Float = 1
    var recyclersAlive: Int = 6
    var recyclersTotal: Int = 6
    var recyclerPips: [Bool] = Array(repeating: true, count: 6)
    var recyclerPipColors: [NSColor] = []
    var livesRemaining: Int = 3
    var livesMax: Int = 3
    var hostilesAlive: Int = 0
    var hostilesTotal: Int = 5
    var navToBase: (x: Float, z: Float)?
    var targetName: String?
    var targetHealthFrac: Float?
    var missionOverlay: String?
    var missionHint: String?
    var vehicleName: String = "TANK"
    var bannerOverlay: String?
    var showTitle = false
    var showLoading = false
    var loadingLine: String = ""
    var loadingFrac: Float = 0
    var loadingDoneSteps: [String] = []
    /// Title-style halftone death caption (nil when alive).
    var deathOverlay: String?
    var titleBlinkPhase: CGFloat = 0
    var airstrikeCharge: Float = 0
    var airstrikeCool: Float = 0
    var airstrikeCallsign: String?
    var airstrikeTokens: Int = 0
    var sniperZoomed = false
    var sniperAmmo: Int = 20
    var sniperAmmoMax: Int = 20
    /// Scoped reticle: true when the crosshair is on a disco orb.
    var sniperReticleHot = false
    var sniperScopeReadout = ""
    var interactionPrompt: String?
    /// tank / onFoot / cave — drives cockpit help lines.
    var controlModeName: String = "tank"
    /// Flat Zelda cave shop (nil when not in a cave).
    var cavePrizeKind: CaveLootKind?
    var cavePrizeLooted = false

    private let peel = NSColor(calibratedRed: 1.0, green: 0.84, blue: 0.12, alpha: 1)
    private let peelDim = NSColor(calibratedRed: 0.82, green: 0.62, blue: 0.08, alpha: 1)
    private let metal = NSColor(calibratedRed: 0.07, green: 0.07, blue: 0.08, alpha: 0.88)
    private let metalEdge = NSColor(calibratedRed: 0.14, green: 0.14, blue: 0.15, alpha: 1)
    private let lamp = NSColor(calibratedRed: 0.95, green: 0.95, blue: 0.88, alpha: 1)
    private let glass = NSColor(calibratedRed: 0.08, green: 0.1, blue: 0.12, alpha: 0.55)
    private let foe = NSColor(calibratedRed: 1, green: 0.25, blue: 0.18, alpha: 1)
    private let friend = NSColor(calibratedRed: 0.35, green: 0.95, blue: 0.4, alpha: 1)
    private var ditherCache: [String: NSImage] = [:]

    override var isOpaque: Bool { false }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
    override func hitTest(_ point: NSPoint) -> NSView? { nil }

    override func draw(_ dirtyRect: NSRect) {
        guard NSGraphicsContext.current != nil else { return }
        let w = bounds.width
        let h = bounds.height

        if showTitle {
            drawTitleScreen(w: w, h: h)
            return
        }
        if showLoading {
            drawLoadingScreen(w: w, h: h)
            return
        }
        if controlModeName == "cave" {
            drawCaveShop(w: w, h: h)
            return
        }

        if cockpit {
            drawBananaInterior(w: w, h: h)
        }
        drawReticle(cx: w * 0.5, cy: h * (cockpit ? 0.52 : 0.50))
        drawTargetReadout(cx: w * 0.5, cy: h * (cockpit ? 0.52 : 0.50) - 28)
        drawCommandPanel(origin: NSPoint(x: 16, y: h - 242))
        drawScrap(cx: w * 0.5, y: h - 34)
        drawBaseBar(cx: w * 0.5, y: h - 68)
        drawRadar(cx: 104, cy: 118)
        drawWeapon(origin: NSPoint(x: w - 196, y: 22))
        drawAirstrikeReadout(cx: w * 0.5, y: h * 0.18)
        drawInteractionPrompt(w: w, h: h)
        if sniperZoomed {
            drawSniperScope(w: w, h: h)
            drawSniperAmmo(w: w, h: h)
        } else if controlModeName == "onFoot" {
            drawSniperAmmo(w: w, h: h)
        }

        if let bannerOverlay, missionOverlay == nil {
            let ba: [NSAttributedString.Key: Any] = [
                .font: NSFont.monospacedSystemFont(ofSize: 16, weight: .bold),
                .foregroundColor: peel,
            ]
            let size = (bannerOverlay as NSString).size(withAttributes: ba)
            (bannerOverlay as NSString).draw(
                at: NSPoint(x: (w - size.width) * 0.5, y: h * 0.72),
                withAttributes: ba
            )
        }

        if let airstrikeCallsign {
            drawAirstrikeCallsign(airstrikeCallsign, w: w, h: h)
        }

        if showClickHint {
            let hint = "CLICK TO ARM SIGHT"
            let ha: [NSAttributedString.Key: Any] = [
                .font: NSFont.monospacedSystemFont(ofSize: 12, weight: .bold),
                .foregroundColor: peel,
            ]
            let size = (hint as NSString).size(withAttributes: ha)
            (hint as NSString).draw(at: NSPoint(x: (w - size.width) * 0.5, y: h * 0.28), withAttributes: ha)
        }

        if let deathOverlay, !deathOverlay.isEmpty {
            drawDeathScreen(deathOverlay, w: w, h: h)
            if let missionHint {
                let ha: [NSAttributedString.Key: Any] = [
                    .font: NSFont.monospacedSystemFont(ofSize: 12, weight: .bold),
                    .foregroundColor: peelDim,
                ]
                let hs = (missionHint as NSString).size(withAttributes: ha)
                (missionHint as NSString).draw(
                    at: NSPoint(x: (w - hs.width) * 0.5, y: h * 0.22),
                    withAttributes: ha
                )
            }
        } else if let missionOverlay {
            NSColor(calibratedWhite: 0, alpha: 0.55).setFill()
            NSBezierPath(rect: bounds).fill()
            let pa: [NSAttributedString.Key: Any] = [
                .font: NSFont.monospacedSystemFont(ofSize: 26, weight: .bold),
                .foregroundColor: peel,
            ]
            let size = (missionOverlay as NSString).size(withAttributes: pa)
            (missionOverlay as NSString).draw(
                at: NSPoint(x: (w - size.width) * 0.5, y: (h - size.height) * 0.52),
                withAttributes: pa
            )
            if let missionHint {
                let ha: [NSAttributedString.Key: Any] = [
                    .font: NSFont.monospacedSystemFont(ofSize: 12, weight: .bold),
                    .foregroundColor: peelDim,
                ]
                let hs = (missionHint as NSString).size(withAttributes: ha)
                (missionHint as NSString).draw(
                    at: NSPoint(x: (w - hs.width) * 0.5, y: (h - size.height) * 0.52 - 28),
                    withAttributes: ha
                )
            }
        } else if paused {
            NSColor(calibratedWhite: 0, alpha: 0.55).setFill()
            NSBezierPath(rect: bounds).fill()
            let p = "PAUSED"
            let pa: [NSAttributedString.Key: Any] = [
                .font: NSFont.monospacedSystemFont(ofSize: 28, weight: .bold),
                .foregroundColor: peel,
            ]
            let size = (p as NSString).size(withAttributes: pa)
            (p as NSString).draw(at: NSPoint(x: (w - size.width) * 0.5, y: (h - size.height) * 0.5), withAttributes: pa)
        }
    }

    private func drawDeathScreen(_ text: String, w: CGFloat, h: CGFloat) {
        drawHalftoneWash(w: w, h: h, washAlpha: 0.72)
        let lines = halftoneCaptionLines(text)
        let lineH = Self.halftoneTitleLineHeight(viewHeight: h)
        let blockH = CGFloat(lines.count) * lineH * 1.2
        var cy = h * 0.52 + blockH * 0.35
        for line in lines {
            drawHalftoneText(
                line,
                center: NSPoint(x: w * 0.5, y: cy),
                height: lineH,
                color: peel
            )
            cy -= lineH * 1.2
        }
    }

    /// Split a caption into short title-style lines (same rules for win / lose / title).
    private func halftoneCaptionLines(_ text: String) -> [String] {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return [] }
        let words = trimmed.split(separator: " ").map(String.init)
        if words.count <= 2 { return [trimmed] }
        if words.count == 3 {
            return [words[0] + " " + words[1], words[2]]
        }
        let mid = (words.count + 1) / 2
        let top = words[..<mid].joined(separator: " ")
        let bottom = words[mid...].joined(separator: " ")
        return [top, bottom]
    }

    private static func halftoneTitleLineHeight(viewHeight h: CGFloat) -> CGFloat {
        min(84, h * 0.14)
    }

    private func drawHalftoneWash(w: CGFloat, h: CGFloat, washAlpha: CGFloat) {
        NSColor(calibratedWhite: 0, alpha: washAlpha).setFill()
        NSBezierPath(rect: bounds).fill()
        peel.withAlphaComponent(0.04).setFill()
        var y: CGFloat = 0
        while y < h {
            NSBezierPath(rect: NSRect(x: 0, y: y, width: w, height: 1.2)).fill()
            y += 3.5
        }
    }

    private func drawLoadingScreen(w: CGFloat, h: CGFloat) {
        NSColor(calibratedWhite: 0, alpha: 0.62).setFill()
        NSBezierPath(rect: bounds).fill()
        peel.withAlphaComponent(0.05).setFill()
        var y: CGFloat = 0
        while y < h {
            NSBezierPath(rect: NSRect(x: 0, y: y, width: w, height: 1.2)).fill()
            y += 3.5
        }

        let header = "BANANA BLASTER"
        let ha: [NSAttributedString.Key: Any] = [
            .font: NSFont.monospacedSystemFont(ofSize: 18, weight: .heavy),
            .foregroundColor: peel,
            .kern: 2.2,
        ]
        let hs = (header as NSString).size(withAttributes: ha)
        (header as NSString).draw(
            at: NSPoint(x: (w - hs.width) * 0.5, y: h * 0.68),
            withAttributes: ha
        )

        let briefing = "BRIEFING"
        let ba: [NSAttributedString.Key: Any] = [
            .font: NSFont.monospacedSystemFont(ofSize: 11, weight: .bold),
            .foregroundColor: peelDim,
            .kern: 3.0,
        ]
        let bs = (briefing as NSString).size(withAttributes: ba)
        (briefing as NSString).draw(
            at: NSPoint(x: (w - bs.width) * 0.5, y: h * 0.68 - 22),
            withAttributes: ba
        )

        // Command-panel style progress bar.
        let barW = min(340, w * 0.55)
        let barH: CGFloat = 14
        let barX = (w - barW) * 0.5
        let barY = h * 0.42
        metal.setFill()
        NSBezierPath(rect: NSRect(x: barX - 3, y: barY - 3, width: barW + 6, height: barH + 6)).fill()
        metalEdge.setStroke()
        let edge = NSBezierPath(rect: NSRect(x: barX - 3, y: barY - 3, width: barW + 6, height: barH + 6))
        edge.lineWidth = 1
        edge.stroke()
        NSColor(calibratedWhite: 0.05, alpha: 1).setFill()
        NSBezierPath(rect: NSRect(x: barX, y: barY, width: barW, height: barH)).fill()
        let fillW = max(0, min(barW, barW * CGFloat(loadingFrac)))
        if fillW > 0 {
            peel.setFill()
            NSBezierPath(rect: NSRect(x: barX, y: barY, width: fillW, height: barH)).fill()
            peelDim.setFill()
            NSBezierPath(rect: NSRect(x: barX, y: barY, width: fillW, height: 3)).fill()
        }

        let line = loadingLine.isEmpty ? "STANDBY…" : loadingLine
        let la: [NSAttributedString.Key: Any] = [
            .font: NSFont.monospacedSystemFont(ofSize: 13, weight: .bold),
            .foregroundColor: peel,
            .kern: 1.4,
        ]
        let ls = (line as NSString).size(withAttributes: la)
        (line as NSString).draw(
            at: NSPoint(x: (w - ls.width) * 0.5, y: barY - 28),
            withAttributes: la
        )

        let pct = String(format: "%d%%", Int((loadingFrac * 100).rounded()))
        let pa: [NSAttributedString.Key: Any] = [
            .font: NSFont.monospacedSystemFont(ofSize: 11, weight: .bold),
            .foregroundColor: peelDim,
        ]
        let ps = (pct as NSString).size(withAttributes: pa)
        (pct as NSString).draw(
            at: NSPoint(x: (w - ps.width) * 0.5, y: barY + barH + 8),
            withAttributes: pa
        )

        // OK ticks for finished steps.
        let tickAttrs: [NSAttributedString.Key: Any] = [
            .font: NSFont.monospacedSystemFont(ofSize: 10, weight: .bold),
            .foregroundColor: friend,
        ]
        var tickY = barY - 52
        for step in loadingDoneSteps.suffix(6) {
            let tick = "OK  \(step)"
            let ts = (tick as NSString).size(withAttributes: tickAttrs)
            (tick as NSString).draw(
                at: NSPoint(x: (w - ts.width) * 0.5, y: tickY),
                withAttributes: tickAttrs
            )
            tickY -= 14
        }

        // Cheap procedural radar sweep — no meshes.
        let cx = w * 0.5
        let cy = h * 0.18
        let r: CGFloat = 28
        metal.setFill()
        NSBezierPath(ovalIn: NSRect(x: cx - r - 2, y: cy - r - 2, width: (r + 2) * 2, height: (r + 2) * 2)).fill()
        glass.setFill()
        NSBezierPath(ovalIn: NSRect(x: cx - r, y: cy - r, width: r * 2, height: r * 2)).fill()
        peel.withAlphaComponent(0.35).setStroke()
        let ring = NSBezierPath(ovalIn: NSRect(x: cx - r, y: cy - r, width: r * 2, height: r * 2))
        ring.lineWidth = 1
        ring.stroke()
        let sweep = titleBlinkPhase * 2.4
        let sweepPath = NSBezierPath()
        sweepPath.move(to: NSPoint(x: cx, y: cy))
        sweepPath.line(to: NSPoint(x: cx + cos(sweep) * r, y: cy + sin(sweep) * r))
        peel.setStroke()
        sweepPath.lineWidth = 2
        sweepPath.stroke()
    }

    private func drawTitleScreen(w: CGFloat, h: CGFloat) {
        drawHalftoneWash(w: w, h: h, washAlpha: 0.72)

        let titleH = Self.halftoneTitleLineHeight(viewHeight: h)
        drawHalftoneText(
            "BANANA",
            center: NSPoint(x: w * 0.5, y: h * 0.58),
            height: titleH,
            color: peel
        )
        drawHalftoneText(
            "BLASTER",
            center: NSPoint(x: w * 0.5, y: h * 0.58 - titleH * 1.15),
            height: titleH,
            color: peel
        )

        let cracked = "CRACKED BY BANANA LOL"
        let crackAttrs: [NSAttributedString.Key: Any] = [
            .font: NSFont.monospacedSystemFont(ofSize: 13, weight: .bold),
            .foregroundColor: NSColor(calibratedRed: 1, green: 0.92, blue: 0.35, alpha: 0.95),
            .kern: 2.4,
        ]
        let cs = (cracked as NSString).size(withAttributes: crackAttrs)
        (cracked as NSString).draw(
            at: NSPoint(x: (w - cs.width) * 0.5, y: h * 0.58 - titleH * 2.35),
            withAttributes: crackAttrs
        )

        // Tiny blinker like old cracktros.
        let blinkOn = sin(titleBlinkPhase * 5) > -0.15
        if blinkOn {
            let start = "PRESS SPACE TO START"
            let sa: [NSAttributedString.Key: Any] = [
                .font: NSFont.monospacedSystemFont(ofSize: 14, weight: .heavy),
                .foregroundColor: peel,
                .kern: 1.6,
            ]
            let ss = (start as NSString).size(withAttributes: sa)
            (start as NSString).draw(
                at: NSPoint(x: (w - ss.width) * 0.5, y: h * 0.18),
                withAttributes: sa
            )
        }

        let tip = "HOLD X  AIRSTRIKE   ·   F  PEEL   ·   Z  ZOMBIE   ·   SHIFT  JETS"
        let ta: [NSAttributedString.Key: Any] = [
            .font: NSFont.monospacedSystemFont(ofSize: 10, weight: .bold),
            .foregroundColor: peelDim,
        ]
        let ts = (tip as NSString).size(withAttributes: ta)
        (tip as NSString).draw(
            at: NSPoint(x: (w - ts.width) * 0.5, y: h * 0.11),
            withAttributes: ta
        )
    }

    /// Shared title / win / lose lettering — dense peel dots over a black underlay.
    private func drawHalftoneText(_ text: String, center: NSPoint, height: CGFloat, color: NSColor) {
        let rgb = color.usingColorSpace(.deviceRGB) ?? color
        var r: CGFloat = 1
        var g: CGFloat = 1
        var b: CGFloat = 1
        var a: CGFloat = 1
        rgb.getRed(&r, green: &g, blue: &b, alpha: &a)
        let key = "\(text)|\(Int(height))|\(Int(r * 100))|\(Int(g * 100))|\(Int(b * 100))"
        let image: NSImage
        if let cached = ditherCache[key] {
            image = cached
        } else {
            image = makeHalftoneImage(text: text, height: height, color: rgb)
            ditherCache[key] = image
        }
        let size = image.size
        let origin = NSPoint(x: center.x - size.width * 0.5, y: center.y - size.height * 0.5)
        image.draw(
            in: NSRect(origin: origin, size: size),
            from: .zero,
            operation: .sourceOver,
            fraction: 1
        )
    }

    private func makeHalftoneImage(text: String, height: CGFloat, color: NSColor) -> NSImage {
        let font = NSFont.systemFont(ofSize: height * 0.92, weight: .black)
        let attrs: [NSAttributedString.Key: Any] = [
            .font: font,
            .foregroundColor: NSColor.white,
        ]
        let size = (text as NSString).size(withAttributes: attrs)
        let pad: CGFloat = 14
        let imgW = max(8, Int(ceil(size.width + pad * 2)))
        let imgH = max(8, Int(ceil(size.height + pad * 2)))
        let image = NSImage(size: NSSize(width: imgW, height: imgH))
        image.lockFocus()
        NSColor.clear.setFill()
        NSBezierPath(rect: NSRect(x: 0, y: 0, width: imgW, height: imgH)).fill()

        guard let rep = NSBitmapImageRep(
            bitmapDataPlanes: nil,
            pixelsWide: imgW,
            pixelsHigh: imgH,
            bitsPerSample: 8,
            samplesPerPixel: 4,
            hasAlpha: true,
            isPlanar: false,
            colorSpaceName: .deviceRGB,
            bytesPerRow: 0,
            bitsPerPixel: 0
        ) else {
            image.unlockFocus()
            return image
        }
        NSGraphicsContext.saveGraphicsState()
        if let ctx = NSGraphicsContext(bitmapImageRep: rep) {
            NSGraphicsContext.current = ctx
            NSColor.clear.setFill()
            NSBezierPath(rect: NSRect(x: 0, y: 0, width: imgW, height: imgH)).fill()
            (text as NSString).draw(at: NSPoint(x: pad, y: pad), withAttributes: attrs)
        }
        NSGraphicsContext.restoreGraphicsState()

        let underAttrs: [NSAttributedString.Key: Any] = [
            .font: font,
            .foregroundColor: NSColor(calibratedWhite: 0, alpha: 0.88),
        ]
        for ox in [-2.0, -1.0, 0.0, 1.0, 2.0] as [CGFloat] {
            for oy in [-2.0, -1.0, 0.0, 1.0, 2.0] as [CGFloat] {
                (text as NSString).draw(
                    at: NSPoint(x: pad + ox, y: pad + oy),
                    withAttributes: underAttrs
                )
            }
        }
        let fillAttrs: [NSAttributedString.Key: Any] = [
            .font: font,
            .foregroundColor: color.withAlphaComponent(0.92),
        ]
        (text as NSString).draw(at: NSPoint(x: pad, y: pad), withAttributes: fillAttrs)

        let step = 2
        let midX = CGFloat(imgW) * 0.5
        let midY = CGFloat(imgH) * 0.5
        let seed = text.utf8.reduce(0) { ($0 &* 31) &+ Int($1) }
        for py in stride(from: 0, to: imgH, by: step) {
            for px in stride(from: 0, to: imgW, by: step) {
                guard let c = rep.colorAt(x: px, y: py) else { continue }
                var a: CGFloat = 0
                c.getRed(nil, green: nil, blue: nil, alpha: &a)
                guard a > 0.06 else { continue }
                let dx = (CGFloat(px) - midX) / max(1, midX)
                let dy = (CGFloat(py) - midY) / max(1, midY)
                let edge = 0.75 + 0.25 * (1 - min(1, sqrt(dx * dx + dy * dy) * 0.55))
                let dens = pow(a, 0.35) * (0.55 + 0.45 * edge)
                let hash = ((px &* 73856093) ^ (py &* 19349663) ^ (seed &* 83492791)) & 255
                let thresh = Int((1 - dens) * 160)
                guard hash > thresh else { continue }
                let r = 1.15 + dens * 1.55
                let ox = CGFloat(px) + CGFloat((hash % 3) - 1) * 0.15
                let oy = CGFloat(imgH - 1 - py) + CGFloat(((hash / 3) % 3) - 1) * 0.15
                color.withAlphaComponent(0.75 + dens * 0.25).setFill()
                NSBezierPath(ovalIn: NSRect(x: ox - r, y: oy - r, width: r * 2, height: r * 2)).fill()
            }
        }
        image.unlockFocus()
        return image
    }

    private func drawAirstrikeCallsign(_ text: String, w: CGFloat, h: CGFloat) {
        let white = NSColor(calibratedRed: 1, green: 1, blue: 1, alpha: 1)
        let lineH = min(48, h * 0.085)
        // Prefer a natural radio break after the first sentence.
        let lines: [String]
        if let dot = text.firstIndex(of: "."), text.distance(from: text.startIndex, to: dot) > 4 {
            let head = String(text[..<text.index(after: dot)]).trimmingCharacters(in: .whitespaces)
            let tail = String(text[text.index(after: dot)...]).trimmingCharacters(in: .whitespaces)
            lines = tail.isEmpty ? [head] : [head, tail]
        } else {
            lines = [text]
        }
        let blockH = CGFloat(lines.count) * lineH * 1.15
        var cy = h * 0.64 + blockH * 0.25
        for line in lines {
            drawHalftoneText(
                line,
                center: NSPoint(x: w * 0.5, y: cy),
                height: lineH,
                color: white
            )
            cy -= lineH * 1.15
        }
    }

    private func drawAirstrikeReadout(cx: CGFloat, y: CGFloat) {
        guard !showTitle else { return }
        if airstrikeCharge > 0.02 {
            let label = String(format: "PAINTING TARGET  %d%%", Int(airstrikeCharge * 100))
            let attrs = labelAttrs(size: 12)
            let size = (label as NSString).size(withAttributes: attrs)
            (label as NSString).draw(at: NSPoint(x: cx - size.width * 0.5, y: y + 14), withAttributes: attrs)
            let barW: CGFloat = 160
            let bar = NSRect(x: cx - barW * 0.5, y: y, width: barW, height: 8)
            metalEdge.setFill()
            NSBezierPath(rect: bar).fill()
            foe.setFill()
            NSBezierPath(rect: NSRect(
                x: bar.minX,
                y: bar.minY,
                width: barW * CGFloat(airstrikeCharge),
                height: 8
            )).fill()
            peel.setStroke()
            let stroke = NSBezierPath(rect: bar)
            stroke.lineWidth = 1
            stroke.stroke()
        } else if airstrikeCool > 0.5 {
            let mins = Int(airstrikeCool) / 60
            let secs = Int(airstrikeCool) % 60
            let label = String(format: "AIRSTRIKE  %d:%02d", mins, secs)
            let attrs: [NSAttributedString.Key: Any] = [
                .font: NSFont.monospacedSystemFont(ofSize: 10, weight: .bold),
                .foregroundColor: peelDim,
            ]
            let size = (label as NSString).size(withAttributes: attrs)
            (label as NSString).draw(at: NSPoint(x: cx - size.width * 0.5, y: y), withAttributes: attrs)
        }
    }

    private func drawBananaInterior(w: CGFloat, h: CGFloat) {
        let lip = NSBezierPath()
        lip.move(to: NSPoint(x: 0, y: h))
        lip.line(to: NSPoint(x: w, y: h))
        lip.line(to: NSPoint(x: w * 0.86, y: h * 0.9))
        lip.line(to: NSPoint(x: w * 0.14, y: h * 0.9))
        lip.close()
        glass.setFill()
        lip.fill()
        peelDim.setStroke()
        lip.lineWidth = 2
        lip.stroke()

        let dash = NSBezierPath()
        dash.move(to: NSPoint(x: 0, y: 0))
        dash.line(to: NSPoint(x: w, y: 0))
        dash.line(to: NSPoint(x: w * 0.92, y: h * 0.13))
        dash.curve(
            to: NSPoint(x: w * 0.08, y: h * 0.13),
            controlPoint1: NSPoint(x: w * 0.7, y: h * 0.17),
            controlPoint2: NSPoint(x: w * 0.3, y: h * 0.17)
        )
        dash.close()
        metal.setFill()
        dash.fill()
        peel.setStroke()
        dash.lineWidth = 2.2
        dash.stroke()

        drawGun(from: NSPoint(x: w * 0.34, y: h * 0.02), to: NSPoint(x: w * 0.43, y: h * 0.22), hot: nextGunLeft)
        drawGun(from: NSPoint(x: w * 0.66, y: h * 0.02), to: NSPoint(x: w * 0.57, y: h * 0.22), hot: !nextGunLeft)

        drawLamp(at: NSPoint(x: w * 0.22, y: h * 0.055), on: health > 30)
        drawLamp(at: NSPoint(x: w * 0.78, y: h * 0.055), on: health > 30)
    }

    private func drawGun(from: NSPoint, to: NSPoint, hot: Bool) {
        let body = NSBezierPath()
        let dx = to.x - from.x
        let dy = to.y - from.y
        let len = hypot(dx, dy)
        guard len > 1 else { return }
        let nx = -dy / len
        let ny = dx / len
        let w0: CGFloat = 11
        let w1: CGFloat = 5
        body.move(to: NSPoint(x: from.x + nx * w0, y: from.y + ny * w0))
        body.line(to: NSPoint(x: from.x - nx * w0, y: from.y - ny * w0))
        body.line(to: NSPoint(x: to.x - nx * w1, y: to.y - ny * w1))
        body.line(to: NSPoint(x: to.x + nx * w1, y: to.y + ny * w1))
        body.close()
        NSColor(calibratedRed: 0.1, green: 0.1, blue: 0.11, alpha: 0.95).setFill()
        body.fill()
        metalEdge.setStroke()
        body.lineWidth = 1.2
        body.stroke()

        let muzzle = NSBezierPath(ovalIn: NSRect(x: to.x - 3.5, y: to.y - 3.5, width: 7, height: 7))
        (hot ? peel : lamp).setFill()
        muzzle.fill()
    }

    private func drawLamp(at p: NSPoint, on: Bool) {
        let ring = NSRect(x: p.x - 11, y: p.y - 11, width: 22, height: 22)
        metalEdge.setFill()
        NSBezierPath(ovalIn: ring).fill()
        let inner = ring.insetBy(dx: 4, dy: 4)
        (on ? lamp : NSColor(calibratedWhite: 0.25, alpha: 1)).setFill()
        NSBezierPath(ovalIn: inner).fill()
    }

    private func drawReticle(cx: CGFloat, cy: CGFloat) {
        peel.setStroke()
        let p = NSBezierPath()
        p.lineWidth = 1.8
        let s: CGFloat = 15
        p.move(to: NSPoint(x: cx, y: cy + s))
        p.line(to: NSPoint(x: cx + s * 0.45, y: cy + s * 0.45))
        p.line(to: NSPoint(x: cx + s, y: cy))
        p.line(to: NSPoint(x: cx + s * 0.45, y: cy - s * 0.45))
        p.line(to: NSPoint(x: cx, y: cy - s))
        p.line(to: NSPoint(x: cx - s * 0.45, y: cy - s * 0.45))
        p.line(to: NSPoint(x: cx - s, y: cy))
        p.line(to: NSPoint(x: cx - s * 0.45, y: cy + s * 0.45))
        p.close()
        p.stroke()
        let inner = NSBezierPath()
        inner.lineWidth = 1.4
        inner.move(to: NSPoint(x: cx - 5, y: cy))
        inner.line(to: NSPoint(x: cx + 5, y: cy))
        inner.move(to: NSPoint(x: cx, y: cy - 5))
        inner.line(to: NSPoint(x: cx, y: cy + 5))
        inner.stroke()
    }

    private func drawTargetReadout(cx: CGFloat, cy: CGFloat) {
        guard let targetName, let frac = targetHealthFrac else { return }
        let attrs = labelAttrs(size: 10)
        let size = (targetName as NSString).size(withAttributes: attrs)
        (targetName as NSString).draw(at: NSPoint(x: cx - size.width * 0.5, y: cy), withAttributes: attrs)
        let barW: CGFloat = 90
        let bar = NSRect(x: cx - barW * 0.5, y: cy - 14, width: barW, height: 6)
        metalEdge.setFill()
        NSBezierPath(rect: bar).fill()
        foe.setFill()
        NSBezierPath(rect: NSRect(x: bar.minX, y: bar.minY, width: barW * CGFloat(max(0, min(1, frac))), height: 6)).fill()
        peel.setStroke()
        let stroke = NSBezierPath(rect: bar)
        stroke.lineWidth = 1
        stroke.stroke()
    }

    private func labelAttrs(size: CGFloat = 10) -> [NSAttributedString.Key: Any] {
        [
            .font: NSFont.monospacedSystemFont(ofSize: size, weight: .bold),
            .foregroundColor: peel,
        ]
    }

    private func drawCommandPanel(origin: NSPoint) {
        let rect = NSRect(x: origin.x, y: origin.y, width: 178, height: 224)
        angledPanel(rect, notch: 16).fill(with: metal)
        angledPanel(rect, notch: 16).stroke(with: peel, width: 1.6)
        ("COCKPIT" as NSString).draw(at: NSPoint(x: origin.x + 10, y: origin.y + 202), withAttributes: labelAttrs())
        let rows: [String]
        switch controlModeName {
        case "cave":
            rows = [
                "E  TAKE",
                "L  LEAVE",
                "",
                "",
                "",
                "",
                "",
                "",
                "",
                "",
            ]
        case "onFoot":
            rows = [
                "W/S  WALK",
                "A/D  STRAFE",
                "MOUSE  LOOK",
                "T  SNIPER",
                "FIRE  LASER",
                "E  BOARD",
                "E  ENTER",
                "",
                "",
                "",
            ]
        default:
            rows = [
                "W/S  THROTTLE",
                "WW  SPRINT",
                "A/D  STRAFE",
                "MOUSE  AIM",
                "SPACE  FIRE",
                "HOLD F  PEEL",
                "Z  ZOMBIE",
                "HOLD X  STRIKE",
                "SHIFT  JETS/BOOST",
                "E  EJECT",
            ]
        }
        for (i, row) in rows.enumerated() where !row.isEmpty {
            (row as NSString).draw(
                at: NSPoint(x: origin.x + 12, y: origin.y + 180 - CGFloat(i) * 16),
                withAttributes: labelAttrs(size: 9)
            )
        }
        (vehicleName as NSString).draw(at: NSPoint(x: origin.x + 12, y: origin.y + 8), withAttributes: labelAttrs())
    }

    private func drawInteractionPrompt(w: CGFloat, h: CGFloat) {
        guard let interactionPrompt, !interactionPrompt.isEmpty else { return }
        let attrs: [NSAttributedString.Key: Any] = [
            .font: NSFont.monospacedSystemFont(ofSize: 14, weight: .bold),
            .foregroundColor: peel,
        ]
        let size = (interactionPrompt as NSString).size(withAttributes: attrs)
        let y = h * 0.34
        let pad = NSRect(x: (w - size.width) * 0.5 - 14, y: y - 6, width: size.width + 28, height: size.height + 12)
        angledPanel(pad, notch: 8).fill(with: metal)
        angledPanel(pad, notch: 8).stroke(with: peel, width: 1.4)
        (interactionPrompt as NSString).draw(
            at: NSPoint(x: (w - size.width) * 0.5, y: y),
            withAttributes: attrs
        )
    }

    /// Flat Zelda shop: solid black with a plain rectangular peek for the 3D prize.
    private func drawCaveShop(w: CGFloat, h: CGFloat) {
        let floating3D = !cavePrizeLooted
            && (cavePrizeKind.map { CaveBuilder.usesFloatingShopPrize($0) } ?? false)
        // Half the old ~300px icon; no circle — just black around a soft window.
        let holeW: CGFloat = 220
        let holeH: CGFloat = 180

        if floating3D {
            let outer = NSBezierPath(rect: bounds)
            let hole = NSBezierPath(rect: NSRect(
                x: (w - holeW) * 0.5,
                y: h * 0.48 - holeH * 0.5,
                width: holeW,
                height: holeH
            ))
            outer.append(hole.reversed)
            NSColor.black.setFill()
            outer.fill()
        } else {
            NSColor.black.setFill()
            NSBezierPath(rect: bounds).fill()
        }

        let title = cavePrizeLooted ? "ALREADY TAKEN" : (cavePrizeKind.map {
            switch $0 {
            case .zombiePack: "ZOMBIE PACK"
            case .lemon: "LEMON SCOUT"
            case .nukeToken: "BIG SHOT"
            }
        } ?? "CAVE")
        let ta: [NSAttributedString.Key: Any] = [
            .font: NSFont.monospacedSystemFont(ofSize: 22, weight: .bold),
            .foregroundColor: NSColor.white,
            .kern: 2.0,
        ]
        let ts = (title as NSString).size(withAttributes: ta)
        (title as NSString).draw(
            at: NSPoint(x: (w - ts.width) * 0.5, y: h * 0.72),
            withAttributes: ta
        )

        if !cavePrizeLooted, let kind = cavePrizeKind, !CaveBuilder.usesFloatingShopPrize(kind) {
            drawCavePrizeIcon(kind, center: NSPoint(x: w * 0.5, y: h * 0.48), size: 300)
        }

        let prompt = interactionPrompt ?? (cavePrizeLooted ? "L  LEAVE" : "E  TAKE   ·   L  LEAVE")
        let pa: [NSAttributedString.Key: Any] = [
            .font: NSFont.monospacedSystemFont(ofSize: 16, weight: .bold),
            .foregroundColor: peel,
        ]
        let ps = (prompt as NSString).size(withAttributes: pa)
        (prompt as NSString).draw(
            at: NSPoint(x: (w - ps.width) * 0.5, y: h * 0.18),
            withAttributes: pa
        )
    }

    private func drawCavePrizeIcon(_ kind: CaveLootKind, center: NSPoint, size: CGFloat) {
        switch kind {
        case .zombiePack:
            let r = size * 0.14
            let green = NSColor(calibratedRed: 0.25, green: 0.95, blue: 0.35, alpha: 1)
            green.setFill()
            for i in 0..<3 {
                let ang = CGFloat(i) / 3 * (.pi * 2) - .pi / 2
                let ox = center.x + cos(ang) * size * 0.22
                let oy = center.y + sin(ang) * size * 0.18
                NSBezierPath(ovalIn: NSRect(x: ox - r, y: oy - r, width: r * 2, height: r * 2)).fill()
            }
        case .lemon:
            drawLemonScoutPrize(center: center, size: size)
        case .nukeToken:
            // Simple still banana silhouette (~300px).
            let peelC = NSColor(calibratedRed: 1.0, green: 0.84, blue: 0.12, alpha: 1)
            peelC.setFill()
            let path = NSBezierPath()
            let s = size * 0.5
            path.move(to: NSPoint(x: center.x - s * 0.15, y: center.y + s * 0.85))
            path.curve(
                to: NSPoint(x: center.x + s * 0.35, y: center.y - s * 0.75),
                controlPoint1: NSPoint(x: center.x + s * 0.55, y: center.y + s * 0.55),
                controlPoint2: NSPoint(x: center.x + s * 0.75, y: center.y - s * 0.15)
            )
            path.curve(
                to: NSPoint(x: center.x - s * 0.35, y: center.y - s * 0.55),
                controlPoint1: NSPoint(x: center.x + s * 0.05, y: center.y - s * 0.95),
                controlPoint2: NSPoint(x: center.x - s * 0.55, y: center.y - s * 0.85)
            )
            path.curve(
                to: NSPoint(x: center.x - s * 0.15, y: center.y + s * 0.85),
                controlPoint1: NSPoint(x: center.x - s * 0.05, y: center.y - s * 0.05),
                controlPoint2: NSPoint(x: center.x - s * 0.65, y: center.y + s * 0.45)
            )
            path.close()
            path.fill()
        }
    }

    /// Matches `FruitTankBuilder.makeLemonTank` — citrus body, stem/leaf, treads, twin peashooters.
    private func drawLemonScoutPrize(center: NSPoint, size: CGFloat) {
        let rind = NSColor(calibratedRed: 1.0, green: 0.9, blue: 0.12, alpha: 1)
        let rindDeep = NSColor(calibratedRed: 0.92, green: 0.78, blue: 0.08, alpha: 1)
        let flesh = NSColor(calibratedRed: 1.0, green: 0.97, blue: 0.55, alpha: 0.55)
        let stemBrown = NSColor(calibratedRed: 0.35, green: 0.22, blue: 0.08, alpha: 1)
        let leafGreen = NSColor(calibratedRed: 0.28, green: 0.55, blue: 0.12, alpha: 1)
        let tread = NSColor(calibratedWhite: 0.12, alpha: 1)
        let gun = NSColor(calibratedWhite: 0.18, alpha: 1)

        let s = size * 0.5
        // Nose points right (forward), same silhouette as the in-game scout.
        let bodyW = s * 1.28
        let bodyH = s * 0.78
        let bodyY = center.y + s * 0.02

        // Treads under the hull.
        tread.setFill()
        let treadH = s * 0.14
        let treadW = s * 0.95
        let treadY = bodyY - bodyH * 0.55 - treadH * 0.35
        for dx in [-s * 0.38, s * 0.38] as [CGFloat] {
            NSBezierPath(roundedRect: NSRect(
                x: center.x + dx - treadW * 0.22,
                y: treadY,
                width: treadW * 0.44,
                height: treadH
            ), xRadius: 3, yRadius: 3).fill()
        }
        // Cross-links between treads.
        NSBezierPath(rect: NSRect(
            x: center.x - treadW * 0.28,
            y: treadY + treadH * 0.25,
            width: treadW * 0.56,
            height: treadH * 0.45
        )).fill()

        // Prolate lemon body.
        rind.setFill()
        NSBezierPath(ovalIn: NSRect(
            x: center.x - bodyW * 0.5,
            y: bodyY - bodyH * 0.5,
            width: bodyW,
            height: bodyH
        )).fill()

        // Pointed blossom / stem tips.
        rindDeep.setFill()
        let tipR = s * 0.16
        for dx in [-bodyW * 0.48, bodyW * 0.48] as [CGFloat] {
            NSBezierPath(ovalIn: NSRect(
                x: center.x + dx - tipR * 0.55,
                y: bodyY - tipR * 0.55,
                width: tipR * 1.1,
                height: tipR * 1.1
            )).fill()
        }

        // Cheek highlight.
        flesh.setFill()
        NSBezierPath(ovalIn: NSRect(
            x: center.x + s * 0.08,
            y: bodyY + s * 0.02,
            width: s * 0.28,
            height: s * 0.32
        )).fill()

        // Stem stub + leaf on top-rear.
        stemBrown.setFill()
        NSBezierPath(roundedRect: NSRect(
            x: center.x - s * 0.18,
            y: bodyY + bodyH * 0.42,
            width: s * 0.08,
            height: s * 0.18
        ), xRadius: 2, yRadius: 2).fill()

        leafGreen.setFill()
        let leaf = NSBezierPath()
        leaf.move(to: NSPoint(x: center.x - s * 0.1, y: bodyY + bodyH * 0.52))
        leaf.curve(
            to: NSPoint(x: center.x + s * 0.22, y: bodyY + bodyH * 0.62),
            controlPoint1: NSPoint(x: center.x - s * 0.02, y: bodyY + bodyH * 0.72),
            controlPoint2: NSPoint(x: center.x + s * 0.12, y: bodyY + bodyH * 0.78)
        )
        leaf.curve(
            to: NSPoint(x: center.x - s * 0.1, y: bodyY + bodyH * 0.52),
            controlPoint1: NSPoint(x: center.x + s * 0.18, y: bodyY + bodyH * 0.48),
            controlPoint2: NSPoint(x: center.x + s * 0.02, y: bodyY + bodyH * 0.48)
        )
        leaf.close()
        leaf.fill()

        // Twin peashooters from the nose.
        gun.setFill()
        let barrelL = s * 0.42
        let barrelH = s * 0.055
        for dy in [-s * 0.1, s * 0.1] as [CGFloat] {
            NSBezierPath(roundedRect: NSRect(
                x: center.x + bodyW * 0.42,
                y: bodyY + dy - barrelH * 0.5,
                width: barrelL,
                height: barrelH
            ), xRadius: 2, yRadius: 2).fill()
        }
    }

    private func drawSniperScope(w: CGFloat, h: CGFloat) {
        let cx = w * 0.5
        let cy = h * 0.5
        let r = min(w, h) * 0.34
        let locked = sniperReticleHot
        let ink = locked
            ? NSColor(calibratedRed: 1.0, green: 0.28, blue: 0.18, alpha: 1)
            : NSColor(calibratedWhite: 0.92, alpha: 0.9)

        // Thick black glass outside the scope.
        let outer = NSBezierPath(rect: bounds)
        let hole = NSBezierPath(ovalIn: NSRect(x: cx - r, y: cy - r, width: r * 2, height: r * 2))
        outer.append(hole.reversed)
        NSColor(calibratedWhite: 0, alpha: 0.88).setFill()
        outer.fill()

        ink.withAlphaComponent(0.85).setStroke()
        let ring = NSBezierPath(ovalIn: NSRect(x: cx - r, y: cy - r, width: r * 2, height: r * 2))
        ring.lineWidth = locked ? 2.4 : 1.2
        ring.stroke()
        let inner = NSBezierPath(ovalIn: NSRect(x: cx - r * 0.62, y: cy - r * 0.62, width: r * 1.24, height: r * 1.24))
        inner.lineWidth = 0.6
        inner.stroke()

        // Mil ticks, open center so the target stays visible.
        let cross = NSBezierPath()
        let gap: CGFloat = locked ? 5 : 7
        let arm: CGFloat = locked ? 46 : 34
        cross.move(to: NSPoint(x: cx - arm, y: cy))
        cross.line(to: NSPoint(x: cx - gap, y: cy))
        cross.move(to: NSPoint(x: cx + gap, y: cy))
        cross.line(to: NSPoint(x: cx + arm, y: cy))
        cross.move(to: NSPoint(x: cx, y: cy - arm))
        cross.line(to: NSPoint(x: cx, y: cy - gap))
        cross.move(to: NSPoint(x: cx, y: cy + gap))
        cross.line(to: NSPoint(x: cx, y: cy + arm))
        cross.lineWidth = locked ? 1.6 : 1.0
        cross.stroke()

        if locked {
            let box: CGFloat = 18
            let mark = NSBezierPath(rect: NSRect(x: cx - box, y: cy - box, width: box * 2, height: box * 2))
            mark.lineWidth = 1.4
            mark.stroke()
        }

        let hint = sniperScopeReadout.isEmpty ? (locked ? "ON TARGET" : "NO TARGET") : sniperScopeReadout
        let ha: [NSAttributedString.Key: Any] = [
            .font: NSFont.monospacedSystemFont(ofSize: 12, weight: .bold),
            .foregroundColor: ink,
        ]
        let hs = (hint as NSString).size(withAttributes: ha)
        (hint as NSString).draw(at: NSPoint(x: cx - hs.width * 0.5, y: cy - r * 0.78), withAttributes: ha)
    }

    private func drawSniperAmmo(w: CGFloat, h: CGFloat) {
        let label = "LASER  \(sniperAmmo)/\(sniperAmmoMax)"
        let color = sniperAmmo > 0 ? peel : foe
        let attrs: [NSAttributedString.Key: Any] = [
            .font: NSFont.monospacedSystemFont(ofSize: 12, weight: .bold),
            .foregroundColor: color,
        ]
        let size = (label as NSString).size(withAttributes: attrs)
        let origin = NSPoint(x: w - size.width - 28, y: h * 0.42)
        let pad = NSRect(x: origin.x - 10, y: origin.y - 4, width: size.width + 20, height: size.height + 8)
        angledPanel(pad, notch: 6).fill(with: metal)
        angledPanel(pad, notch: 6).stroke(with: color, width: 1.2)
        (label as NSString).draw(at: origin, withAttributes: attrs)
    }

    private func drawScrap(cx: CGFloat, y: CGFloat) {
        let width: CGFloat = shieldFrac > 0.02 || airstrikeTokens > 0 ? 420 : 300
        let rect = NSRect(x: cx - width * 0.5, y: y - 8, width: width, height: 28)
        angledPanel(rect, notch: 10).fill(with: metal)
        angledPanel(rect, notch: 10).stroke(with: peel, width: 1.6)
        let shieldBit = shieldFrac > 0.02 ? String(format: "  SHIELD %d%%", Int(shieldFrac * 100)) : ""
        let nukeBit = airstrikeTokens > 0 ? "  BIG SHOT +\(airstrikeTokens)" : ""
        let text = "SCRAP  \(score)     HULL  \(Int(health))     LIVES  \(livesRemaining)/\(livesMax)\(shieldBit)\(nukeBit)"
        let attrs = labelAttrs(size: 11)
        let size = (text as NSString).size(withAttributes: attrs)
        (text as NSString).draw(at: NSPoint(x: cx - size.width * 0.5, y: y - 2), withAttributes: attrs)
    }

    private func drawBaseBar(cx: CGFloat, y: CGFloat) {
        let width: CGFloat = 360
        let rect = NSRect(x: cx - width * 0.5, y: y - 8, width: width, height: 26)
        angledPanel(rect, notch: 10).fill(with: metal)
        angledPanel(rect, notch: 10).stroke(with: peel, width: 1.6)

        let label = "BASES \(recyclersAlive)/\(recyclersTotal)"
        (label as NSString).draw(at: NSPoint(x: rect.minX + 10, y: y - 2), withAttributes: labelAttrs(size: 10))

        let pipCount = max(recyclerPips.count, 6)
        for i in 0..<pipCount {
            let alive = i < recyclerPips.count ? recyclerPips[i] : false
            let px = rect.minX + 110 + CGFloat(i) * 14
            let pip = NSRect(x: px, y: y + 2, width: 11, height: 8)
            let fill: NSColor
            if alive, i < recyclerPipColors.count {
                fill = recyclerPipColors[i]
            } else if alive {
                fill = foe
            } else {
                fill = metalEdge
            }
            fill.setFill()
            NSBezierPath(rect: pip).fill()
            peel.setStroke()
            let stroke = NSBezierPath(rect: pip)
            stroke.lineWidth = 1
            stroke.stroke()
        }

        let bar = NSRect(x: rect.minX + 200, y: y + 2, width: 70, height: 8)
        metalEdge.setFill()
        NSBezierPath(rect: bar).fill()
        foe.setFill()
        NSBezierPath(rect: NSRect(
            x: bar.minX,
            y: bar.minY,
            width: bar.width * CGFloat(max(0, min(1, enemyBaseFrac))),
            height: bar.height
        )).fill()
        peel.setStroke()
        let stroke = NSBezierPath(rect: bar)
        stroke.lineWidth = 1
        stroke.stroke()

        let hostiles = "HOST \(hostilesAlive)/\(hostilesTotal)"
        (hostiles as NSString).draw(at: NSPoint(x: bar.maxX + 8, y: y - 2), withAttributes: labelAttrs(size: 9))
    }

    private func drawRadar(cx: CGFloat, cy: CGFloat) {
        let r: CGFloat = 78
        let housing = NSRect(x: cx - r - 8, y: cy - r - 8, width: (r + 8) * 2, height: (r + 8) * 2)
        metal.setFill()
        NSBezierPath(ovalIn: housing).fill()
        peel.setStroke()
        let houseStroke = NSBezierPath(ovalIn: housing)
        houseStroke.lineWidth = 2
        houseStroke.stroke()

        let oval = NSRect(x: cx - r, y: cy - r, width: r * 2, height: r * 2)
        NSColor(calibratedRed: 0.05, green: 0.06, blue: 0.04, alpha: 0.9).setFill()
        NSBezierPath(ovalIn: oval).fill()
        peelDim.setStroke()
        let ring = NSBezierPath(ovalIn: oval)
        ring.lineWidth = 1.4
        ring.stroke()
        NSBezierPath(ovalIn: oval.insetBy(dx: r * 0.38, dy: r * 0.38)).stroke()

        let grid = NSBezierPath()
        grid.lineWidth = 0.7
        grid.move(to: NSPoint(x: cx - r, y: cy))
        grid.line(to: NSPoint(x: cx + r, y: cy))
        grid.move(to: NSPoint(x: cx, y: cy - r))
        grid.line(to: NSPoint(x: cx, y: cy + r))
        peel.withAlphaComponent(0.35).setStroke()
        grid.stroke()
        peel.setStroke()

        let needle = NSBezierPath()
        needle.lineWidth = 1.4
        needle.move(to: NSPoint(x: cx, y: cy))
        needle.line(to: NSPoint(x: cx, y: cy + r - 8))
        needle.stroke()

        let ca = cos(heading)
        let sa = sin(heading)
        let range: Float = MissionConfig.radarRange

        // Body frame: forward → up on the disc, visual right → right on the disc.
        // Negate lateral so world-right matches screen-right (not a 180° map flip).
        func local(_ x: Float, _ z: Float) -> (CGFloat, CGFloat) {
            let right = x * ca - z * sa
            let fwd = x * sa + z * ca
            return (
                cx - CGFloat(right / range) * (r - 10),
                cy + CGFloat(fwd / range) * (r - 10)
            )
        }

        for b in blips {
            let (px, py) = local(b.x, b.z)
            let dist = hypot(px - cx, py - cy)
            let color = b.friendly ? friend : foe
            color.setFill()
            color.setStroke()
            switch b.kind {
            case .recycler:
                if dist < r - 8 {
                    let diamond = NSBezierPath()
                    diamond.move(to: NSPoint(x: px, y: py + 7))
                    diamond.line(to: NSPoint(x: px + 6, y: py))
                    diamond.line(to: NSPoint(x: px, y: py - 7))
                    diamond.line(to: NSPoint(x: px - 6, y: py))
                    diamond.close()
                    diamond.fill()
                }
            case .tower:
                if dist < r - 8 {
                    NSBezierPath(rect: NSRect(x: px - 1.5, y: py - 4, width: 3, height: 8)).fill()
                }
            case .tank:
                if dist < r - 8 {
                    NSBezierPath(rect: NSRect(x: px - 2.5, y: py - 2.5, width: 5, height: 5)).fill()
                }
            case .cave:
                let purple = NSColor(calibratedRed: 0.72, green: 0.38, blue: 1.0, alpha: 1)
                purple.setFill()
                if dist < r - 8 {
                    NSBezierPath(ovalIn: NSRect(x: px - 4, y: py - 4, width: 8, height: 8)).fill()
                }
            }
        }

        // Rim nav tick toward enemy recycler when off-disc.
        if let nav = navToBase {
            let (px, py) = local(nav.x, nav.z)
            let dx = px - cx
            let dy = py - cy
            let dist = hypot(dx, dy)
            if dist > r - 12 {
                let nx = dx / dist
                let ny = dy / dist
                let tx = cx + nx * (r - 10)
                let ty = cy + ny * (r - 10)
                foe.setFill()
                let tick = NSBezierPath()
                tick.move(to: NSPoint(x: tx + nx * 5, y: ty + ny * 5))
                tick.line(to: NSPoint(x: tx - ny * 5, y: ty + nx * 5))
                tick.line(to: NSPoint(x: tx + ny * 5, y: ty - nx * 5))
                tick.close()
                tick.fill()
            }
        }

        peel.setFill()
        let tri = NSBezierPath()
        tri.move(to: NSPoint(x: cx, y: cy + 7))
        tri.line(to: NSPoint(x: cx - 5, y: cy - 5))
        tri.line(to: NSPoint(x: cx + 5, y: cy - 5))
        tri.close()
        tri.fill()
    }

    private func drawWeapon(origin: NSPoint) {
        let rect = NSRect(x: origin.x, y: origin.y, width: 178, height: 124)
        angledPanel(rect, notch: 14).fill(with: metal)
        let critical = health <= 35
        if critical {
            let pulse = 0.35 + 0.65 * CGFloat(0.5 + 0.5 * sin(titleBlinkPhase * 7))
            // Outer glow — large pulsing red frame around the whole panel.
            let outer = rect.insetBy(dx: -10, dy: -10)
            angledPanel(outer, notch: 18).stroke(
                with: foe.withAlphaComponent(pulse * 0.35),
                width: 10
            )
            let mid = rect.insetBy(dx: -5, dy: -5)
            angledPanel(mid, notch: 16).stroke(
                with: foe.withAlphaComponent(pulse * 0.7),
                width: 5.5
            )
            angledPanel(rect, notch: 14).stroke(
                with: foe.withAlphaComponent(pulse),
                width: 3.5
            )
        } else {
            angledPanel(rect, notch: 14).stroke(with: peel, width: 1.6)
        }

        metalEdge.setFill()
        NSBezierPath(rect: NSRect(x: origin.x + 10, y: origin.y + 22, width: 12, height: 84)).fill()
        peel.setFill()
        NSBezierPath(rect: NSRect(
            x: origin.x + 10,
            y: origin.y + 22,
            width: 12,
            height: 84 * CGFloat(max(0, min(1, health / 100)))
        )).fill()
        // Jet fuel bar
        metalEdge.setFill()
        NSBezierPath(rect: NSRect(x: origin.x + 26, y: origin.y + 22, width: 8, height: 84)).fill()
        lamp.setFill()
        NSBezierPath(rect: NSRect(
            x: origin.x + 26,
            y: origin.y + 22,
            width: 8,
            height: 84 * CGFloat(max(0, min(1, jumpReady)))
        )).fill()

        ("GUNS" as NSString).draw(at: NSPoint(x: origin.x + 44, y: origin.y + 96), withAttributes: labelAttrs())
        let left = nextGunLeft ? "> TWIN L" : "  TWIN L"
        let right = nextGunLeft ? "  TWIN R" : "> TWIN R"
        (left as NSString).draw(at: NSPoint(x: origin.x + 44, y: origin.y + 76), withAttributes: labelAttrs())
        (right as NSString).draw(at: NSPoint(x: origin.x + 44, y: origin.y + 60), withAttributes: labelAttrs())

        // Heat bar under the twin readout.
        let heatLabel = gunOverheated ? "OVERHEAT" : String(format: "HEAT  %d%%", Int(gunHeat * 100))
        let heatColor = gunOverheated ? foe : (gunHeat > 0.7 ? foe : peel)
        let heatAttrs: [NSAttributedString.Key: Any] = [
            .font: NSFont.monospacedSystemFont(ofSize: 10, weight: .bold),
            .foregroundColor: heatColor,
        ]
        (heatLabel as NSString).draw(at: NSPoint(x: origin.x + 44, y: origin.y + 46), withAttributes: heatAttrs)
        metalEdge.setFill()
        NSBezierPath(rect: NSRect(x: origin.x + 44, y: origin.y + 40, width: 120, height: 4)).fill()
        heatColor.setFill()
        NSBezierPath(rect: NSRect(
            x: origin.x + 44,
            y: origin.y + 40,
            width: 120 * CGFloat(max(0, min(1, gunHeat))),
            height: 4
        )).fill()

        let peelLabel = grenadeCharge > 0.02 ? String(format: "PEEL  %d%%", Int(grenadeCharge * 100)) : "PEEL   F"
        (peelLabel as NSString).draw(at: NSPoint(x: origin.x + 44, y: origin.y + 24), withAttributes: labelAttrs())

        let zombieLabel: String
        if zombieCool > 0.05, zombieCharges > 0 {
            zombieLabel = String(format: "ZOMBIE Z (%d left)  %.0fs", zombieCharges, zombieCool)
        } else {
            zombieLabel = String(format: "ZOMBIE Z (%d left)", zombieCharges)
        }
        let zombieColor = zombieCharges <= 0
            ? peelDim
            : (zombieCool > 0.05 ? foe : NSColor(calibratedRed: 0.35, green: 0.9, blue: 0.3, alpha: 1))
        let zombieAttrs: [NSAttributedString.Key: Any] = [
            .font: NSFont.monospacedSystemFont(ofSize: 10, weight: .bold),
            .foregroundColor: zombieColor,
        ]
        (zombieLabel as NSString).draw(at: NSPoint(x: origin.x + 44, y: origin.y + 8), withAttributes: zombieAttrs)
    }

    private func angledPanel(_ rect: NSRect, notch: CGFloat) -> NSBezierPath {
        let p = NSBezierPath()
        p.move(to: NSPoint(x: rect.minX + notch, y: rect.maxY))
        p.line(to: NSPoint(x: rect.maxX, y: rect.maxY))
        p.line(to: NSPoint(x: rect.maxX, y: rect.minY + notch))
        p.line(to: NSPoint(x: rect.maxX - notch, y: rect.minY))
        p.line(to: NSPoint(x: rect.minX, y: rect.minY))
        p.line(to: NSPoint(x: rect.minX, y: rect.maxY - notch))
        p.close()
        return p
    }
}

private extension NSBezierPath {
    func fill(with color: NSColor) {
        color.setFill()
        fill()
    }

    func stroke(with color: NSColor, width: CGFloat) {
        color.setStroke()
        lineWidth = width
        stroke()
    }
}
