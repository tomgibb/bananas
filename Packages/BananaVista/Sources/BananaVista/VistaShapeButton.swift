import AppKit
import ClassicUI

/// Classic bezel button with a drawn shape preview instead of text.
final class VistaShapeButton: NSButton {
    var kind: VistaPrimitiveKind = .sphere {
        didSet { needsDisplay = true }
    }

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        isBordered = false
        title = ""
        focusRingType = .none
        setButtonType(.momentaryPushIn)
        translatesAutoresizingMaskIntoConstraints = false
        setContentHuggingPriority(.required, for: .horizontal)
        setContentHuggingPriority(.required, for: .vertical)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override var intrinsicContentSize: NSSize {
        NSSize(width: 36, height: 28)
    }

    override func draw(_ dirtyRect: NSRect) {
        let colors = ClassicColors.standard
        let face = bounds.insetBy(dx: 0.5, dy: 0.5)
        let pressed = isHighlighted

        (pressed ? colors.pressedFill : colors.controlFace).setFill()
        face.fill()
        colors.highlight.setFill()
        NSRect(x: face.minX, y: face.minY, width: face.width, height: 1).fill()
        NSRect(x: face.minX, y: face.minY, width: 1, height: face.height).fill()
        colors.shadow.setFill()
        NSRect(x: face.minX, y: face.maxY - 1, width: face.width, height: 1).fill()
        NSRect(x: face.maxX - 1, y: face.minY, width: 1, height: face.height).fill()
        colors.windowBorder.setStroke()
        let border = NSBezierPath(rect: face)
        border.lineWidth = 1
        border.stroke()

        let icon = bounds.insetBy(dx: 7, dy: 5)
        drawShape(in: icon, pressed: pressed)
    }

    private func drawShape(in rect: NSRect, pressed: Bool) {
        let fill = pressed
            ? NSColor(calibratedRed: 0.35, green: 0.45, blue: 0.85, alpha: 1)
            : NSColor(calibratedRed: 0.55, green: 0.62, blue: 0.95, alpha: 1)
        let shade = NSColor(calibratedRed: 0.25, green: 0.28, blue: 0.45, alpha: 1)
        fill.setFill()
        shade.setStroke()

        switch kind {
        case .sphere:
            let oval = NSBezierPath(ovalIn: rect.insetBy(dx: 1, dy: 0))
            oval.fill()
            oval.lineWidth = 1
            oval.stroke()
            NSColor(calibratedWhite: 1, alpha: 0.45).setFill()
            NSBezierPath(ovalIn: NSRect(
                x: rect.minX + rect.width * 0.22,
                y: rect.minY + rect.height * 0.15,
                width: rect.width * 0.35,
                height: rect.height * 0.28
            )).fill()

        case .cube:
            let path = NSBezierPath()
            let inset = rect.insetBy(dx: 2, dy: 1)
            path.move(to: NSPoint(x: inset.minX + 3, y: inset.maxY - 2))
            path.line(to: NSPoint(x: inset.maxX - 5, y: inset.maxY - 2))
            path.line(to: NSPoint(x: inset.maxX - 1, y: inset.maxY - 6))
            path.line(to: NSPoint(x: inset.maxX - 1, y: inset.minY + 3))
            path.line(to: NSPoint(x: inset.minX + 7, y: inset.minY + 3))
            path.line(to: NSPoint(x: inset.minX + 3, y: inset.minY + 7))
            path.close()
            path.fill()
            path.lineWidth = 1
            path.stroke()

        case .cone:
            let path = NSBezierPath()
            path.move(to: NSPoint(x: rect.midX, y: rect.minY + 1))
            path.line(to: NSPoint(x: rect.maxX - 1, y: rect.maxY - 2))
            path.line(to: NSPoint(x: rect.minX + 1, y: rect.maxY - 2))
            path.close()
            path.fill()
            path.lineWidth = 1
            path.stroke()

        case .cylinder:
            let body = NSRect(x: rect.minX + 4, y: rect.minY + 4, width: rect.width - 8, height: rect.height - 8)
            NSBezierPath(roundedRect: body, xRadius: body.width / 2, yRadius: 3).fill()
            NSBezierPath(ovalIn: NSRect(x: body.minX, y: body.minY - 2, width: body.width, height: 5)).fill()
            shade.setStroke()
            NSBezierPath(roundedRect: body, xRadius: body.width / 2, yRadius: 3).stroke()

        case .torus:
            let ring = NSBezierPath(ovalIn: rect.insetBy(dx: 1, dy: 2))
            ring.lineWidth = 4
            fill.setStroke()
            ring.stroke()
            shade.setStroke()
            let inner = NSBezierPath(ovalIn: rect.insetBy(dx: 5, dy: 5))
            inner.lineWidth = 1
            inner.stroke()

        case .pyramid:
            let path = NSBezierPath()
            path.move(to: NSPoint(x: rect.midX, y: rect.minY + 1))
            path.line(to: NSPoint(x: rect.maxX - 1, y: rect.maxY - 3))
            path.line(to: NSPoint(x: rect.midX, y: rect.maxY - 1))
            path.line(to: NSPoint(x: rect.minX + 1, y: rect.maxY - 3))
            path.close()
            path.fill()
            path.lineWidth = 1
            path.stroke()

        case .banana:
            let path = NSBezierPath()
            path.move(to: NSPoint(x: rect.minX + 2, y: rect.midY + 4))
            path.curve(
                to: NSPoint(x: rect.maxX - 2, y: rect.midY - 4),
                controlPoint1: NSPoint(x: rect.minX + 4, y: rect.minY),
                controlPoint2: NSPoint(x: rect.maxX - 6, y: rect.minY + 1)
            )
            path.curve(
                to: NSPoint(x: rect.minX + 2, y: rect.midY + 4),
                controlPoint1: NSPoint(x: rect.maxX - 4, y: rect.maxY),
                controlPoint2: NSPoint(x: rect.minX + 6, y: rect.maxY - 1)
            )
            NSColor(calibratedRed: 0.95, green: 0.82, blue: 0.2, alpha: 1).setFill()
            path.fill()
            shade.setStroke()
            path.lineWidth = 1
            path.stroke()
        }
    }
}
