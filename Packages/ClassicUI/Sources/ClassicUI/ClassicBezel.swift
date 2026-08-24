import AppKit

enum ClassicWindowWidget: Equatable {
    case close
    case zoom
    case collapse
}

enum ClassicBezel {
    static func drawPushButton(
        in rect: NSRect,
        pressed: Bool,
        enabled: Bool,
        isDefault: Bool,
        flipped: Bool,
        colors: ClassicColors
    ) {
        let bounds = rect.integral
        let radius = ClassicMetrics.standard.buttonCornerRadius
        var face = bounds
        var faceRadius = radius

        if isDefault {
            colors.windowBorder.setFill()
            NSBezierPath(roundedRect: bounds, xRadius: radius, yRadius: radius).fill()
            face = bounds.insetBy(dx: 2, dy: 2)
            faceRadius = max(2, radius - 1)
        }

        let fill = pressed
            ? colors.pressedFill
            : (enabled ? colors.controlFace : colors.controlFaceDisabled)
        let facePath = NSBezierPath(roundedRect: face, xRadius: faceRadius, yRadius: faceRadius)
        fill.setFill()
        facePath.fill()

        let light = pressed ? colors.shadow : colors.highlight
        let dark = pressed ? colors.highlight : colors.shadow
        NSGraphicsContext.saveGraphicsState()
        facePath.addClip()
        if flipped {
            fillLine(x: face.minX, y: face.minY, width: face.width, height: 1, color: light)
            fillLine(x: face.minX, y: face.minY, width: 1, height: face.height, color: light)
            fillLine(x: face.minX, y: face.maxY - 1, width: face.width, height: 1, color: dark)
            fillLine(x: face.maxX - 1, y: face.minY, width: 1, height: face.height, color: dark)
        } else {
            fillLine(x: face.minX, y: face.maxY - 1, width: face.width, height: 1, color: light)
            fillLine(x: face.minX, y: face.minY, width: 1, height: face.height, color: light)
            fillLine(x: face.minX, y: face.minY, width: face.width, height: 1, color: dark)
            fillLine(x: face.maxX - 1, y: face.minY, width: 1, height: face.height, color: dark)
        }
        NSGraphicsContext.restoreGraphicsState()

        colors.windowBorder.setStroke()
        let outline = NSBezierPath(
            roundedRect: face.insetBy(dx: 0.5, dy: 0.5),
            xRadius: faceRadius,
            yRadius: faceRadius
        )
        outline.lineWidth = 1
        outline.stroke()
    }

    static func drawInsetWell(
        in rect: NSRect,
        enabled: Bool,
        flipped: Bool,
        colors: ClassicColors
    ) {
        let well = rect.integral
        (enabled ? colors.controlBackground : colors.controlFaceDisabled).setFill()
        well.fill()
        strokeEdges(
            well,
            top: colors.shadow,
            left: colors.shadow,
            bottom: colors.highlight,
            right: colors.highlight,
            flipped: flipped
        )
        colors.windowBorder.setFill()
        strokeOutline(well, flipped: flipped)
    }

    static func drawWindowFrame(in rect: NSRect, flipped: Bool, colors: ClassicColors) {
        let frame = rect.integral
        colors.windowBackground.setFill()
        frame.fill()
        colors.windowBorder.setFill()
        strokeOutline(frame, flipped: flipped)
        strokeEdges(
            frame,
            top: colors.highlight,
            left: colors.highlight,
            bottom: colors.shadow,
            right: colors.shadow,
            flipped: flipped
        )
    }

