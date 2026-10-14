import AppKit
import ClassicUI

enum VistaTrackballRole {
    case look
    case turn
    case sun

    var caption: String {
        switch self {
        case .look: return "Look"
        case .turn: return "Turn"
        case .sun: return "Sun"
        }
    }

    var accent: NSColor {
        switch self {
        case .look: return NSColor(calibratedRed: 0.25, green: 0.85, blue: 1.0, alpha: 1)
        case .turn: return NSColor(calibratedRed: 1.0, green: 0.35, blue: 0.75, alpha: 1)
        case .sun: return NSColor(calibratedRed: 1.0, green: 0.7, blue: 0.2, alpha: 1)
        }
    }
}

/// Bryce-adjacent marble trackball — placeholder until custom art.
final class VistaTrackball: NSView {
    var role: VistaTrackballRole = .look {
        didSet { needsDisplay = true }
    }

    var onChange: ((CGFloat, CGFloat) -> Void)?
    var onEnd: (() -> Void)?

    private var lastPoint: NSPoint?
    private var spin: CGFloat = 0

    override var isOpaque: Bool { false }
    override var acceptsFirstResponder: Bool { true }

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        wantsLayer = false
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override var intrinsicContentSize: NSSize {
        NSSize(width: 72, height: 86)
    }

    override func draw(_ dirtyRect: NSRect) {
        let colors = ClassicColors.standard
        let ball = NSRect(x: 6, y: 18, width: bounds.width - 12, height: bounds.width - 12)
        let accent = role.accent
        let artKey: String
        switch role {
        case .look: artKey = "trackball"
        case .turn: artKey = "sphereTurn"
        case .sun: artKey = "sphereSun"
        }

        if let image = VistaArt.image(preferred: artKey, fallback: "trackball") ?? VistaArt.image("sphere") {
            image.draw(in: ball, from: .zero, operation: .sourceOver, fraction: 1)
        } else {
            // Drop shadow
            NSColor(calibratedWhite: 0, alpha: 0.35).setFill()
            NSBezierPath(ovalIn: ball.offsetBy(dx: 1, dy: -3)).fill()

            // Chrome bezel ring
            let bezel = NSGradient(colors: [
                NSColor(calibratedWhite: 0.95, alpha: 1),
                NSColor(calibratedWhite: 0.45, alpha: 1),
                NSColor(calibratedWhite: 0.2, alpha: 1),
            ])
            bezel?.draw(in: NSBezierPath(ovalIn: ball.insetBy(dx: -2, dy: -2)), angle: -80)

            // Marble body tinted by role
            let body = NSGradient(colors: [
                accent.blended(withFraction: 0.55, of: .white) ?? accent,
                accent,
                accent.blended(withFraction: 0.55, of: .black) ?? accent,
            ])
            body?.draw(in: NSBezierPath(ovalIn: ball.insetBy(dx: 2, dy: 2)), angle: -55 + spin)

            // Glass highlight
            NSColor(calibratedWhite: 1, alpha: 0.55).setFill()
            NSBezierPath(ovalIn: NSRect(
                x: ball.minX + ball.width * 0.18,
                y: ball.minY + ball.height * 0.55,
                width: ball.width * 0.42,
                height: ball.height * 0.26
            )).fill()

            // Inner axis glyph
            let core = ball.insetBy(dx: ball.width * 0.28, dy: ball.height * 0.28)
            NSColor(calibratedWhite: 0, alpha: 0.25).setFill()
            NSBezierPath(ovalIn: core).fill()

            accent.setStroke()
            let cross = NSBezierPath()
            cross.lineWidth = 2
            cross.lineCapStyle = .round
            cross.move(to: NSPoint(x: ball.midX - 11, y: ball.midY))
            cross.line(to: NSPoint(x: ball.midX + 11, y: ball.midY))
            cross.move(to: NSPoint(x: ball.midX, y: ball.midY - 11))
            cross.line(to: NSPoint(x: ball.midX, y: ball.midY + 11))
            cross.stroke()

            colors.windowBorder.setStroke()
            let rim = NSBezierPath(ovalIn: ball.insetBy(dx: 0.5, dy: 0.5))
            rim.lineWidth = 1
            rim.stroke()
        }

        let attrs: [NSAttributedString.Key: Any] = [
            .font: ClassicTypography.chicago(ofSize: 10),
            .foregroundColor: colors.bodyText,
        ]
        let title = role.caption as NSString
        let size = title.size(withAttributes: attrs)
        title.draw(at: NSPoint(x: bounds.midX - size.width * 0.5, y: 2), withAttributes: attrs)
    }

    override func mouseDown(with event: NSEvent) {
        lastPoint = convert(event.locationInWindow, from: nil)
    }

    override func mouseDragged(with event: NSEvent) {
        let point = convert(event.locationInWindow, from: nil)
        guard let last = lastPoint else {
            lastPoint = point
            return
        }
        let dx = point.x - last.x
        let dy = point.y - last.y
        spin += dx * 0.4
        needsDisplay = true
        onChange?(dx, dy)
        lastPoint = point
    }

    override func mouseUp(with event: NSEvent) {
        lastPoint = nil
        onEnd?()
    }
}
