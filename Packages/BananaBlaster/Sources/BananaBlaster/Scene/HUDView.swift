import AppKit
import ClassicUI

/// Cockpit chrome — mockup layout: status bars, right stack, flesh radar, teal reticle.
final class HUDView: NSView {
    var health: Float = 100
    var jumpReady: Float = 1
    var shieldFrac: Float = 0
    var speed: Float = 0
    var nextGunLeft = true
    var gunHeat: Float = 0
    var gunOverheated = false
    var paused = false
    /// Full-screen command reference (H).
    var showHelp = false
    /// Comic briefing (paused over the live moon).
    var showIntro = false
    /// 0…4 while `showIntro` is on.
    var introStep = 0
    /// Wing order menu (V).
    var wingMenuOpen = false
    /// Highlighted row while the wing menu is open.
    var wingMenuCursor: GameSession.WingOrder = .units
    /// Current peon wing order.
    var wingOrder: GameSession.WingOrder = .units
    var showClickHint = true
    var cockpit = false
    var score: Int = 0
    /// Living allied tanks, hovers, bomb, mothership, and the rest.
    var allyUnitCount: Int = 0
    var heading: Float = 0
    var blips: [GameSession.RadarBlip] = []
    var baseRadarMarks: [GameSession.BaseRadarMark] = []
    /// Banana Palace — yellow home dot on the radar.
    var homeRadarMark: (x: Float, z: Float)?
    var sitRep: GameSession.SitRep?
    var grenadeCharge: Float = 0
    var grenadeAmmo: Int = 40
    var zombieCharges: Int = 3
    var zombieCool: Float = 0
    var enemyBaseFrac: Float = 1
    var recyclersAlive: Int = 6
    var recyclersTotal: Int = 7
    var recyclerPips: [Bool] = Array(repeating: true, count: 9)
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
    /// Red under-reticle abort when a Brutalist force field blocks a nuke paint.
    var forceFieldAbortLine: String?
    var sniperZoomed = false
    var sniperAmmo: Int = 20
    var sniperAmmoMax: Int = 20
    /// Scoped reticle: true when the crosshair is on a disco orb.
    var sniperReticleHot = false
    var sniperScopeReadout = ""
    var interactionPrompt: String?
    /// tank / onFoot / cave — cave shop / on-foot chrome.
    var controlModeName: String = "tank"
    /// Flat Zelda cave shop (nil when not in a cave).
    var cavePrizeKind: CaveLootKind?
    var cavePrizeLooted = false
    /// Scrap-yard build menu (B).
    var buildMenuOpen = false
    /// Selected craft index into the dual showroom (0 = Bag Bros, 1 = Mothership).
    var buildMenuSelectedIndex: Int = 0
    /// Columns: (name, cost, bake seconds, lock line when the craft cannot be bought).
    var buildMenuColumns: [(name: String, cost: Int, seconds: Int, lockLine: String?)] = []
    var buildMenuScrap: Int = 0
    var buildMenuFlash: String?
    /// Scrap factory progress under status bars (nil = hidden).
    var scrapBuildProgress: Float?
    var scrapBuildLabel: String?
    /// Banana Palace hull fraction 0…1.
    var bananaHQHealthFrac: Float = 1
    /// Soft jazz pulse on the BASE bar while marauders are leaning on HQ.
    var bananaHQUnderAttack = false
    /// Under-reticle READY blink.
    var scrapReadyLine: String?
    var scrapReadyVisible = false
    /// Pill effect countdown drawn above the tank (screen space).
    var pillStatusLine: String?
    var pillStatusScreenPoint: NSPoint?
    /// Age of "IT'S CLOBBERIN' TIME" title (nil when idle).
    var clobberTitleAge: Float?
    /// Age of Brutalist City unlock slam (nil when idle).
    var finalBattleTitleAge: Float?
    /// Batman-TV comic splat cards (resource name + normalized pos + age seconds).
    var clobberComics: [(name: String, nx: Float, ny: Float, age: Float)] = []
    /// Fade duration for comic cards (mirrors MissionConfig — adjustable).
    var clobberComicFadeSeconds: Float = 3
    /// Max drawn width for each transparent comic card (peak punch size).
    var clobberComicMaxWidth: CGFloat = 130
    /// Keep comics this many points inside the viewport edges.
    var clobberComicEdgeInset: CGFloat = 200

    /// Cockpit chrome — colors / widths come from `HUDTheme` (tunable defaults = original peel).
    private var peel: NSColor { HUDTheme.peel }
    private var clobberImageCache: [String: NSImage] = [:]
    private var peelDim: NSColor { HUDTheme.peelDim }
    private var metal: NSColor { HUDTheme.metal }
    private let metalEdge = NSColor(calibratedRed: 0.14, green: 0.14, blue: 0.15, alpha: 1)
    private let lamp = NSColor(calibratedRed: 0.95, green: 0.95, blue: 0.88, alpha: 1)
    private var glass: NSColor { HUDTheme.glass }
    private var chromeBorder: CGFloat { HUDTheme.borderWidth }
    private let foe = NSColor(calibratedRed: 1, green: 0.25, blue: 0.18, alpha: 1)
    private let friend = NSColor(calibratedRed: 0.35, green: 0.95, blue: 0.4, alpha: 1)
    private var ditherCache: [String: NSImage] = [:]

    private var peelStroke: NSColor { HUDTheme.peelStroke }
    private var peelText: NSColor { HUDTheme.peelText }
    private var peelTextDim: NSColor { HUDTheme.peelTextDim }

    private func peelGlowShadow() -> NSShadow {
        HUDTheme.glowShadow()
    }

    private func withPeelGlow(_ draw: () -> Void) {
        if HUDTheme.glowBlur > 0.01, HUDTheme.glowAlpha > 0.01 {
            NSGraphicsContext.saveGraphicsState()
            peelGlowShadow().set()
            draw()
            NSGraphicsContext.restoreGraphicsState()
        } else {
            draw()
        }
    }

    private func textAttrs(
        size: CGFloat,
        weight: NSFont.Weight = .bold,
        color: NSColor,
        kern: CGFloat? = nil,
        glow: Bool = true
    ) -> [NSAttributedString.Key: Any] {
        var attrs: [NSAttributedString.Key: Any] = [
            .font: ClassicTypography.geneva(ofSize: size),
            .foregroundColor: color,
        ]
        if let kern { attrs[.kern] = kern }
        if glow, HUDTheme.glowBlur > 0.01, HUDTheme.glowAlpha > 0.01 {
            attrs[.shadow] = peelGlowShadow()
        }
        return attrs
    }

    private func drawHUDLabel(_ text: String, at point: NSPoint, attrs: [NSAttributedString.Key: Any]) {
        ClassicDrawing.withCrispText {
            ClassicDrawing.drawPixelString(text, at: point, attributes: attrs, in: self)
        }
    }

    /// Status / CTA — crisp exact-24 Geneva (BOARD, banners, PRESS SPACE, RESTART, cave).
    private func statusPromptAttrs(color: NSColor = HUDTheme.reticle) -> [NSAttributedString.Key: Any] {
        var attrs: [NSAttributedString.Key: Any] = [
            .font: ClassicTypography.genevaExact(ofSize: HUDTheme.statusPromptSize),
            .foregroundColor: color,
        ]
        if HUDTheme.glowBlur > 0.01, HUDTheme.glowAlpha > 0.01 {
            attrs[.shadow] = peelGlowShadow()
        }
        return attrs
    }

    private func drawCenteredPrompt(_ text: String, y: CGFloat, color: NSColor = HUDTheme.reticle) {
        let attrs = statusPromptAttrs(color: color)
        let size = (text as NSString).size(withAttributes: attrs)
        drawHUDLabel(text, at: NSPoint(x: (bounds.width - size.width) * 0.5, y: y), attrs: attrs)
    }

