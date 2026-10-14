import AppKit

/// Restrained gray chassis — Bryce-adjacent layout, not candy, not a clone.
enum VistaChrome {
    static let chassis = NSColor(calibratedRed: 0.52, green: 0.52, blue: 0.54, alpha: 1)
    static let well = NSColor(calibratedRed: 0.38, green: 0.38, blue: 0.40, alpha: 1)
    static let ledge = NSColor(calibratedRed: 0.45, green: 0.45, blue: 0.47, alpha: 1)
    static let label = NSColor(calibratedRed: 0.18, green: 0.18, blue: 0.20, alpha: 1)
    static let lightLabel = NSColor(calibratedRed: 0.92, green: 0.92, blue: 0.94, alpha: 1)
    static let accent = NSColor(calibratedRed: 0.25, green: 0.55, blue: 0.95, alpha: 1)
    static let stageMatte = NSColor(calibratedRed: 0.62, green: 0.62, blue: 0.64, alpha: 1)
}

final class VistaMetalButton: NSButton {
    var isChosen = false {
        didSet { needsDisplay = true }
    }

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        isBordered = false
        focusRingType = .none
        setButtonType(.momentaryChange)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func draw(_ dirtyRect: NSRect) {
        let r = bounds.insetBy(dx: 0.5, dy: 0.5)
        let path = NSBezierPath(roundedRect: r, xRadius: 4, yRadius: 4)
        let fill = (isHighlighted || isChosen) ? VistaChrome.well : VistaChrome.ledge
        fill.setFill()
        path.fill()
        NSColor(calibratedWhite: 0.7, alpha: 1).setStroke()
        path.lineWidth = 1
        path.stroke()

        let attrs: [NSAttributedString.Key: Any] = [
            .font: NSFont.systemFont(ofSize: 10, weight: .semibold),
            .foregroundColor: isChosen ? VistaChrome.accent : VistaChrome.lightLabel,
        ]
        let title = self.title as NSString
        let size = title.size(withAttributes: attrs)
        title.draw(
            at: NSPoint(x: bounds.midX - size.width * 0.5, y: bounds.midY - size.height * 0.5),
            withAttributes: attrs
        )
    }
}

/// Soft gray trackball — drag to spin yaw/pitch, Bryce-adjacent without copying icons.
final class VistaTrackball: NSView {
    var onChange: ((CGFloat, CGFloat) -> Void)?
    var caption: String = "" {
        didSet { needsDisplay = true }
    }

    private var lastPoint: NSPoint?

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
        NSSize(width: 72, height: 88)
    }

    override func draw(_ dirtyRect: NSRect) {
        let ball = NSRect(x: 6, y: 20, width: bounds.width - 12, height: bounds.width - 12)
        // Shadow
        NSColor(calibratedWhite: 0, alpha: 0.25).setFill()
        NSBezierPath(ovalIn: ball.offsetBy(dx: 0, dy: -2)).fill()
        // Body
        let gradient = NSGradient(colors: [
            NSColor(calibratedWhite: 0.78, alpha: 1),
            NSColor(calibratedWhite: 0.42, alpha: 1),
            NSColor(calibratedWhite: 0.28, alpha: 1),
        ])
        gradient?.draw(in: NSBezierPath(ovalIn: ball), angle: -70)
        // Specular
        NSColor(calibratedWhite: 1, alpha: 0.35).setFill()
        NSBezierPath(ovalIn: NSRect(
            x: ball.minX + ball.width * 0.2,
            y: ball.minY + ball.height * 0.55,
            width: ball.width * 0.45,
            height: ball.height * 0.28
        )).fill()
        // Crosshair
        VistaChrome.accent.setStroke()
        let cross = NSBezierPath()
        cross.lineWidth = 1.5
        cross.move(to: NSPoint(x: ball.midX - 10, y: ball.midY))
        cross.line(to: NSPoint(x: ball.midX + 10, y: ball.midY))
        cross.move(to: NSPoint(x: ball.midX, y: ball.midY - 10))
        cross.line(to: NSPoint(x: ball.midX, y: ball.midY + 10))
        cross.stroke()

        let attrs: [NSAttributedString.Key: Any] = [
            .font: NSFont.systemFont(ofSize: 10, weight: .medium),
            .foregroundColor: VistaChrome.label,
        ]
        let title = caption as NSString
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
        lastPoint = point
        onChange?(dx, dy)
    }

    override func mouseUp(with event: NSEvent) {
        lastPoint = nil
    }
}
