import AppKit

public enum ClassicWindowWidget: Equatable {
    case close
    case zoom
    case collapse
}

public enum ClassicBezel {
    public static func drawPushButton(
        in rect: NSRect,
        pressed: Bool,
        enabled: Bool,
        isDefault: Bool,
        flipped: Bool,
        colors: ClassicColors
    ) {
        let bounds = rect.integral
        let metrics = ClassicMetrics.standard
        let radius = metrics.buttonCornerRadius
        let ring = metrics.defaultRing
        let face: NSRect
        let faceRadius = radius

        if isDefault {
            let ringPath = NSBezierPath(
                roundedRect: bounds.insetBy(dx: 0.5, dy: 0.5),
                xRadius: radius + 1,
                yRadius: radius + 1
            )
            ringPath.lineWidth = 1
            Kit.system05.setStroke()
            ringPath.stroke()
            face = bounds.insetBy(dx: ring, dy: ring)
        } else {
            face = bounds
        }

        // HTML `.action`: `border: 1px solid #000` then inset box-shadows inside it.
        let facePath = NSBezierPath(roundedRect: face, xRadius: faceRadius, yRadius: faceRadius)
        Kit.black.setFill()
        facePath.fill()

        let pad = face.insetBy(dx: 1, dy: 1)
        let padRadius = max(0, faceRadius - 1)
        guard pad.width > 0, pad.height > 0 else { return }
        let padPath = NSBezierPath(roundedRect: pad, xRadius: padRadius, yRadius: padRadius)
        NSGraphicsContext.saveGraphicsState()
        padPath.addClip()
        colors.controlFace.setFill()
        pad.fill()
        if enabled && pressed {
            NSColor.black.withAlphaComponent(0.60).setFill()
            pad.fill()
        } else if !pressed {
            strokeHTMLPushBevel(in: pad, flipped: flipped)
        }
        NSGraphicsContext.restoreGraphicsState()
    }

