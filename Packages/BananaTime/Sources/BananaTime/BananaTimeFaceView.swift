import AppKit
import ClassicUI
import CoreText

/// Braun-inspired analog face + charcoal/red Digital-7 LED mode.
final class BananaTimeFaceView: NSView {
    var digitalMode = false {
        didSet { needsDisplay = true }
    }

    var timeZone: TimeZone = .current {
        didSet { needsDisplay = true }
    }

    /// Bottom control-bar chrome; analog dial sits above it. Digital digits ignore this and center in the full window.
    var bottomChromeHeight: CGFloat = 0 {
        didSet { needsDisplay = true }
    }

    var ledColor: NSColor = BananaTimeColors.default.color {
        didSet { needsDisplay = true }
    }

    /// Double-click on the digital face. Argument is the click in screen coordinates.
    var onRequestColorMenu: ((NSPoint) -> Void)?

    private var displayLink: CVDisplayLink?
    private var tickTimer: Timer?
    var now = Date()
    var colonVisible = true

    private let dialWhite = NSColor(calibratedWhite: 0.98, alpha: 1)
    private let dialOutline = NSColor.black
    private let handBlack = NSColor(calibratedWhite: 0.08, alpha: 1)
    private let secondYellow = NSColor(calibratedRed: 0.91, green: 0.72, blue: 0, alpha: 1)
    private let greenPip = NSColor(calibratedRed: 0.2, green: 0.75, blue: 0.25, alpha: 1)
    private let ledBlack = NSColor.black

    override var isFlipped: Bool { true }
    override var isOpaque: Bool { true }

    deinit {
        stopAnimating()
    }

    func startAnimating() {
        stopAnimating()
        tickTimer = Timer.scheduledTimer(withTimeInterval: 0.5, repeats: true) { [weak self] _ in
            self?.tick()
        }
        if let timer = tickTimer {
            RunLoop.main.add(timer, forMode: .common)
        }
        startDisplayLink()
        tick()
    }

    func stopAnimating() {
        tickTimer?.invalidate()
        tickTimer = nil
        stopDisplayLink()
    }

    private func tick() {
        now = Date()
        if digitalMode {
            colonVisible.toggle()
        }
        needsDisplay = true
    }

    private func startDisplayLink() {
        var link: CVDisplayLink?
        CVDisplayLinkCreateWithActiveCGDisplays(&link)
        guard let link else { return }
        displayLink = link
        let callback: CVDisplayLinkOutputCallback = { _, _, _, _, _, context in
            guard let context else { return kCVReturnSuccess }
            let view = Unmanaged<BananaTimeFaceView>.fromOpaque(context).takeUnretainedValue()
            DispatchQueue.main.async {
                if !view.digitalMode {
                    view.now = Date()
                    view.needsDisplay = true
                }
            }
            return kCVReturnSuccess
        }
        let context = Unmanaged.passUnretained(self).toOpaque()
        CVDisplayLinkSetOutputCallback(link, callback, context)
        CVDisplayLinkStart(link)
    }

