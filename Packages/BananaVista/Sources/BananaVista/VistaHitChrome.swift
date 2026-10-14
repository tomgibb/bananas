import AppKit
import ClassicUI

/// Image-backed hit target. Draws a labeled placeholder until art lands in Resources/BryceArt.
final class VistaArtHit: NSView {
    var artName: String?
    var fallbackArtName: String?
    var caption: String = ""
    var onClick: (() -> Void)?
    var onDrag: ((CGFloat, CGFloat) -> Void)?
    var onEnd: (() -> Void)?

    private var lastPoint: NSPoint?
    private var didDrag = false
    private let fixedSize: NSSize

    init(size: NSSize, art: String? = nil, fallback: String? = nil, caption: String = "") {
        self.fixedSize = size
        self.artName = art
        self.fallbackArtName = fallback
        self.caption = caption
        super.init(frame: .zero)
        wantsLayer = false
        toolTip = caption.isEmpty ? nil : caption
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override var intrinsicContentSize: NSSize { fixedSize }
    override var isOpaque: Bool { false }

    override func draw(_ dirtyRect: NSRect) {
        let rect = bounds.insetBy(dx: 1, dy: 1)
        let image: NSImage? = {
            if let name = artName, let preferred = fallbackArtName {
                return VistaArt.image(preferred: name, fallback: preferred)
            }
            if let name = artName { return VistaArt.image(name) }
            return fallbackArtName.flatMap { VistaArt.image($0) }
        }()
        if let image {
            image.draw(in: rect, from: .zero, operation: .sourceOver, fraction: 1)
            return
        }

        let colors = ClassicColors.standard
        NSColor(calibratedWhite: 0.72, alpha: 1).setFill()
        let path = NSBezierPath(roundedRect: rect, xRadius: 4, yRadius: 4)
        path.fill()
        colors.windowBorder.setStroke()
        path.lineWidth = 1
        path.stroke()

        if !caption.isEmpty {
            let attrs: [NSAttributedString.Key: Any] = [
                .font: ClassicTypography.chicago(ofSize: 9),
                .foregroundColor: colors.bodyText,
            ]
            let title = caption as NSString
            let size = title.size(withAttributes: attrs)
            title.draw(
                at: NSPoint(x: bounds.midX - size.width * 0.5, y: bounds.midY - size.height * 0.5),
                withAttributes: attrs
            )
        }
    }

    override func mouseDown(with event: NSEvent) {
        lastPoint = convert(event.locationInWindow, from: nil)
        didDrag = false
        onClick?()
    }

    override func mouseDragged(with event: NSEvent) {
        let point = convert(event.locationInWindow, from: nil)
        guard let last = lastPoint else {
            lastPoint = point
            return
        }
        let dx = point.x - last.x
        let dy = point.y - last.y
        if abs(dx) + abs(dy) > 0.5 { didDrag = true }
        onDrag?(dx, dy)
        lastPoint = point
    }

    override func mouseUp(with event: NSEvent) {
        lastPoint = nil
        onEnd?()
        didDrag = false
    }
}

/// Four-arrow Bryce D-pad. Drag or click a quadrant.
final class VistaArrowPad: NSView {
    var artName: String?
    var fallbackArtName: String = "pad"
    var caption: String = ""
    /// Continuous drag deltas (view points). Click steps fire on mouseUp if no drag.
    var onNudge: ((CGFloat, CGFloat) -> Void)?
    var onEnd: (() -> Void)?

    private var lastPoint: NSPoint?
    private var didDrag = false
    private var clickStep: (CGFloat, CGFloat)?

    override var intrinsicContentSize: NSSize { NSSize(width: 72, height: 88) }
    override var isOpaque: Bool { false }

    override func draw(_ dirtyRect: NSRect) {
        let ball = NSRect(x: 6, y: 16, width: 60, height: 60)
        if let image = (artName.flatMap { VistaArt.image(preferred: $0, fallback: fallbackArtName) })
            ?? VistaArt.image(fallbackArtName)
        {
            image.draw(in: ball, from: .zero, operation: .sourceOver, fraction: 1)
        } else {
            drawPlaceholderPad(in: ball)
        }

        if !caption.isEmpty {
            let attrs: [NSAttributedString.Key: Any] = [
                .font: ClassicTypography.chicago(ofSize: 10),
                .foregroundColor: ClassicColors.standard.bodyText,
            ]
            let title = caption as NSString
            let size = title.size(withAttributes: attrs)
            title.draw(at: NSPoint(x: bounds.midX - size.width * 0.5, y: 1), withAttributes: attrs)
        }
    }