    public static func drawInsetWell(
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

    public static func drawWindowFrame(in rect: NSRect, flipped: Bool, colors: ClassicColors) {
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

    public static func drawTitleBarPicker(
        in rect: NSRect,
        ridgeCount: Int,
        ridgePitch: CGFloat,
        ridge: NSColor
    ) {
        let box = rect.integral
        guard box.width >= 2, box.height > 0 else { return }
        Kit.pickerFace.setFill()
        box.fill()
        fillLine(x: box.minX, y: box.minY, width: 1, height: box.height, color: Kit.pickerHighlight)
        fillLine(x: box.maxX - 1, y: box.minY, width: 1, height: box.height, color: Kit.pickerShadow)
        var y = box.minY + 1
        for _ in 0..<ridgeCount {
            if y >= box.maxY - 1 { break }
            fillLine(x: box.minX, y: y, width: box.width, height: 1, color: ridge)
            y += ridgePitch
        }
    }

    public static func drawWindowWidget(
        in rect: NSRect,
        kind: ClassicWindowWidget,
        pressed: Bool,
        flipped: Bool,
        colors: ClassicColors
    ) {
        let box = rect.integral
        let outer = Kit.bevel
        let innerLight = colors.highlight
        let innerDark = Kit.bevel

        colors.highlight.setFill()
        box.fill()
        if flipped {
            fillLine(x: box.minX, y: box.minY, width: max(0, box.width - 1), height: 1, color: outer)
            fillLine(x: box.minX, y: box.minY, width: 1, height: max(0, box.height - 1), color: outer)
        } else {
            fillLine(x: box.minX, y: box.maxY - 1, width: max(0, box.width - 1), height: 1, color: outer)
            fillLine(x: box.minX, y: box.minY, width: 1, height: max(0, box.height - 1), color: outer)
        }

        let outline = box.insetBy(dx: 1, dy: 1)
        colors.windowBorder.setFill()
        strokeOutline(outline, flipped: flipped)

        let face = box.insetBy(dx: 2, dy: 2)
        fillClassicyFace(in: face, flipped: flipped)
        if flipped {
            fillLine(x: face.minX, y: face.minY, width: face.width, height: 1, color: innerLight)
            fillLine(x: face.minX, y: face.minY, width: 1, height: face.height, color: innerLight)
            fillLine(x: face.minX, y: face.maxY - 1, width: face.width, height: 1, color: innerDark)
            fillLine(x: face.maxX - 1, y: face.minY, width: 1, height: face.height, color: innerDark)
        } else {
            fillLine(x: face.minX, y: face.maxY - 1, width: face.width, height: 1, color: innerLight)
            fillLine(x: face.minX, y: face.minY, width: 1, height: face.height, color: innerLight)
            fillLine(x: face.minX, y: face.minY, width: face.width, height: 1, color: innerDark)
            fillLine(x: face.maxX - 1, y: face.minY, width: 1, height: face.height, color: innerDark)
        }
        colors.windowBorder.setFill()
        switch kind {
        case .close:
            break
        case .zoom:
            // Inner window: 6×6 in the top-left of the face. Top/left stay the
            // face highlight; only the right and bottom edges are black (the kit’s L).
            let x = box.minX + 2
            if flipped {
                let y = box.minY + 2
                fillLine(x: x + 5, y: y, width: 1, height: 6, color: colors.windowBorder)
                fillLine(x: x, y: y + 5, width: 6, height: 1, color: colors.windowBorder)
            } else {
                let y = box.maxY - 8
                fillLine(x: x + 5, y: y, width: 1, height: 6, color: colors.windowBorder)
                fillLine(x: x, y: y, width: 6, height: 1, color: colors.windowBorder)
            }
        case .collapse:
            let width = max(0, box.width - 4)
            let yA = flipped ? box.minY + 5 : box.maxY - 6
            let yB = flipped ? box.minY + 7 : box.maxY - 8
            fillLine(x: box.minX + 2, y: yA, width: width, height: 1, color: colors.windowBorder)
            fillLine(x: box.minX + 2, y: yB, width: width, height: 1, color: colors.windowBorder)
        }

        if pressed {
            overlayPressedDim(in: box)
        }
    }

    public static func drawGrowBox(in rect: NSRect, flipped: Bool, colors: ClassicColors) {
        let box = rect.integral
        Kit.sizeBoxFill.setFill()
        box.fill()

        func plot(_ x: CGFloat, _ y: CGFloat, _ color: NSColor) {
            guard x >= box.minX, x < box.maxX, y >= box.minY, y < box.maxY else { return }
            fillLine(x: x, y: y, width: 1, height: 1, color: color)
        }

        let dark = Kit.bevel
        let light = colors.highlight
        let length = 7
        for i in 0..<3 {
            let startX = box.minX + 4 + CGFloat(i * 3)
            for t in 0..<length {
                let x = startX + CGFloat(t)
                let y = flipped
                    ? box.maxY - 4 - CGFloat(t)
                    : box.minY + 3 + CGFloat(t)
                plot(x, y, dark)
                plot(x + 1, y, light)
            }
        }
    }

    public static func drawGroove(in rect: NSRect, flipped: Bool, colors: ClassicColors) {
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

    /// Figma “Menu” chrome: `#DDD` face, 1px `#262626` border, 2px white/grey inset bevel,
    /// plus 1px black drop shadow down-right.
    public static func drawMenuPanel(in rect: NSRect, flipped: Bool, colors: ClassicColors) {
        let box = rect.integral
        guard box.width > 2, box.height > 2 else { return }

        let shadow = ClassicColors.rgb(38, 38, 38) // #262626
        let bevel = ClassicColors.rgb(128, 128, 128) // #808080
        let face = ClassicColors.rgb(221, 221, 221) // #DDDDDD
        let light = ClassicColors.rgb(255, 255, 255)

        // Drop shadow: 1px 1px 0 #262626
        if flipped {
            fillLine(x: box.minX + 1, y: box.maxY - 1, width: box.width - 1, height: 1, color: shadow)
            fillLine(x: box.maxX - 1, y: box.minY + 1, width: 1, height: box.height - 1, color: shadow)
        } else {
            fillLine(x: box.minX + 1, y: box.minY, width: box.width - 1, height: 1, color: shadow)
            fillLine(x: box.maxX - 1, y: box.minY, width: 1, height: box.height - 1, color: shadow)
        }

        let panel = NSRect(x: box.minX, y: flipped ? box.minY : box.minY + 1, width: box.width - 1, height: box.height - 1)
        face.setFill()
        panel.fill()

        // 1px solid #262626
        shadow.setFill()
        strokeOutline(panel, flipped: flipped)

        // inset 2px white top/left, 2px #808080 bottom/right
        let inner = panel.insetBy(dx: 1, dy: 1)
        if flipped {
            fillLine(x: inner.minX, y: inner.minY, width: inner.width, height: 2, color: light)
            fillLine(x: inner.minX, y: inner.minY, width: 2, height: inner.height, color: light)
            fillLine(x: inner.minX, y: inner.maxY - 2, width: inner.width, height: 2, color: bevel)
            fillLine(x: inner.maxX - 2, y: inner.minY, width: 2, height: inner.height, color: bevel)
        } else {
            fillLine(x: inner.minX, y: inner.maxY - 2, width: inner.width, height: 2, color: light)
            fillLine(x: inner.minX, y: inner.minY, width: 2, height: inner.height, color: light)
            fillLine(x: inner.minX, y: inner.minY, width: inner.width, height: 2, color: bevel)
            fillLine(x: inner.maxX - 2, y: inner.minY, width: 2, height: inner.height, color: bevel)
        }
        _ = colors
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

    /// HTML `.action` inset shadows inside the 1px black border:
    /// top/left `#AAA` then white; bottom/right `#808080` then `#AAA`.
    private static func strokeHTMLPushBevel(in face: NSRect, flipped: Bool) {
        let white = ClassicColors.rgb(255, 255, 255)
        let mid = Kit.system04
        let dark = Kit.system05
        let topY = flipped ? face.minY : face.maxY - 1
        let innerTopY = flipped ? face.minY + 1 : face.maxY - 2
        let bottomY = flipped ? face.maxY - 1 : face.minY
        let innerBottomY = flipped ? face.maxY - 2 : face.minY + 1

        fillLine(x: face.minX, y: topY, width: face.width, height: 1, color: mid)
        fillLine(x: face.minX, y: face.minY, width: 1, height: face.height, color: mid)
        fillLine(x: face.minX + 1, y: innerTopY, width: max(0, face.width - 2), height: 1, color: white)
        fillLine(x: face.minX + 1, y: face.minY + 1, width: 1, height: max(0, face.height - 2), color: white)

        fillLine(x: face.minX, y: bottomY, width: face.width, height: 1, color: dark)
        fillLine(x: face.maxX - 1, y: face.minY, width: 1, height: face.height, color: dark)
        fillLine(x: face.minX + 1, y: innerBottomY, width: max(0, face.width - 2), height: 1, color: mid)
        fillLine(x: face.maxX - 2, y: face.minY + 1, width: 1, height: max(0, face.height - 2), color: mid)
    }

    private static func fillLine(x: CGFloat, y: CGFloat, width: CGFloat, height: CGFloat, color: NSColor?) {
        color?.setFill()
        NSRect(x: x, y: y, width: width, height: height).fill()
    }

    /// Classicy Platinum face: 135° `#808080` → white (80%) plus the 7×7
    /// corner-dither overlay at 25% luminosity.
    private static func fillClassicyFace(in rect: NSRect, flipped: Bool) {
        let box = rect.integral
        guard box.width > 0, box.height > 0 else { return }

        NSGraphicsContext.saveGraphicsState()
        NSBezierPath(rect: box).addClip()

        let start = Kit.system05
        let end = ClassicColors.rgb(255, 255, 255)
        let stops: [CGFloat] = [0, 0.8]
        let gradient = stops.withUnsafeBufferPointer { buffer in
            NSGradient(colors: [start, end], atLocations: buffer.baseAddress, colorSpace: .genericRGB)
        }
        if let gradient {
            let from = NSPoint(x: box.minX, y: flipped ? box.minY : box.maxY)
            let to = NSPoint(x: box.maxX, y: flipped ? box.maxY : box.minY)
            gradient.draw(
                from: from,
                to: to,
                options: [.drawsBeforeStartingLocation, .drawsAfterEndingLocation]
            )
        }

        fillCornerDither(in: box, flipped: flipped)
        NSGraphicsContext.restoreGraphicsState()
    }

    /// CSS: `.widget:active::after { inset: 0; background: rgb(0 0 0 / 35%); }`
    private static func overlayPressedDim(in rect: NSRect) {
        let box = rect.integral
        guard box.width > 0, box.height > 0 else { return }
        NSGraphicsContext.saveGraphicsState()
        NSBezierPath(rect: box).addClip()
        NSColor.black.withAlphaComponent(0.35).setFill()
        box.fill()
        NSGraphicsContext.restoreGraphicsState()
    }

    private static func fillCornerDither(in rect: NSRect, flipped: Bool) {
        let box = rect.integral
        let n = Kit.dither.count
        guard box.width > 0, box.height > 0, n > 0 else { return }
        for row in 0..<n {
            for column in 0..<n {
                let x0 = box.minX + (box.width * CGFloat(column) / CGFloat(n)).rounded(.down)
                let x1 = box.minX + (box.width * CGFloat(column + 1) / CGFloat(n)).rounded(.down)
                let y0: CGFloat
                let y1: CGFloat
                if flipped {
                    y0 = box.minY + (box.height * CGFloat(row) / CGFloat(n)).rounded(.down)
                    y1 = box.minY + (box.height * CGFloat(row + 1) / CGFloat(n)).rounded(.down)
                } else {
                    y1 = box.maxY - (box.height * CGFloat(row) / CGFloat(n)).rounded(.down)
                    y0 = box.maxY - (box.height * CGFloat(row + 1) / CGFloat(n)).rounded(.down)
                }
                let width = x1 - x0
                let height = y1 - y0
                guard width > 0, height > 0 else { continue }
                Kit.dither[row][column].withAlphaComponent(0.25).setFill()
                NSRect(x: x0, y: y0, width: width, height: height).fill()
            }
        }
    }

    private enum Kit {
        static let black = ClassicColors.rgb(0, 0, 0)
        static let system04 = ClassicColors.rgb(170, 170, 170)
        static let system05 = ClassicColors.rgb(128, 128, 128)
        static let bevel = system05
        static let pickerFace = ClassicColors.rgb(221, 221, 221)
        static let pickerHighlight = ClassicColors.rgb(238, 238, 238)
        static let pickerShadow = ClassicColors.rgb(197, 197, 197)
        static let sizeBoxFill = ClassicColors.rgb(204, 204, 204)

        /// 7×7 Classicy `$corner-dither` (top-left dark → bottom-right light).
        static let dither: [[NSColor]] = {
            let hex: [[(Int, Int, Int)]] = [
                [(0x23, 0x1F, 0x20), (0x23, 0x1F, 0x20), (0x2E, 0x2E, 0x2E), (0x2E, 0x2E, 0x2E), (0x5C, 0x5C, 0x5C), (0x5C, 0x5C, 0x5C), (0x87, 0x87, 0x87)],
                [(0x23, 0x1F, 0x20), (0x2E, 0x2E, 0x2E), (0x2E, 0x2E, 0x2E), (0x5C, 0x5C, 0x5C), (0x5C, 0x5C, 0x5C), (0x87, 0x87, 0x87), (0x87, 0x87, 0x87)],
                [(0x2E, 0x2E, 0x2E), (0x2E, 0x2E, 0x2E), (0x5C, 0x5C, 0x5C), (0x5C, 0x5C, 0x5C), (0x87, 0x87, 0x87), (0x87, 0x87, 0x87), (0xB1, 0xB1, 0xB1)],
                [(0x2E, 0x2E, 0x2E), (0x5C, 0x5C, 0x5C), (0x5C, 0x5C, 0x5C), (0x87, 0x87, 0x87), (0x87, 0x87, 0x87), (0xB1, 0xB1, 0xB1), (0xB1, 0xB1, 0xB1)],
                [(0x5C, 0x5C, 0x5C), (0x5C, 0x5C, 0x5C), (0x87, 0x87, 0x87), (0x87, 0x87, 0x87), (0xB1, 0xB1, 0xB1), (0xB1, 0xB1, 0xB1), (0xD8, 0xD8, 0xD7)],
                [(0x5C, 0x5C, 0x5C), (0x87, 0x87, 0x87), (0x87, 0x87, 0x87), (0xB1, 0xB1, 0xB1), (0xB1, 0xB1, 0xB1), (0xD8, 0xD8, 0xD7), (0xD8, 0xD8, 0xD7)],
                [(0x87, 0x87, 0x87), (0x87, 0x87, 0x87), (0xB1, 0xB1, 0xB1), (0xB1, 0xB1, 0xB1), (0xD8, 0xD8, 0xD7), (0xD8, 0xD8, 0xD7), (0xFF, 0xFF, 0xFF)],
            ]
            return hex.map { row in
                row.map { ClassicColors.rgb($0.0, $0.1, $0.2) }
            }
        }()
    }
}