    private func drawStatusPrompt(
        _ text: String,
        belowReticleY: CGFloat,
        color: NSColor = HUDTheme.reticle,
        extraDrop: CGFloat = 0
    ) {
        let attrs = statusPromptAttrs(color: color)
        let size = (text as NSString).size(withAttributes: attrs)
        let y = belowReticleY - HUDTheme.reticlePromptDrop - extraDrop
        drawHUDLabel(text, at: NSPoint(x: (bounds.width - size.width) * 0.5, y: y), attrs: attrs)
    }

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
        if showHelp {
            drawHelpOverlay(w: w, h: h)
            return
        }
        if showIntro {
            drawIntroBriefing(w: w, h: h)
            return
        }
        if controlModeName == "cave" {
            drawCaveShop(w: w, h: h)
            return
        }
        if buildMenuOpen {
            drawBuildMenu(w: w, h: h)
            return
        }

        if cockpit {
            drawBananaInterior(w: w, h: h)
        }
        let reticleY = h * (cockpit ? 0.52 : 0.50)
        let targetLocked = targetName != nil && targetHealthFrac != nil
        // Wing line owns the slot under the diamond. Prompts drop further when a target bar is up.
        let promptExtra: CGFloat = targetLocked ? 36 : 0
        drawReticle(cx: w * 0.5, cy: reticleY)
        drawWingOrderLine(belowReticleY: reticleY)
        drawTargetReadout(cx: w * 0.5, cy: reticleY - 52)
        drawStatusBars(origin: NSPoint(x: 18, y: h - 22))
        drawSitRep()
        drawRightStack(w: w, h: h)
        drawWeaponStack(w: w, h: h)
        drawRadar(cx: Self.radarCenterX, cy: Self.radarCenterY)
        drawAirstrikeReadout(cx: w * 0.5, y: h * 0.18)
        // Action prompts sit under the wing line (and the target bar when one is locked).
        drawInteractionPrompt(w: w, h: h, belowReticleY: reticleY, extraDrop: promptExtra)
        drawPillStatus()
        if sniperZoomed {
            drawSniperScope(w: w, h: h)
            drawSniperAmmo(w: w, h: h)
        } else if controlModeName == "onFoot" {
            drawSniperAmmo(w: w, h: h)
        }

        // Full-screen Batman comic hits (under the pickup title).
        drawClobberComics(w: w, h: h)

        // Interaction prompts own the under-reticle slot (e.g. BOARD (E) beats EJECT flash).
        let hasInteraction = !(interactionPrompt?.isEmpty ?? true)
        let showingReady = scrapReadyVisible && !(scrapReadyLine?.isEmpty ?? true)
        let abortRed = NSColor(calibratedRed: 1.0, green: 0.18, blue: 0.12, alpha: 1)
        if let forceFieldAbortLine, !forceFieldAbortLine.isEmpty {
            drawStatusPrompt(forceFieldAbortLine, belowReticleY: reticleY, color: abortRed, extraDrop: promptExtra)
        } else if showingReady, let scrapReadyLine {
            drawStatusPrompt(scrapReadyLine, belowReticleY: reticleY, color: HUDTheme.labelWhite, extraDrop: promptExtra)
        } else if let bannerOverlay, !hasInteraction,
           missionOverlay == nil, clobberTitleAge == nil, finalBattleTitleAge == nil {
            drawStatusPrompt(bannerOverlay, belowReticleY: reticleY, color: HUDTheme.labelWhite, extraDrop: promptExtra)
        }

        if let airstrikeCallsign {
            drawAirstrikeCallsign(airstrikeCallsign, w: w, h: h)
        }

        if showClickHint {
            drawStatusPrompt("CLICK TO ARM SIGHT", belowReticleY: reticleY, extraDrop: promptExtra)
        }

        // Non-blocking wing order panel — lower right over the live cockpit.
        if wingMenuOpen {
            drawWingCommandMenu(w: w)
        }

        // Pickup / unlock titles sit above chrome / comics so they can't hide under the HUD.
        drawClobberTitle(w: w, h: h)
        drawFinalBattleTitle(w: w, h: h)

        if health <= HUDTheme.lowHullThreshold {
            drawLowHullFramePulse(w: w, h: h)
        }