    private func drawPlaceholderPad(in ball: NSRect) {
        NSColor(calibratedWhite: 0, alpha: 0.3).setFill()
        NSBezierPath(ovalIn: ball.offsetBy(dx: 1, dy: -2)).fill()

        let ring = NSGradient(colors: [
            NSColor(calibratedWhite: 0.9, alpha: 1),
            NSColor(calibratedWhite: 0.45, alpha: 1),
        ])
        ring?.draw(in: NSBezierPath(ovalIn: ball), angle: -70)

        let core = ball.insetBy(dx: 18, dy: 18)
        NSColor(calibratedRed: 0.25, green: 0.55, blue: 0.95, alpha: 1).setFill()
        NSBezierPath(ovalIn: core).fill()
        NSColor(calibratedWhite: 1, alpha: 0.45).setFill()
        NSBezierPath(ovalIn: core.insetBy(dx: 4, dy: 10).offsetBy(dx: -2, dy: 6)).fill()

        ClassicColors.standard.windowBorder.setStroke()
        let rim = NSBezierPath(ovalIn: ball.insetBy(dx: 0.5, dy: 0.5))
        rim.lineWidth = 1
        rim.stroke()

        let arrow = NSColor(calibratedWhite: 0.35, alpha: 0.85)
        arrow.setFill()
        drawArrow(center: NSPoint(x: ball.midX, y: ball.maxY - 10), pointing: .up)
        drawArrow(center: NSPoint(x: ball.midX, y: ball.minY + 10), pointing: .down)
        drawArrow(center: NSPoint(x: ball.minX + 10, y: ball.midY), pointing: .left)
        drawArrow(center: NSPoint(x: ball.maxX - 10, y: ball.midY), pointing: .right)
    }

    private enum ArrowDir { case up, down, left, right }

    private func drawArrow(center: NSPoint, pointing: ArrowDir) {
        let path = NSBezierPath()
        let s: CGFloat = 5
        switch pointing {
        case .up:
            path.move(to: NSPoint(x: center.x, y: center.y + s))
            path.line(to: NSPoint(x: center.x - s, y: center.y - s * 0.6))
            path.line(to: NSPoint(x: center.x + s, y: center.y - s * 0.6))
        case .down:
            path.move(to: NSPoint(x: center.x, y: center.y - s))
            path.line(to: NSPoint(x: center.x - s, y: center.y + s * 0.6))
            path.line(to: NSPoint(x: center.x + s, y: center.y + s * 0.6))
        case .left:
            path.move(to: NSPoint(x: center.x - s, y: center.y))
            path.line(to: NSPoint(x: center.x + s * 0.6, y: center.y - s))
            path.line(to: NSPoint(x: center.x + s * 0.6, y: center.y + s))
        case .right:
            path.move(to: NSPoint(x: center.x + s, y: center.y))
            path.line(to: NSPoint(x: center.x - s * 0.6, y: center.y - s))
            path.line(to: NSPoint(x: center.x - s * 0.6, y: center.y + s))
        }
        path.close()
        path.fill()
    }

    override func mouseDown(with event: NSEvent) {
        let point = convert(event.locationInWindow, from: nil)
        lastPoint = point
        didDrag = false
        clickStep = nil
        let ball = NSRect(x: 6, y: 16, width: 60, height: 60)
        let local = NSPoint(x: point.x - ball.midX, y: point.y - ball.midY)
        if abs(local.x) > abs(local.y) + 2 {
            clickStep = (local.x > 0 ? 1 : -1, 0)
        } else if abs(local.y) > 4 {
            clickStep = (0, local.y > 0 ? 1 : -1)
        }
    }

    override func mouseDragged(with event: NSEvent) {
        let point = convert(event.locationInWindow, from: nil)
        guard let last = lastPoint else {
            lastPoint = point
            return
        }
        let dx = point.x - last.x
        let dy = point.y - last.y
        if abs(dx) + abs(dy) > 1.5 {
            didDrag = true
            clickStep = nil
        }
        // Scale so a short drag moves the floor a little, not a mile.
        onNudge?(dx * 0.045, dy * 0.045)
        lastPoint = point
    }

    override func mouseUp(with event: NSEvent) {
        if !didDrag, let step = clickStep {
            onNudge?(step.0, step.1)
        }
        lastPoint = nil
        didDrag = false
        clickStep = nil
        onEnd?()
    }
}