    static func drawWindowWidget(
        in rect: NSRect,
        kind: ClassicWindowWidget,
        pressed: Bool,
        flipped: Bool,
        colors: ClassicColors
    ) {
        let box = rect.integral
        colors.controlFace.setFill()
        box.fill()
        if pressed {
            colors.pressedFill.setFill()
            box.fill()
        }
        let light = pressed ? colors.shadow : colors.highlight
        let dark = pressed ? colors.highlight : colors.shadow
        strokeEdges(box, top: light, left: light, bottom: dark, right: dark, flipped: flipped)
        colors.windowBorder.setFill()
        strokeOutline(box, flipped: flipped)

        let glyph = box.insetBy(dx: 3, dy: 3).integral
        colors.windowBorder.setFill()
        switch kind {
        case .close:
            break
        case .zoom:
            strokeOutline(glyph, flipped: flipped)
            let nested = glyph.offsetBy(dx: 2, dy: flipped ? 2 : -2)
            let inner = NSRect(x: nested.minX, y: nested.minY, width: glyph.width - 2, height: glyph.height - 2)
            colors.controlFace.setFill()
            inner.fill()
            colors.windowBorder.setFill()
            strokeOutline(inner, flipped: flipped)
        case .collapse:
            let barHeight: CGFloat = 2
            let barY = (box.midY - barHeight / 2).rounded(.down)
            NSRect(x: glyph.minX, y: barY, width: glyph.width, height: barHeight).fill()
        }
    }

    static func drawGrowBox(in rect: NSRect, flipped: Bool, colors: ClassicColors) {
        let box = rect.integral
        colors.controlFace.setFill()
        box.fill()
        strokeEdges(
            box,
            top: colors.highlight,
            left: colors.highlight,
            bottom: colors.shadow,
            right: colors.shadow,
            flipped: flipped
        )
        colors.windowBorder.setFill()
        strokeOutline(box, flipped: flipped)

        var y: CGFloat = 3
        while y < box.height - 3 {
            let width = box.width - 4 - y
            if width > 0 {
                colors.ridge.setFill()
                let lineY = flipped ? box.minY + y : box.maxY - y - 1
                NSRect(x: box.maxX - 2 - width, y: lineY, width: width, height: 1).fill()
            }
            y += 2
        }
    }

    static func drawGroove(in rect: NSRect, flipped: Bool, colors: ClassicColors) {
        let line = rect.integral
        let midY: CGFloat
        if flipped {
            midY = line.midY.rounded(.down)
            fillLine(x: line.minX, y: midY, width: line.width, height: 1, color: colors.shadow)
            fillLine(x: line.minX, y: midY + 1, width: line.width, height: 1, color: colors.highlight)
        } else {
            midY = line.midY.rounded(.down)
            fillLine(x: line.minX, y: midY, width: line.width, height: 1, color: colors.highlight)
            fillLine(x: line.minX, y: midY + 1, width: line.width, height: 1, color: colors.shadow)
        }
    }

    private static func strokeOutline(_ rect: NSRect, flipped: Bool) {
        fillLine(x: rect.minX, y: rect.minY, width: rect.width, height: 1, color: nil)
        fillLine(x: rect.minX, y: rect.maxY - 1, width: rect.width, height: 1, color: nil)
        fillLine(x: rect.minX, y: rect.minY, width: 1, height: rect.height, color: nil)
        fillLine(x: rect.maxX - 1, y: rect.minY, width: 1, height: rect.height, color: nil)
        _ = flipped
    }

    private static func strokeEdges(
        _ rect: NSRect,
        top: NSColor,
        left: NSColor,
        bottom: NSColor,
        right: NSColor,
        flipped: Bool
    ) {
        let inset = rect.insetBy(dx: 1, dy: 1)
        if flipped {
            fillLine(x: inset.minX, y: inset.minY, width: inset.width, height: 1, color: top)
            fillLine(x: inset.minX, y: inset.maxY - 1, width: inset.width, height: 1, color: bottom)
        } else {
            fillLine(x: inset.minX, y: inset.maxY - 1, width: inset.width, height: 1, color: top)
            fillLine(x: inset.minX, y: inset.minY, width: inset.width, height: 1, color: bottom)
        }
        fillLine(x: inset.minX, y: inset.minY, width: 1, height: inset.height, color: left)
        fillLine(x: inset.maxX - 1, y: inset.minY, width: 1, height: inset.height, color: right)
    }

    private static func fillLine(x: CGFloat, y: CGFloat, width: CGFloat, height: CGFloat, color: NSColor?) {
        color?.setFill()
        NSRect(x: x, y: y, width: width, height: height).fill()
    }
}