        if let deathOverlay, !deathOverlay.isEmpty {
            drawDeathScreen(deathOverlay, w: w, h: h)
            if let missionHint {
                drawCenteredPrompt(missionHint, y: h * 0.22, color: peelTextDim)
            }
        } else if let missionOverlay {
            drawHalftoneCaption(missionOverlay, w: w, h: h, washAlpha: 0.55)
            if let missionHint {
                drawCenteredPrompt(missionHint, y: h * 0.28, color: peelTextDim)
            }
        } else if paused {
            drawHalftoneCaption("PAUSED", w: w, h: h, washAlpha: 0.55)
            drawCenteredPrompt("H  HELP", y: h * 0.28, color: peelTextDim)
        }
    }

    /// Soft red vignette frame — pulses when hull is critical.
    private func drawLowHullFramePulse(w: CGFloat, h: CGFloat) {
        let pulse = 0.35 + 0.65 * CGFloat(0.5 + 0.5 * sin(titleBlinkPhase * 7))
        let insets: [(CGFloat, CGFloat, CGFloat)] = [
            (18, 14, pulse * 0.28),
            (10, 7, pulse * 0.55),
            (4, 3.5, pulse * 0.9),
        ]
        for (inset, width, alpha) in insets {
            let rect = bounds.insetBy(dx: inset, dy: inset)
            guard rect.width > 8, rect.height > 8 else { continue }
            foe.withAlphaComponent(alpha).setStroke()
            let path = NSBezierPath(rect: rect)
            path.lineWidth = width
            path.stroke()
        }
    }

    /// Vintage title/death lettering — peel halftone dots (BANANA BLASTER / YOU ARE DEAD / PAUSED).
    private func drawHalftoneCaption(_ text: String, w: CGFloat, h: CGFloat, washAlpha: CGFloat) {
        drawHalftoneWash(w: w, h: h, washAlpha: washAlpha)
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

    private func drawDeathScreen(_ text: String, w: CGFloat, h: CGFloat) {
        drawHalftoneCaption(text, w: w, h: h, washAlpha: 0.72)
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
        let ha = statusPromptAttrs(color: peelText)
        let hs = (header as NSString).size(withAttributes: ha)
        drawHUDLabel(header, at: NSPoint(x: (w - hs.width) * 0.5, y: h * 0.68), attrs: ha)

        let briefing = "BRIEFING"
        let ba = textAttrs(size: HUDTheme.labelSize, color: peelTextDim)
        let bs = (briefing as NSString).size(withAttributes: ba)
        drawHUDLabel(briefing, at: NSPoint(x: (w - bs.width) * 0.5, y: h * 0.68 - 22), attrs: ba)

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
        let la = textAttrs(size: HUDTheme.labelSize, color: peelText)
        let ls = (line as NSString).size(withAttributes: la)
        drawHUDLabel(line, at: NSPoint(x: (w - ls.width) * 0.5, y: barY - 28), attrs: la)

        let pct = String(format: "%d%%", Int((loadingFrac * 100).rounded()))
        let pa = textAttrs(size: HUDTheme.labelSize, color: peelTextDim)
        let ps = (pct as NSString).size(withAttributes: pa)
        drawHUDLabel(pct, at: NSPoint(x: (w - ps.width) * 0.5, y: barY + barH + 8), attrs: pa)

        // OK ticks for finished steps.
        let tickAttrs = textAttrs(size: HUDTheme.labelSize, color: friend)
        var tickY = barY - 52
        for step in loadingDoneSteps.suffix(6) {
            let tick = "OK  \(step)"
            let ts = (tick as NSString).size(withAttributes: tickAttrs)
            drawHUDLabel(tick, at: NSPoint(x: (w - ts.width) * 0.5, y: tickY), attrs: tickAttrs)
            tickY -= 18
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
        peelStroke.setStroke()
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
            .foregroundColor: peelText,
            .kern: 2.4,
            .shadow: peelGlowShadow(),
        ]
        let cs = (cracked as NSString).size(withAttributes: crackAttrs)
        (cracked as NSString).draw(
            at: NSPoint(x: (w - cs.width) * 0.5, y: h * 0.58 - titleH * 2.35),
            withAttributes: crackAttrs
        )

        // Tiny blinker like old cracktros.
        let blinkOn = sin(titleBlinkPhase * 5) > -0.15
        if blinkOn {
            drawCenteredPrompt("PRESS SPACE TO START", y: h * 0.18, color: peelText)
        }

        let tip = "HOLD X  AIRSTRIKE   ·   F  PEEL   ·   X  FLIP ENEMY   ·   SHIFT  JETS"
        let ta = textAttrs(size: HUDTheme.labelSize, color: peelTextDim)
        let ts = (tip as NSString).size(withAttributes: ta)
        drawHUDLabel(tip, at: NSPoint(x: (w - ts.width) * 0.5, y: h * 0.11), attrs: ta)
    }

    /// Comic cards — moon stays visible under the wash.
    private func drawIntroBriefing(w: CGFloat, h: CGFloat) {
        drawHalftoneWash(w: w, h: h, washAlpha: 0.72)
        let card = IntroBriefing.card(at: introStep)

        let titleH = Self.halftoneTitleLineHeight(viewHeight: h) * 0.52
        var titleY = h * 0.78
        for line in card.titleLines {
            drawHalftoneText(
                line,
                center: NSPoint(x: w * 0.5, y: titleY),
                height: titleH,
                color: peel
            )
            titleY -= titleH * 1.12
        }

        let bodyMaxW = w - 48
        var bodyY = titleY - 6
        let bodyAttrs = textAttrs(size: IntroBriefing.bodySize, color: peelText)
        let bodyLineH: CGFloat = IntroBriefing.bodySize + 6
        for line in card.body {
            let wrapped = wrapToWidth(line, attrs: bodyAttrs, maxWidth: bodyMaxW)
            for part in wrapped {
                let size = (part as NSString).size(withAttributes: bodyAttrs)
                drawHUDLabel(
                    part,
                    at: NSPoint(x: (w - size.width) * 0.5, y: bodyY),
                    attrs: bodyAttrs
                )
                bodyY -= bodyLineH
            }
            bodyY -= 6
        }

        drawIntroStepDots(w: w, y: h * 0.16)
        drawCenteredPrompt(IntroBriefing.footer(for: introStep), y: h * 0.07, color: peelText)
    }

    private func drawIntroStepDots(w: CGFloat, y: CGFloat) {
        let gap: CGFloat = 22
        let attrsCurrent = textAttrs(size: 16, color: peelText)
        let attrsIdle = textAttrs(size: 16, color: peelTextDim)
        let labels = (0..<IntroBriefing.cardCount).map { "\($0 + 1)" }
        let widths = labels.enumerated().map { index, text -> CGFloat in
            let attrs = index == introStep ? attrsCurrent : attrsIdle
            return (text as NSString).size(withAttributes: attrs).width
        }
        let total = widths.reduce(0, +) + gap * CGFloat(max(0, labels.count - 1))
        var x = (w - total) * 0.5
        for (index, text) in labels.enumerated() {
            let attrs = index == introStep ? attrsCurrent : attrsIdle
            drawHUDLabel(text, at: NSPoint(x: x, y: y), attrs: attrs)
            x += widths[index] + gap
        }
    }

    private func wrapToWidth(
        _ text: String,
        attrs: [NSAttributedString.Key: Any],
        maxWidth: CGFloat
    ) -> [String] {
        if (text as NSString).size(withAttributes: attrs).width <= maxWidth {
            return [text]
        }
        var lines: [String] = []
        var current = ""
        for word in text.split(separator: " ") {
            let next = current.isEmpty ? String(word) : current + " " + word
            if (next as NSString).size(withAttributes: attrs).width <= maxWidth {
                current = next
            } else {
                if !current.isEmpty { lines.append(current) }
                current = String(word)
            }
        }
        if !current.isEmpty { lines.append(current) }
        return lines.isEmpty ? [text] : lines
    }

    /// Shared title / win / lose lettering — dense peel dots over a black underlay.
    private func drawHalftoneText(
        _ text: String,
        center: NSPoint,
        height: CGFloat,
        color: NSColor,
        fraction: CGFloat = 1
    ) {
        guard fraction > 0.01 else { return }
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
            fraction: fraction
        )
    }

    /// Big-game font flash — IT'S / CLOBBERIN' / TIME slam in one after another.
    /// Independent of `clobber_test` — any clobber pickup triggers this.
    private func drawClobberTitle(w: CGFloat, h: CGFloat) {
        guard let age = clobberTitleAge else { return }
        let hold = MissionConfig.clobberTitleHold
        let fade = MissionConfig.clobberTitleFade
        let stagger = MissionConfig.clobberTitleWordStagger
        let slam = max(0.06, MissionConfig.clobberTitleWordSlam)

        let fadeAlpha: CGFloat
        if age < hold {
            fadeAlpha = 1
        } else {
            fadeAlpha = CGFloat(max(0, 1 - (age - hold) / max(0.01, fade)))
        }
        guard fadeAlpha > 0.02 else { return }

        // Hard wash — slam words must read on bright terrain / busy HUD.
        NSColor(calibratedWhite: 0, alpha: 0.55 * fadeAlpha).setFill()
        NSBezierPath(rect: bounds).fill()

        let words: [(text: String, line: Int)] = [
            ("IT'S", 0),
            ("CLOBBERIN'", 0),
            ("TIME", 1),
        ]
        let lineH = Self.halftoneTitleLineHeight(viewHeight: h) * 1.12
        let line0Y = h * 0.58
        let line1Y = line0Y - lineH * 1.12
        let gap = lineH * 0.22

        func wordWidth(_ text: String, height: CGFloat) -> CGFloat {
            let font = NSFont.systemFont(ofSize: height * 0.92, weight: .black)
            return (text as NSString).size(withAttributes: [.font: font]).width
        }

        let line0Words = words.filter { $0.line == 0 }
        let line0Total = line0Words.reduce(CGFloat(0)) { $0 + wordWidth($1.text, height: lineH) }
            + gap * CGFloat(max(0, line0Words.count - 1))
        var line0Cursor = w * 0.5 - line0Total * 0.5

        for (wi, word) in words.enumerated() {
            let enterAt = Float(wi) * stagger
            let local = age - enterAt
            guard local >= 0 else { continue }

            // Slam: oversized → rest. Never start invisible — min alpha so it always shows.
            let slamT = min(1, local / slam)
            let eased = 1 - (1 - CGFloat(slamT)) * (1 - CGFloat(slamT))
            let scale: CGFloat = 1.85 - 0.85 * eased
            let wordAlpha = fadeAlpha * max(0.75, eased)
            guard wordAlpha > 0.02 else { continue }

            let restW = wordWidth(word.text, height: lineH)
            let drawH = lineH * scale
            let cy = word.line == 0 ? line0Y : line1Y
            let cx: CGFloat
            if word.line == 0 {
                cx = line0Cursor + restW * 0.5
                line0Cursor += restW + gap
            } else {
                cx = w * 0.5
            }

            // Light rattle after the slam lands (not the old full-line wave).
            var vibX: CGFloat = 0
            var vibY: CGFloat = 0
            if slamT >= 1 {
                let phase = CGFloat(age) * 2.2 + CGFloat(wi) * 0.7
                vibX = sin(phase) * 1.8
                vibY = cos(phase * 1.15) * 2.2
            }

            drawHalftoneText(
                word.text,
                center: NSPoint(x: cx + vibX, y: cy + vibY),
                height: drawH,
                color: peel,
                fraction: wordAlpha
            )
        }
    }

    /// Brutalist City unlock — call-to-action slam when the final boss pad drops in.
    private func drawFinalBattleTitle(w: CGFloat, h: CGFloat) {
        guard let age = finalBattleTitleAge else { return }
        let hold = MissionConfig.finalBattleTitleHold
        let fade = MissionConfig.finalBattleTitleFade
        let stagger = MissionConfig.finalBattleTitleWordStagger
        let slam = max(0.06, MissionConfig.finalBattleTitleWordSlam)
        let lines = MissionConfig.finalBattleTitleLines
        guard !lines.isEmpty else { return }

        let fadeAlpha: CGFloat
        if age < hold {
            fadeAlpha = 1
        } else {
            fadeAlpha = CGFloat(max(0, 1 - (age - hold) / max(0.01, fade)))
        }
        guard fadeAlpha > 0.02 else { return }

        NSColor(calibratedWhite: 0, alpha: 0.55 * fadeAlpha).setFill()
        NSBezierPath(rect: bounds).fill()

        // Slightly tighter than title death lettering so the long CTA fits.
        let lineH = Self.halftoneTitleLineHeight(viewHeight: h) * 0.78
        let blockH = CGFloat(lines.count) * lineH * 1.15
        let topY = h * 0.55 + blockH * 0.35

        for (li, text) in lines.enumerated() {
            let enterAt = Float(li) * stagger
            let local = age - enterAt
            guard local >= 0 else { continue }

            let slamT = min(1, local / slam)
            let eased = 1 - (1 - CGFloat(slamT)) * (1 - CGFloat(slamT))
            let scale: CGFloat = 1.55 - 0.55 * eased
            let wordAlpha = fadeAlpha * max(0.75, eased)
            guard wordAlpha > 0.02 else { continue }

            let drawH = lineH * scale
            let cy = topY - CGFloat(li) * lineH * 1.15
            var vibX: CGFloat = 0
            var vibY: CGFloat = 0
            if slamT >= 1 {
                let phase = CGFloat(age) * 2.2 + CGFloat(li) * 0.7
                vibX = sin(phase) * 1.4
                vibY = cos(phase * 1.15) * 1.8
            }

            drawHalftoneText(
                text,
                center: NSPoint(x: w * 0.5 + vibX, y: cy + vibY),
                height: drawH,
                color: peel,
                fraction: wordAlpha
            )
        }
    }

    private func drawClobberComics(w: CGFloat, h: CGFloat) {
        let life = max(0.05, clobberComicFadeSeconds)
        let startW = MissionConfig.clobberComicStartWidth
        let peakW = max(startW, MissionConfig.clobberComicPeakWidth)
        let punchFrac = CGFloat(max(0.05, min(0.45, MissionConfig.clobberComicPunchFrac)))
        for comic in clobberComics {
            let t = CGFloat(comic.age / life)
            guard t < 1 else { continue }
            guard let image = clobberComicImage(named: comic.name) else { continue }

            // Punch: start → peak quick, then scale down + fade for the rest of life.
            let width: CGFloat
            let alpha: CGFloat
            if t <= punchFrac {
                let u = t / punchFrac
                let eased = 1 - (1 - u) * (1 - u) // ease-out snap
                width = startW + (peakW - startW) * eased
                alpha = 1
            } else {
                let u = (t - punchFrac) / (1 - punchFrac)
                let eased = u * u // ease-in shrink
                width = peakW * (1 - eased)
                alpha = 1 - eased
            }
            guard alpha > 0.02, width > 2 else { continue }

            let srcW = max(1, image.size.width)
            let srcH = max(1, image.size.height)
            let dw = width
            let dh = dw * (srcH / srcW)
            let inset = max(0, clobberComicEdgeInset)
            let minCX = inset + dw * 0.5
            let maxCX = max(minCX, w - inset - dw * 0.5)
            let minCY = inset + dh * 0.5
            let maxCY = max(minCY, h - inset - dh * 0.5)
            let cx = min(max(CGFloat(comic.nx) * w, minCX), maxCX)
            let cy = min(max(CGFloat(comic.ny) * h, minCY), maxCY)
            let rect = NSRect(x: cx - dw * 0.5, y: cy - dh * 0.5, width: dw, height: dh)
            image.draw(in: rect, from: .zero, operation: .sourceOver, fraction: alpha)
        }
    }

    private func clobberComicImage(named name: String) -> NSImage? {
        if let cached = clobberImageCache[name] { return cached }
        if let url = Bundle.module.url(forResource: name, withExtension: "png", subdirectory: "Clobber")
            ?? Bundle.module.url(forResource: name, withExtension: "png"),
           let img = NSImage(contentsOf: url)
        {
            clobberImageCache[name] = img
            return img
        }
        return nil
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
            .foregroundColor: color.withAlphaComponent(0.72),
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
                color.withAlphaComponent(0.52 + dens * 0.22).setFill()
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
        // Painting progress only — no cooldown clock (strikes are token-limited).
        guard airstrikeCharge > 0.02 else { return }
        let label = String(format: "PAINTING TARGET  %d%%", Int(airstrikeCharge * 100))
        let attrs = statusPromptAttrs(color: HUDTheme.labelWhite)
        let size = (label as NSString).size(withAttributes: attrs)
        drawHUDLabel(label, at: NSPoint(x: cx - size.width * 0.5, y: y + 14), attrs: attrs)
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
        peelStroke.setStroke()
        lip.lineWidth = chromeBorder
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
        withPeelGlow {
            peelStroke.setStroke()
            dash.lineWidth = chromeBorder + 0.2
            dash.stroke()
        }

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
        let color = HUDTheme.reticle
        color.setStroke()
        let p = NSBezierPath()
        p.lineWidth = 1.4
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
        inner.lineWidth = 1.1
        inner.move(to: NSPoint(x: cx - 5, y: cy))
        inner.line(to: NSPoint(x: cx + 5, y: cy))
        inner.move(to: NSPoint(x: cx, y: cy - 5))
        inner.line(to: NSPoint(x: cx, y: cy + 5))
        inner.stroke()
    }

    private func drawTargetReadout(cx: CGFloat, cy: CGFloat) {
        guard let targetName, let frac = targetHealthFrac else { return }
        let attrs = labelAttrs(size: 16)
        let size = (targetName as NSString).size(withAttributes: attrs)
        drawHUDLabel(targetName, at: NSPoint(x: cx - size.width * 0.5, y: cy), attrs: attrs)
        let barW: CGFloat = 90
        let bar = NSRect(x: cx - barW * 0.5, y: cy - 14, width: barW, height: 6)
        metalEdge.setFill()
        NSBezierPath(rect: bar).fill()
        foe.setFill()
        NSBezierPath(rect: NSRect(x: bar.minX, y: bar.minY, width: barW * CGFloat(max(0, min(1, frac))), height: 6)).fill()
    }

    private func labelAttrs(size: CGFloat = 16) -> [NSAttributedString.Key: Any] {
        textAttrs(size: size, color: HUDTheme.labelWhite)
    }

    /// Radar disc layout — shared with sit-rep so the panel stays just above the map.
    private static let radarCenterX: CGFloat = 118
    private static let radarCenterY: CGFloat = 132
    private static let radarRadius: CGFloat = 96

    /// Sit-rep between status bars and radar — closer to the map.
    private func drawSitRep() {
        guard let sitRep else { return }
        let radarTop = Self.radarCenterY + Self.radarRadius
        let gapAboveRadar: CGFloat = 10

        let towerCyan = NSColor(calibratedRed: 0.45, green: 0.88, blue: 0.95, alpha: 1)
        let threatRed = foe
        let freeGreen = friend
        let stateColor = sitRep.protected ? threatRed : freeGreen

        let titleAttrs = textAttrs(size: 11, color: HUDTheme.labelWhite)
        let towerAttrs = textAttrs(size: 10, color: towerCyan)
        let stateAttrs = textAttrs(size: 10, color: stateColor)
        let padX: CGFloat = 10
        let padY: CGFloat = 8
        let rowH: CGFloat = 14
        let labelColW: CGFloat = 62
        let barW: CGFloat = 90
        let barH: CGFloat = 6
        let titleH: CGFloat = 16
        let enemiesH: CGFloat = 14
        let ptCount = sitRep.powerTowers.count
        let baseRowH: CGFloat = rowH
        let panelH = padY * 2 + titleH + CGFloat(ptCount) * rowH + baseRowH + enemiesH + 4
        let panelW: CGFloat = 178
        let origin = NSPoint(x: 18, y: radarTop + gapAboveRadar)
        let rect = NSRect(x: origin.x, y: origin.y, width: panelW, height: panelH)
        let panel = angledPanel(rect, notch: 10)
        fillHUDPanel(panel)
        strokeHUDPanel(panel)

        var y = origin.y + panelH - padY - titleH
        let title = "\(sitRep.campaignIndex) / \(sitRep.shortName)"
        drawHUDLabel(title, at: NSPoint(x: origin.x + padX, y: y + 2), attrs: titleAttrs)
        y -= 2

        let track = NSColor(calibratedWhite: HUDTheme.barTrackWhite, alpha: HUDTheme.barTrackAlpha)
        func drawBarRow(label: String, frac: Float, labelAttrs: [NSAttributedString.Key: Any], fill: NSColor) {
            y -= rowH
            drawHUDLabel(label, at: NSPoint(x: origin.x + padX, y: y + 2), attrs: labelAttrs)
            let barX = origin.x + padX + labelColW
            let trackRect = NSRect(x: barX, y: y + 4, width: barW, height: barH)
            track.setFill()
            NSBezierPath(rect: trackRect).fill()
            let f = CGFloat(max(0, min(1, frac)))
            if f > 0.001 {
                fill.setFill()
                NSBezierPath(rect: NSRect(
                    x: trackRect.minX,
                    y: trackRect.minY,
                    width: trackRect.width * f,
                    height: trackRect.height
                )).fill()
            }
        }

        for pt in sitRep.powerTowers {
            drawBarRow(label: pt.label, frac: pt.frac, labelAttrs: towerAttrs, fill: towerCyan)
        }
        drawBarRow(label: "BASE", frac: sitRep.baseFrac, labelAttrs: stateAttrs, fill: stateColor)

        y -= enemiesH + 2
        drawHUDLabel(
            "ENEMIES  \(sitRep.enemies)",
            at: NSPoint(x: origin.x + padX, y: y + 2),
            attrs: stateAttrs
        )
    }

    private func drawBaseNumberBadge(
        at center: NSPoint,
        color: NSColor,
        index: Int,
        size: CGFloat,
        showDigit: Bool
    ) {
        let half = size * 0.5
        let rect = NSRect(
            x: center.x - half,
            y: center.y - half,
            width: size,
            height: size
        )
        NSColor.black.setFill()
        NSBezierPath(rect: rect).fill()
        color.setStroke()
        let border = NSBezierPath(rect: rect)
        border.lineWidth = 1.2
        border.stroke()
        guard showDigit else { return }
        let digit = "\(index)"
        let fontSize: CGFloat = size >= 11 ? 9 : 8
        let attrs = textAttrs(size: fontSize, color: .white, glow: false)
        let textSize = (digit as NSString).size(withAttributes: attrs)
        drawHUDLabel(
            digit,
            at: NSPoint(x: center.x - textSize.width * 0.5, y: center.y - textSize.height * 0.5 + 0.5),
            attrs: attrs
        )
    }

    /// Top-left HULL / SPRING / CANNON — equal width; heights 3:2:2.
    private func drawStatusBars(origin: NSPoint) {
        let barW = HUDTheme.barWidth
        let hUnit = HUDTheme.barHeight
        let gap: CGFloat = 6
        let labelGap: CGFloat = 8
        let labelAttrs = textAttrs(size: HUDTheme.labelSize, color: HUDTheme.labelWhite)
        let track = NSColor(calibratedWhite: HUDTheme.barTrackWhite, alpha: HUDTheme.barTrackAlpha)

        let rows: [(label: String, frac: CGFloat, color: NSColor, heightUnits: CGFloat)] = [
            ("HULL", CGFloat(max(0, min(1, health / 100))), HUDTheme.hullBar, 3),
            ("SPRING", CGFloat(max(0, min(1, jumpReady))), HUDTheme.springBar, 2),
            ("CANNON", CGFloat(max(0, min(1, 1 - gunHeat))), HUDTheme.cannonBar, 2),
        ]

        var y = origin.y
        for row in rows {
            let barH = hUnit * row.heightUnits
            y -= barH
            let trackRect = NSRect(x: origin.x, y: y, width: barW, height: barH)
            track.setFill()
            NSBezierPath(rect: trackRect).fill()
            if row.frac > 0.001 {
                row.color.setFill()
                NSBezierPath(rect: NSRect(
                    x: trackRect.minX,
                    y: trackRect.minY,
                    width: trackRect.width * row.frac,
                    height: trackRect.height
                )).fill()
            }
            let labelSize = (row.label as NSString).size(withAttributes: labelAttrs)
            let labelY = y + (barH - labelSize.height) * 0.5
            drawHUDLabel(
                row.label,
                at: NSPoint(x: trackRect.maxX + labelGap, y: labelY),
                attrs: labelAttrs
            )
            y -= gap
        }

        if let frac = scrapBuildProgress, let name = scrapBuildLabel, !name.isEmpty {
            let barH = hUnit * 2
            y -= barH
            let trackRect = NSRect(x: origin.x, y: y, width: barW, height: barH)
            track.setFill()
            NSBezierPath(rect: trackRect).fill()
            let fill = CGFloat(max(0, min(1, frac)))
            if fill > 0.001 {
                HUDTheme.buildBar.setFill()
                NSBezierPath(rect: NSRect(
                    x: trackRect.minX,
                    y: trackRect.minY,
                    width: trackRect.width * fill,
                    height: trackRect.height
                )).fill()
            }
            let labelSize = (name as NSString).size(withAttributes: labelAttrs)
            let labelY = y + (barH - labelSize.height) * 0.5
            drawHUDLabel(
                name,
                at: NSPoint(x: trackRect.maxX + labelGap, y: labelY),
                attrs: labelAttrs
            )
            y -= gap
        }

        // Two blank CANNON-sized rows, then Banana Palace HP.
        let rowPitch = hUnit * 2 + gap
        y -= rowPitch * 2
        let hqH = hUnit * 2
        y -= hqH
        let hqTrack = NSRect(x: origin.x, y: y, width: barW, height: hqH)
        track.setFill()
        NSBezierPath(rect: hqTrack).fill()
        let hqFill = CGFloat(max(0, min(1, bananaHQHealthFrac)))
        if hqFill > 0.001 {
            // Syncopated jazz throb — secondary cue, not a panic flash.
            var barColor = HUDTheme.bananaHQBar
            if bananaHQUnderAttack {
                let beat = sin(titleBlinkPhase * 5.5)
                let offbeat = sin(titleBlinkPhase * 9.25)
                let jazz = 0.72 + 0.28 * (0.5 + 0.5 * beat + 0.18 * offbeat)
                barColor = barColor.withAlphaComponent(min(1, jazz))
            }
            barColor.setFill()
            NSBezierPath(rect: NSRect(
                x: hqTrack.minX,
                y: hqTrack.minY,
                width: hqTrack.width * hqFill,
                height: hqTrack.height
            )).fill()
        }
        let hqLabel = "BASE"
        let hqLabelAttrs: [NSAttributedString.Key: Any]
        if bananaHQUnderAttack {
            let pulse = 0.55 + 0.45 * (0.5 + 0.5 * sin(titleBlinkPhase * 5.5))
            hqLabelAttrs = textAttrs(
                size: 11,
                color: HUDTheme.labelWhite.withAlphaComponent(pulse)
            )
        } else {
            hqLabelAttrs = labelAttrs
        }
        let hqLabelSize = (hqLabel as NSString).size(withAttributes: hqLabelAttrs)
        drawHUDLabel(
            hqLabel,
            at: NSPoint(x: hqTrack.maxX + labelGap, y: y + (hqH - hqLabelSize.height) * 0.5),
            attrs: hqLabelAttrs
        )
    }

    /// Steady wing order — teal, tight under the reticle diamond.
    private func drawWingOrderLine(belowReticleY: CGFloat) {
        let text = "WING: \(wingOrder.hudTag)"
        let attrs = textAttrs(size: 13, color: HUDTheme.reticle)
        let size = (text as NSString).size(withAttributes: attrs)
        // Diamond point is 15px below center; baseline sits just under it.
        let y = belowReticleY - 30
        drawHUDLabel(text, at: NSPoint(x: (bounds.width - size.width) * 0.5, y: y), attrs: attrs)
    }

    /// Live wing order card — snug to the text, tucked to the right edge.
    private func drawWingCommandMenu(w: CGFloat) {
        let edge: CGFloat = 8
        let inset: CGFloat = 10
        let lineH: CGFloat = 22
        let headerH: CGFloat = 28
        let footerH: CGFloat = 20
        let markGap: CGFloat = 6
        let rows = CGFloat(GameSession.WingOrder.allCases.count)
        let boxH = headerH + rows * lineH + footerH
        let boxY = edge + 8

        let titleAttrs = textAttrs(size: 13, color: peelText)
        let lineAttrs = textAttrs(size: 12, color: peelText)
        let selectedAttrs = textAttrs(size: 12, color: HUDTheme.labelWhite)
        let markAttrs = textAttrs(size: 9, color: HUDTheme.labelWhite)
        let hintAttrs = textAttrs(size: 9, color: peelTextDim)

        let title = "WING ORDERS"
        let hint = "↑↓  ·  1–5 / RET  ·  V ESC"
        let mark = "▶"
        let titleW = (title as NSString).size(withAttributes: titleAttrs).width
        let hintW = (hint as NSString).size(withAttributes: hintAttrs).width
        let markW = (mark as NSString).size(withAttributes: markAttrs).width
        let lineW = GameSession.WingOrder.allCases.reduce(CGFloat(0)) { widest, order in
            max(widest, (order.menuLine as NSString).size(withAttributes: lineAttrs).width)
        }
        let contentW = max(titleW, hintW, lineW + markGap + markW)
        let boxW = contentW + inset * 2
        let boxX = w - edge - boxW
        let textRight = boxX + boxW - inset

        let panel = NSBezierPath(rect: NSRect(x: boxX, y: boxY, width: boxW, height: boxH))
        NSColor.black.withAlphaComponent(0.72).setFill()
        panel.fill()
        strokeHUDPanel(panel, color: HUDTheme.peelStroke, width: 1.5)

        drawHUDLabel(title, at: NSPoint(x: textRight - titleW, y: boxY + boxH - 20), attrs: titleAttrs)

        var y = boxY + boxH - headerH - 2
        for order in GameSession.WingOrder.allCases {
            let selected = order == wingMenuCursor
            let attrs = selected ? selectedAttrs : lineAttrs
            let rowW = (order.menuLine as NSString).size(withAttributes: attrs).width
            let textX = textRight - rowW
            drawHUDLabel(order.menuLine, at: NSPoint(x: textX, y: y - 14), attrs: attrs)
            if selected {
                drawHUDLabel(
                    mark,
                    at: NSPoint(x: textX - markGap - markW, y: y - 12),
                    attrs: markAttrs
                )
            }
            y -= lineH
        }

        drawHUDLabel(hint, at: NSPoint(x: textRight - hintW, y: boxY + 6), attrs: hintAttrs)
    }

    /// Full-screen command reference — H to open/close (also Esc).
    private func drawHelpOverlay(w: CGFloat, h: CGFloat) {
        drawHalftoneWash(w: w, h: h, washAlpha: 0.78)

        let titleAttrs = textAttrs(size: 22, color: peelText)
        let title = "COMMANDS"
        let titleSize = (title as NSString).size(withAttributes: titleAttrs)
        drawHUDLabel(title, at: NSPoint(x: (w - titleSize.width) * 0.5, y: h - 48), attrs: titleAttrs)

        let sections: [(title: String, rows: [(String, String)])] = [
            ("DRIVE", [
                ("W / S", "Throttle forward and reverse"),
                ("WW", "Double-tap W to sprint"),
                ("A / D", "Crab strafe (D left, A right)"),
                ("MOUSE", "Turn the hull; Y pitches the turret"),
                ("SHIFT", "Jets and boost — watch SPRING fuel"),
            ]),
            ("WEAPONS", [
                ("SPACE / CLICK", "Fire banana guns at the reticle"),
                ("HOLD F", "Charge a peel grenade; release to lob"),
                ("X", "Flip Enemy — convert a nearby fruit tank (charges)"),
                ("HOLD X", "Paint a Banana Nuke (needs tokens)"),
            ]),
            ("SYSTEMS", [
                ("C", "Chase camera ↔ cockpit view"),
                ("E", "Eject, board the tank, or enter a cave"),
                ("B", "Scrap yard — spend scrap to build allies"),
                ("V", "Wing orders (live) — ↑↓ or 1–5, Return to confirm"),
                ("CLICK", "Arm mouse look the first time"),
                ("ESC", "Pause and release the mouse"),
                ("R", "Restart after a win or loss"),
                ("H", "Open or close this help screen"),
            ]),
            ("ON FOOT", [
                ("W / S", "Walk forward and back"),
                ("WW", "Double-tap W to run"),
                ("A / D", "Strafe"),
                ("SHIFT", "Leap"),
                ("MOUSE", "Look around"),
                ("T", "Toggle sniper scope"),
                ("FIRE", "Laser — hit disco orbs on motherships"),
                ("E", "Board the tank or enter a cave"),
            ]),
            ("CAVE", [
                ("E", "Take the prize"),
                ("L", "Leave empty-handed"),
            ]),
            ("SCRAP YARD", [
                ("B", "Open or close the scrap yard"),
                ("ARROWS", "Select a craft (2×3 grid)"),
                ("SPACE", "Confirm summon if you have scrap"),
                ("ESC", "Close the scrap yard"),
            ]),
        ]

        let marginX: CGFloat = 36
        let colGap: CGFloat = 28
        let colW = (w - marginX * 2 - colGap) * 0.5
        let leftX = marginX
        let rightX = marginX + colW + colGap
        let topY = h - 78
        let sectionGap: CGFloat = 14
        let rowH: CGFloat = 15
        let headH: CGFloat = 18

        let headAttrs = textAttrs(size: 12, color: peelText)
        let keyAttrs = textAttrs(size: 10, color: peelText)
        let descAttrs = textAttrs(size: 10, color: peelTextDim, glow: false)

        var leftY = topY
        var rightY = topY
        for (index, section) in sections.enumerated() {
            let useLeft = index % 2 == 0
            var y = useLeft ? leftY : rightY
            let x = useLeft ? leftX : rightX

            drawHUDLabel(section.title, at: NSPoint(x: x, y: y - headH + 4), attrs: headAttrs)
            y -= headH
            for (key, desc) in section.rows {
                let keySize = (key as NSString).size(withAttributes: keyAttrs)
                drawHUDLabel(key, at: NSPoint(x: x, y: y - rowH + 3), attrs: keyAttrs)
                let descX = x + max(96, keySize.width + 10)
                let descMaxW = colW - (descX - x)
                let clipped = truncateToWidth(desc, attrs: descAttrs, maxWidth: descMaxW)
                drawHUDLabel(clipped, at: NSPoint(x: descX, y: y - rowH + 3), attrs: descAttrs)
                y -= rowH
            }
            y -= sectionGap
            if useLeft {
                leftY = y
            } else {
                rightY = y
            }
        }

        drawCenteredPrompt("H  OR  ESC  TO CLOSE", y: 28, color: peelTextDim)
    }

    private func truncateToWidth(
        _ text: String,
        attrs: [NSAttributedString.Key: Any],
        maxWidth: CGFloat
    ) -> String {
        guard maxWidth > 20 else { return text }
        if (text as NSString).size(withAttributes: attrs).width <= maxWidth {
            return text
        }
        var truncated = text
        while truncated.count > 4 {
            truncated.removeLast()
            let candidate = truncated + "…"
            if (candidate as NSString).size(withAttributes: attrs).width <= maxWidth {
                return candidate
            }
        }
        return text
    }

    /// Paused scrap-yard showroom — 2×3 corner holes, selection pip under each craft.
    private func drawBuildMenu(w: CGFloat, h: CGFloat) {
        let cols = buildMenuColumns
        let holes = ScrapYardLayout.holes(viewW: Float(w), viewH: Float(h))

        let outer = NSBezierPath(rect: bounds)
        for hole in holes {
            let rect = NSRect(
                x: CGFloat(hole.x),
                y: CGFloat(hole.y),
                width: CGFloat(hole.w),
                height: CGFloat(hole.h)
            )
            outer.append(NSBezierPath(rect: rect).reversed)
        }
        NSColor.black.setFill()
        outer.fill()

        // Title sits in the open center between the two rows.
        let titleY: CGFloat
        if holes.count >= 4 {
            let topBottom = CGFloat(holes[0].y)
            let bottomTop = CGFloat(holes[3].y + holes[3].h)
            titleY = (topBottom + bottomTop) * 0.5 + 10
        } else {
            titleY = h * 0.55
        }
        drawCenteredPrompt("SCRAP YARD", y: titleY, color: HUDTheme.labelWhite)

        for (i, col) in cols.enumerated() {
            guard i < holes.count else { break }
            let hole = holes[i]
            let selected = i == buildMenuSelectedIndex
            let cx = CGFloat(hole.centerX)
            let cardY = CGFloat(hole.y)

            // Pip sits just under the hole; name / cost stay lower so they don't collide.
            let dotR: CGFloat = selected ? 7 : 5.5
            let holeBottom = CGFloat(hole.y)
            let dotY = holeBottom + 10
            let dot = NSBezierPath(ovalIn: NSRect(
                x: cx - dotR,
                y: dotY - dotR,
                width: dotR * 2,
                height: dotR * 2
            ))
            if selected {
                HUDTheme.peelStroke.setFill()
                dot.fill()
            } else {
                peelTextDim.withAlphaComponent(0.7).setStroke()
                dot.lineWidth = 1.5
                dot.stroke()
            }

            let nameAttrs = textAttrs(
                size: selected ? 16 : 13,
                color: selected ? HUDTheme.labelWhite : peelTextDim
            )
            let name = truncateToWidth(col.name, attrs: nameAttrs, maxWidth: CGFloat(hole.w) - 8)
            let nameSize = (name as NSString).size(withAttributes: nameAttrs)
            drawHUDLabel(
                name,
                at: NSPoint(x: cx - nameSize.width * 0.5, y: holeBottom - 20),
                attrs: nameAttrs
            )
            let meta: String
            let metaColor: NSColor
            let metaPoint: CGFloat
            if let lockLine = col.lockLine {
                meta = lockLine
                metaColor = foe
                metaPoint = 10
            } else {
                meta = "\(col.cost) SCRAP  ·  \(col.seconds)s"
                metaColor = selected ? HUDTheme.peelText : peelTextDim
                metaPoint = 12
            }
            let metaAttrs = textAttrs(size: metaPoint, color: metaColor)
            let metaClipped = truncateToWidth(meta, attrs: metaAttrs, maxWidth: CGFloat(hole.w) - 8)
            let metaSize = (metaClipped as NSString).size(withAttributes: metaAttrs)
            drawHUDLabel(
                metaClipped,
                at: NSPoint(x: cx - metaSize.width * 0.5, y: holeBottom - 36),
                attrs: metaAttrs
            )
        }

        let scrapY = titleY - 36
        drawCenteredPrompt("YOU HAVE  \(buildMenuScrap) SCRAP", y: scrapY, color: HUDTheme.labelWhite)

        if let flash = buildMenuFlash, !flash.isEmpty {
            drawCenteredPrompt(flash, y: scrapY - 28, color: foe)
        } else {
            drawCenteredPrompt("USE ARROWS TO SELECT. PRESS SPACE TO BUY. B TO CANCEL", y: scrapY - 28, color: peelTextDim)
        }
    }

    /// Top-right — LIVES, ENEMY BASES, SCRAP; UNITS sits 4 lines under SCRAP.
    private func drawRightStack(w: CGFloat, h: CGFloat) {
        let pad: CGFloat = 18
        let lineH: CGFloat = 18
        let white = textAttrs(size: HUDTheme.labelSize, color: HUDTheme.labelWhite)
        // Healthy wing = seaglass; thin wing = dusty orange.
        let seaglass = NSColor(calibratedRed: 0.45, green: 0.78, blue: 0.72, alpha: 1)
        let dustyOrange = NSColor(calibratedRed: 0.82, green: 0.52, blue: 0.28, alpha: 1)
        let unitsColor = allyUnitCount > 6 ? seaglass : dustyOrange
        let unitsAttrs = textAttrs(size: HUDTheme.labelSize, color: unitsColor)

        var livesLine = "LIVES "
        for i in 0..<max(0, livesMax) {
            livesLine += i < livesRemaining ? "●" : "○"
            if i + 1 < livesMax { livesLine += " " }
        }

        let lines = [
            livesLine,
            "ENEMY BASES  \(recyclersAlive)/\(recyclersTotal)",
            "SCRAP  \(score)",
        ]

        var y = h - pad - 16
        for text in lines {
            let size = (text as NSString).size(withAttributes: white)
            drawHUDLabel(text, at: NSPoint(x: w - pad - size.width, y: y), attrs: white)
            y -= lineH
        }

        // Four line-heights below SCRAP (SCRAP already stepped one line).
        y -= lineH * 3
        let unitsLine = "UNITS  \(allyUnitCount)"
        let unitsSize = (unitsLine as NSString).size(withAttributes: unitsAttrs)
        drawHUDLabel(
            unitsLine,
            at: NSPoint(x: w - pad - unitsSize.width, y: y),
            attrs: unitsAttrs
        )
    }

    /// Center-right — PEEL / FLIP ENEMY / BIG BANANA.
    private func drawWeaponStack(w: CGFloat, h: CGFloat) {
        let pad: CGFloat = 18
        let lineH: CGFloat = 18
        let lines: [(String, [NSAttributedString.Key: Any])] = [
            ("PEEL (F)  \(grenadeAmmo)", textAttrs(size: HUDTheme.labelSize, color: HUDTheme.flesh)),
            ("FLIP ENEMY (X)  \(zombieCharges)", textAttrs(size: HUDTheme.labelSize, color: HUDTheme.zombieText)),
            ("BIG BANANA (HOLD X)  \(airstrikeTokens)", textAttrs(size: HUDTheme.labelSize, color: HUDTheme.bigBananaText)),
        ]

        // Vertically centered on the right edge.
        var y = h * 0.5 + lineH
        for (text, attrs) in lines {
            let size = (text as NSString).size(withAttributes: attrs)
            drawHUDLabel(text, at: NSPoint(x: w - pad - size.width, y: y), attrs: attrs)
            y -= lineH
        }
    }

    private func fillHUDPanel(_ path: NSBezierPath) {
        path.fill(with: metal)
    }

    private func strokeHUDPanel(_ path: NSBezierPath, color: NSColor = HUDTheme.peelStroke, width: CGFloat? = nil) {
        guard HUDTheme.drawBoxBorders else { return }
        let w = width ?? chromeBorder
        withPeelGlow {
            path.stroke(with: color, width: w)
        }
    }

    private var radarRing: NSColor { HUDTheme.fleshStroke }
    private var radarRingDim: NSColor { HUDTheme.flesh.withAlphaComponent(0.55) }

    private func drawInteractionPrompt(
        w: CGFloat,
        h: CGFloat,
        belowReticleY: CGFloat? = nil,
        extraDrop: CGFloat = 0
    ) {
        guard let interactionPrompt, !interactionPrompt.isEmpty else { return }
        let reticleY = belowReticleY ?? (h * 0.50)
        drawStatusPrompt(interactionPrompt, belowReticleY: reticleY, extraDrop: extraDrop)
    }

    private func drawPillStatus() {
        guard let pillStatusLine, let pt = pillStatusScreenPoint else { return }
        let attrs = textAttrs(size: 16, color: HUDTheme.labelWhite)
        let size = (pillStatusLine as NSString).size(withAttributes: attrs)
        drawHUDLabel(pillStatusLine, at: NSPoint(x: pt.x - size.width * 0.5, y: pt.y), attrs: attrs)
    }

    /// Flat Zelda shop: solid black with a plain rectangular peek for the 3D prize.
    private func drawCaveShop(w: CGFloat, h: CGFloat) {
        let floating3D = !cavePrizeLooted
            && (cavePrizeKind.map { CaveBuilder.usesFloatingShopPrize($0) } ?? false)
        // Shop window — wide enough that the Meshy hulls aren't cropped to a slit.
        let holeW: CGFloat = 420
        let holeH: CGFloat = 320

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
            case .zombiePack: "FLIP ENEMY PACK"
            case .lemon: "CITRUS SKY CRUISER"
            case .nukeToken: "BIG SHOT"
            case .peelPack: "PEEL PACK"
            case .raspberryBrigade: "RASPBERRY BRIGADE"
            }
        } ?? "CAVE")
        drawCenteredPrompt(title, y: h * 0.72, color: HUDTheme.labelWhite)

        if !cavePrizeLooted, let kind = cavePrizeKind, !CaveBuilder.usesFloatingShopPrize(kind) {
            drawCavePrizeIcon(kind, center: NSPoint(x: w * 0.5, y: h * 0.48), size: 300)
        }

        let prompt = interactionPrompt ?? (cavePrizeLooted ? "LEAVE (L)" : "TAKE (E)  ·  LEAVE (L)")
        drawCenteredPrompt(prompt, y: h * 0.18)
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
            peel.setFill()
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
        case .peelPack:
            // Floating shop prize usually covers this; keep a flat fallback pile.
            peel.setFill()
            for i in 0..<3 {
                let ox = center.x + CGFloat(i - 1) * size * 0.22
                let oy = center.y + CGFloat(i % 2) * size * 0.08
                NSBezierPath(ovalIn: NSRect(x: ox - size * 0.12, y: oy - size * 0.2, width: size * 0.24, height: size * 0.4)).fill()
            }
        case .raspberryBrigade:
            let berry = NSColor(calibratedRed: 0.78, green: 0.12, blue: 0.42, alpha: 1)
            let jam = NSColor(calibratedRed: 0.55, green: 0.1, blue: 0.75, alpha: 1)
            jam.setFill()
            let s = size * 0.38
            for i in 0..<3 {
                let ox = center.x + CGFloat(i - 1) * s * 0.55
                let oy = center.y + CGFloat((i % 2) - 0) * s * 0.12
                berry.setFill()
                NSBezierPath(ovalIn: NSRect(x: ox - s * 0.45, y: oy - s * 0.5, width: s * 0.9, height: s * 1.05)).fill()
            }
        }
    }

    /// Flat citrus sky-cruiser silhouette for cave HUD (Meshy hull is the in-world prize).
    private func drawLemonScoutPrize(center: NSPoint, size: CGFloat) {
        let rind = NSColor(calibratedRed: 1.0, green: 0.88, blue: 0.18, alpha: 1)
        let rindDeep = NSColor(calibratedRed: 0.88, green: 0.68, blue: 0.08, alpha: 1)
        let canopy = NSColor(calibratedRed: 0.55, green: 0.82, blue: 0.95, alpha: 0.85)
        let fin = NSColor(calibratedRed: 0.95, green: 0.55, blue: 0.12, alpha: 1)

        let s = size * 0.5
        let bodyW = s * 1.55
        let bodyH = s * 0.48
        let bodyY = center.y + s * 0.04

        // Wing fins.
        fin.setFill()
        let wing = NSBezierPath()
        wing.move(to: NSPoint(x: center.x - s * 0.15, y: bodyY))
        wing.line(to: NSPoint(x: center.x - s * 0.55, y: bodyY - s * 0.42))
        wing.line(to: NSPoint(x: center.x + s * 0.05, y: bodyY - s * 0.12))
        wing.close()
        wing.fill()
        let wing2 = NSBezierPath()
        wing2.move(to: NSPoint(x: center.x - s * 0.15, y: bodyY))
        wing2.line(to: NSPoint(x: center.x - s * 0.55, y: bodyY + s * 0.42))
        wing2.line(to: NSPoint(x: center.x + s * 0.05, y: bodyY + s * 0.12))
        wing2.close()
        wing2.fill()

        // Sleek hull — nose to the right.
        rind.setFill()
        NSBezierPath(ovalIn: NSRect(
            x: center.x - bodyW * 0.5,
            y: bodyY - bodyH * 0.5,
            width: bodyW,
            height: bodyH
        )).fill()

        rindDeep.setFill()
        NSBezierPath(ovalIn: NSRect(
            x: center.x + bodyW * 0.28,
            y: bodyY - bodyH * 0.28,
            width: bodyW * 0.28,
            height: bodyH * 0.56
        )).fill()

        // Cockpit glass.
        canopy.setFill()
        NSBezierPath(ovalIn: NSRect(
            x: center.x + s * 0.05,
            y: bodyY - s * 0.08,
            width: s * 0.28,
            height: s * 0.16
        )).fill()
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
        let ha = textAttrs(size: HUDTheme.labelSize, color: ink)
        let hs = (hint as NSString).size(withAttributes: ha)
        drawHUDLabel(hint, at: NSPoint(x: cx - hs.width * 0.5, y: cy - r * 0.78), attrs: ha)
    }

    private func drawSniperAmmo(w: CGFloat, h: CGFloat) {
        let label = "LASER  \(sniperAmmo)/\(sniperAmmoMax)"
        let armed = sniperAmmo > 0
        let color = armed ? HUDTheme.labelWhite : foe
        let attrs = textAttrs(size: HUDTheme.labelSize, color: color)
        let size = (label as NSString).size(withAttributes: attrs)
        drawHUDLabel(label, at: NSPoint(x: w - size.width - 28, y: h * 0.42), attrs: attrs)
    }

    private func drawRadar(cx: CGFloat, cy: CGFloat) {
        let r = Self.radarRadius
        let oval = NSRect(x: cx - r, y: cy - r, width: r * 2, height: r * 2)
        NSColor(calibratedRed: 0.05, green: 0.06, blue: 0.04, alpha: HUDTheme.radarDiscAlpha).setFill()
        NSBezierPath(ovalIn: oval).fill()
        radarRing.setStroke()
        let ring = NSBezierPath(ovalIn: oval)
        ring.lineWidth = 1.2
        ring.stroke()
        radarRingDim.setStroke()
        NSBezierPath(ovalIn: oval.insetBy(dx: r * 0.38, dy: r * 0.38)).stroke()

        let grid = NSBezierPath()
        grid.lineWidth = 0.5
        grid.move(to: NSPoint(x: cx - r, y: cy))
        grid.line(to: NSPoint(x: cx + r, y: cy))
        grid.move(to: NSPoint(x: cx, y: cy - r))
        grid.line(to: NSPoint(x: cx, y: cy + r))
        HUDTheme.flesh.withAlphaComponent(0.35).setStroke()
        grid.stroke()
        radarRing.setStroke()

        let needle = NSBezierPath()
        needle.lineWidth = 1.1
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
                cx - CGFloat(right / range) * (r - 12),
                cy + CGFloat(fwd / range) * (r - 12)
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
                    diamond.move(to: NSPoint(x: px, y: py + 4.5))
                    diamond.line(to: NSPoint(x: px + 3.5, y: py))
                    diamond.line(to: NSPoint(x: px, y: py - 4.5))
                    diamond.line(to: NSPoint(x: px - 3.5, y: py))
                    diamond.close()
                    diamond.fill()
                }
            case .tower:
                if dist < r - 8 {
                    NSBezierPath(rect: NSRect(x: px - 1, y: py - 2.5, width: 2, height: 5)).fill()
                }
            case .tank:
                if dist < r - 8 {
                    NSBezierPath(rect: NSRect(x: px - 1.5, y: py - 1.5, width: 3, height: 3)).fill()
                }
            case .cave:
                let purple = NSColor(calibratedRed: 0.72, green: 0.38, blue: 1.0, alpha: 1)
                purple.setFill()
                if dist < r - 8 {
                    NSBezierPath(ovalIn: NSRect(x: px - 2.5, y: py - 2.5, width: 5, height: 5)).fill()
                }
            }
        }

        // Home base — yellow dot (rim-clamped when far).
        if let home = homeRadarMark {
            let (px, py) = local(home.x, home.z)
            let yellow = NSColor(calibratedRed: 1.0, green: 0.88, blue: 0.15, alpha: 1)
            yellow.setFill()
            NSBezierPath(ovalIn: NSRect(x: px - 3.5, y: py - 3.5, width: 7, height: 7)).fill()
        }

        // Enemy bases — black squares, theme border, white campaign digit.
        for mark in baseRadarMarks {
            let (px, py) = local(mark.x, mark.z)
            drawBaseNumberBadge(
                at: NSPoint(x: px, y: py),
                color: mark.color,
                index: mark.campaignIndex,
                size: 11,
                showDigit: true
            )
        }

        HUDTheme.flesh.setFill()
        let tri = NSBezierPath()
        tri.move(to: NSPoint(x: cx, y: cy + 5.5))
        tri.line(to: NSPoint(x: cx - 4, y: cy - 4))
        tri.line(to: NSPoint(x: cx + 4, y: cy - 4))
        tri.close()
        tri.fill()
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