    private func stopDisplayLink() {
        if let displayLink {
            CVDisplayLinkStop(displayLink)
        }
        displayLink = nil
    }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        if window != nil {
            startAnimating()
        } else {
            stopAnimating()
        }
    }

    override func mouseDown(with event: NSEvent) {
        guard digitalMode, event.clickCount == 2, let window else { return }
        let screen = window.convertToScreen(NSRect(origin: event.locationInWindow, size: .zero)).origin
        onRequestColorMenu?(screen)
    }

    override func draw(_ dirtyRect: NSRect) {
        if digitalMode {
            drawDigital(in: bounds)
        } else {
            drawAnalog(in: bounds)
        }
    }

    // MARK: - Analog

    private func drawAnalog(in rect: NSRect) {
        ClassicColors.standard.windowBackground.setFill()
        rect.fill()

        // Keep the dial in the area above the bottom controls.
        let usable = NSRect(
            x: rect.minX,
            y: rect.minY,
            width: rect.width,
            height: max(1, rect.height - bottomChromeHeight)
        )
        let inset: CGFloat = 6
        let side = min(usable.width, usable.height) - inset * 2
        let dial = NSRect(
            x: usable.midX - side / 2,
            y: usable.midY - side / 2,
            width: side,
            height: side
        ).integral
        let center = CGPoint(x: dial.midX, y: dial.midY)
        let radius = dial.width / 2

        // Outer rim
        let rim = NSBezierPath(ovalIn: dial)
        dialWhite.setFill()
        rim.fill()
        dialOutline.setStroke()
        rim.lineWidth = 1
        rim.stroke()

        // Inner face slightly recessed
        let faceInset: CGFloat = max(4, radius * 0.06)
        let faceRect = dial.insetBy(dx: faceInset, dy: faceInset)
        let face = NSBezierPath(ovalIn: faceRect)
        NSColor.white.setFill()
        face.fill()

        let cal = calendarComponents()
        let hour = CGFloat(cal.hour % 12)
        let minute = CGFloat(cal.minute)
        let second = CGFloat(cal.second) + CGFloat(cal.nanosecond) / 1_000_000_000

        drawTicks(center: center, radius: faceRect.width / 2)
        drawNumerals(center: center, radius: faceRect.width / 2)
        drawGreenPip(center: center, radius: faceRect.width / 2)

        let hourAngle = ((hour + minute / 60) / 12) * .pi * 2 - .pi / 2
        let minuteAngle = ((minute + second / 60) / 60) * .pi * 2 - .pi / 2
        let secondAngle = (second / 60) * .pi * 2 - .pi / 2

        let r = faceRect.width / 2
        drawHand(
            center: center,
            angle: hourAngle,
            length: r * 0.52,
            width: max(3.5, r * 0.055),
            color: handBlack,
            antialias: true
        )
        drawHand(
            center: center,
            angle: minuteAngle,
            length: r * 0.72,
            width: max(2.8, r * 0.04),
            color: handBlack,
            antialias: true
        )
        drawHand(
            center: center,
            angle: secondAngle,
            length: r * 0.82,
            width: max(1.2, r * 0.016),
            color: secondYellow,
            antialias: true,
            overhang: r * 0.12
        )

        let hubR = max(3.5, r * 0.055)
        let hub = NSBezierPath(ovalIn: NSRect(
            x: center.x - hubR,
            y: center.y - hubR,
            width: hubR * 2,
            height: hubR * 2
        ))
        secondYellow.setFill()
        hub.fill()
    }

    private func drawTicks(center: CGPoint, radius: CGFloat) {
        for i in 0..<60 {
            let angle = CGFloat(i) / 60 * .pi * 2 - .pi / 2
            let isHour = i % 5 == 0
            let outer = radius * 0.96
            let inner = radius * (isHour ? 0.86 : 0.92)
            let path = NSBezierPath()
            path.move(to: point(center: center, angle: angle, radius: inner))
            path.line(to: point(center: center, angle: angle, radius: outer))
            path.lineWidth = isHour ? 2 : 1
            path.lineCapStyle = .butt
            dialOutline.setStroke()
            path.stroke()
        }
    }

    private func drawNumerals(center: CGPoint, radius: CGFloat) {
        let fontSize = max(10, radius * 0.16)
        let font = ClassicTypography.charcoal(ofSize: fontSize)
        let attrs: [NSAttributedString.Key: Any] = [
            .font: font,
            .foregroundColor: dialOutline,
        ]
        for n in 1...12 {
            let angle = CGFloat(n) / 12 * .pi * 2 - .pi / 2
            let text = "\(n)"
            let size = text.size(withAttributes: attrs)
            let p = point(center: center, angle: angle, radius: radius * 0.72)
            let origin = NSPoint(
                x: (p.x - size.width / 2).rounded(.toNearestOrAwayFromZero),
                y: (p.y - size.height / 2).rounded(.toNearestOrAwayFromZero)
            )
            ClassicDrawing.drawPixelString(text, at: origin, attributes: attrs, in: self)
        }
    }

    private func drawGreenPip(center: CGPoint, radius: CGFloat) {
        // 6 o'clock: +π/2 with y-down flipped coordinates.
        let p = point(center: center, angle: .pi / 2, radius: radius * 0.55)
        let w: CGFloat = max(3, radius * 0.04)
        let h: CGFloat = max(5, radius * 0.07)
        let pip = NSRect(x: p.x - w / 2, y: p.y - h / 2, width: w, height: h)
        greenPip.setFill()
        NSBezierPath(roundedRect: pip, xRadius: 1, yRadius: 1).fill()
    }

    private func drawHand(
        center: CGPoint,
        angle: CGFloat,
        length: CGFloat,
        width: CGFloat,
        color: NSColor,
        antialias: Bool,
        overhang: CGFloat = 0
    ) {
        let tip = point(center: center, angle: angle, radius: length)
        let tail = point(center: center, angle: angle + .pi, radius: overhang)
        let path = NSBezierPath()
        path.move(to: tail)
        path.line(to: tip)
        path.lineWidth = width
        path.lineCapStyle = .round
        color.setStroke()
        if antialias {
            path.stroke()
        } else {
            ClassicDrawing.withCrispText { path.stroke() }
        }
    }

    private func point(center: CGPoint, angle: CGFloat, radius: CGFloat) -> CGPoint {
        CGPoint(
            x: center.x + cos(angle) * radius,
            y: center.y + sin(angle) * radius
        )
    }

    // MARK: - Digital

    private func drawDigital(in rect: NSRect) {
        ledBlack.setFill()
        rect.fill()

        let cal = calendarComponents()
        var hour12 = cal.hour % 12
        if hour12 == 0 { hour12 = 12 }
        let ampm = cal.hour < 12 ? "AM" : "PM"
        let hourText = "\(hour12)"
        let minuteText = String(format: "%02d", cal.minute)

        let fontSize = min(rect.width, rect.height) * BananaTimeTypeTuning.ledFontScale
        let font = BananaTimeFonts.digital7(ofSize: fontSize)
        let ampmFont = BananaTimeFonts.digital7(ofSize: max(10, fontSize * 0.28))

        // Widest digit advance keeps minute changes from nudging the layout.
        let digitWidth = advanceOfWidestDigit(font: font)
        let colonSlot = advance(":", font: font)
        let hourField = digitWidth * CGFloat(hourText.count)
        let minuteField = digitWidth * CGFloat(minuteText.count)
        let blockWidth = hourField + colonSlot + minuteField

        // Vertical: center the digit ink + AM/PM ink as one stack.
        let digitInk = inkBounds("8", font: font)
        let ampmInk = inkBounds(ampm, font: ampmFont)
        let ampmGap = fontSize * 0.12
        let stackHeight = digitInk.height + ampmGap + ampmInk.height
        let verticalOffset = min(rect.width, rect.height) * BananaTimeTypeTuning.ledVerticalOffsetScale
        let digitInkTop = rect.midY - stackHeight / 2 + verticalOffset
        let ampmInkTop = digitInkTop + digitInk.height + ampmGap

        let timeY = drawOriginY(forInkTop: digitInkTop, string: "8", font: font)
        let ampmY = drawOriginY(forInkTop: ampmInkTop, string: ampm, font: ampmFont)

        // Horizontal: lay out the block, then shift so the drawn ink is centered.
        var hourX = rect.midX - blockWidth / 2 + (hourField - advance(hourText, font: font))
        var colonX = rect.midX - blockWidth / 2 + hourField
        var minuteX = rect.midX - blockWidth / 2 + hourField + colonSlot

        let inkLeft = hourX + inkBounds(hourText, font: font).minX
        let inkRight = minuteX + inkBounds(minuteText, font: font).maxX
        let shift = rect.midX - (inkLeft + inkRight) / 2
        hourX = (hourX + shift).rounded(.toNearestOrAwayFromZero)
        colonX = (colonX + shift).rounded(.toNearestOrAwayFromZero)
        minuteX = (minuteX + shift).rounded(.toNearestOrAwayFromZero)

        drawLEDString(hourText, at: NSPoint(x: hourX, y: timeY), font: font)
        if colonVisible {
            let colonDrawX = colonX + (colonSlot - advance(":", font: font)) / 2
            drawLEDString(":", at: NSPoint(x: colonDrawX.rounded(.toNearestOrAwayFromZero), y: timeY), font: font)
        }
        drawLEDString(minuteText, at: NSPoint(x: minuteX, y: timeY), font: font)

        let ampmInkCenterX = ampmInk.midX
        let ampmX = (rect.midX - ampmInkCenterX).rounded(.toNearestOrAwayFromZero)
        drawLEDString(ampm, at: NSPoint(x: ampmX, y: ampmY), font: ampmFont)
    }

    private func advance(_ string: String, font: NSFont) -> CGFloat {
        (string as NSString).size(withAttributes: [.font: font]).width
    }

    private func advanceOfWidestDigit(font: NSFont) -> CGFloat {
        (0...9).reduce(0) { max($0, advance("\($1)", font: font)) }
    }

    /// Glyph ink box relative to the text origin, y-up from the baseline.
    private func inkBounds(_ string: String, font: NSFont) -> CGRect {
        let attributed = NSAttributedString(string: string, attributes: [.font: font])
        let line = CTLineCreateWithAttributedString(attributed)
        return CTLineGetImageBounds(line, nil)
    }

    /// Draw origin (flipped, top-left) that lands the glyph ink top on `top`.
    private func drawOriginY(forInkTop top: CGFloat, string: String, font: NSFont) -> CGFloat {
        let lineHeight = (string as NSString).size(withAttributes: [.font: font]).height
        let baselineFromTop = lineHeight + font.descender
        return (top - baselineFromTop + inkBounds(string, font: font).maxY)
            .rounded(.toNearestOrAwayFromZero)
    }

    private func drawLEDString(_ string: String, at origin: NSPoint, font: NSFont) {
        guard let ctx = NSGraphicsContext.current?.cgContext else { return }
        let glow = BananaTimeTypeTuning.ledGlowRadius
        let glowAlpha = BananaTimeTypeTuning.ledGlowOpacity

        if glow > 0, glowAlpha > 0 {
            let glowAttrs: [NSAttributedString.Key: Any] = [
                .font: font,
                .foregroundColor: ledColor.withAlphaComponent(min(1, glowAlpha + 0.15)),
            ]
            ctx.saveGState()
            ctx.setShadow(
                offset: .zero,
                blur: glow * 1.6,
                color: ledColor.withAlphaComponent(glowAlpha * 0.4).cgColor
            )
            (string as NSString).draw(at: origin, withAttributes: glowAttrs)
            ctx.restoreGState()

            ctx.saveGState()
            ctx.setShadow(
                offset: .zero,
                blur: glow,
                color: ledColor.withAlphaComponent(glowAlpha).cgColor
            )
            (string as NSString).draw(at: origin, withAttributes: glowAttrs)
            ctx.restoreGState()
        }

        let sharp: [NSAttributedString.Key: Any] = [
            .font: font,
            .foregroundColor: ledColor,
        ]
        ClassicDrawing.withCrispText {
            (string as NSString).draw(at: origin, withAttributes: sharp)
        }
    }

    private struct ClockParts {
        var hour: Int
        var minute: Int
        var second: Int
        var nanosecond: Int
    }

    private func calendarComponents() -> ClockParts {
        var calendar = Calendar.current
        calendar.timeZone = timeZone
        let c = calendar.dateComponents([.hour, .minute, .second, .nanosecond], from: now)
        return ClockParts(
            hour: c.hour ?? 0,
            minute: c.minute ?? 0,
            second: c.second ?? 0,
            nanosecond: c.nanosecond ?? 0
        )
    }
}
