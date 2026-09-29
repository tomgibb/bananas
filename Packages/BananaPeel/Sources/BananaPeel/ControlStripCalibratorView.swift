import AppKit

/// Full-screen calibrator: plate scaled to fit, hotspots in design (PNG pixel) space.
/// `[+]` / `[−]`, pinch, and option-scroll zoom past the fit size; scroll or a background drag pans.
final class ControlStripCalibratorView: NSView {
    let calibration: ControlStripCalibration
    var onClose: (() -> Void)?

    private let plate: NSImage
    private var drag: Drag?
    private let handleSize: CGFloat = 14

    /// Multiplier on the fit-to-window plate size. 1 shows the whole strip.
    private var userScale: CGFloat = 1
    /// View-point offset from the centered plate.
    private var pan = CGPoint.zero
    private let minUserScale: CGFloat = 0.35
    private let maxUserScale: CGFloat = 8

    private enum Drag {
        case move(ControlStripHotspotID, CGPoint)
        case resize(ControlStripHotspotID, CGPoint)
        case pan(CGPoint)
    }

    init(plate: NSImage, designSize: CGSize) {
        self.plate = plate
        self.calibration = ControlStripCalibration(designSize: designSize)
        super.init(frame: .zero)
        plate.size = designSize
        plate.isTemplate = false
        calibration.selectedID = ControlStripHotspotID.buttons.first
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override var isFlipped: Bool { true }
    override var acceptsFirstResponder: Bool { true }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        window?.makeFirstResponder(self)
    }

    /// Largest scale that keeps the whole plate inside the window.
    private func fitScale() -> CGFloat {
        let design = calibration.designSize
        guard design.width > 0, design.height > 0 else { return 1 }
        let margin: CGFloat = 32
        let availW = max(1, bounds.width - margin * 2)
        let availH = max(1, bounds.height - margin * 2)
        return min(availW / design.width, availH / design.height)
    }

    /// Plate drawn into this rect. `userScale` 1 fits the window; larger values zoom in.
    private var plateRect: CGRect {
        let design = calibration.designSize
        guard design.width > 0, design.height > 0 else { return .zero }
        let scale = fitScale() * userScale
        let size = CGSize(width: design.width * scale, height: design.height * scale)
        return CGRect(
            x: (bounds.width - size.width) / 2 + pan.x,
            y: (bounds.height - size.height) / 2 + pan.y,
            width: size.width,
            height: size.height
        )
    }

    private func viewRect(fromDesign rect: CGRect) -> CGRect {
        let plate = plateRect
        let design = calibration.designSize
        guard design.width > 0, design.height > 0 else { return .zero }
        let sx = plate.width / design.width
        let sy = plate.height / design.height
        return CGRect(
            x: plate.minX + rect.minX * sx,
            y: plate.minY + rect.minY * sy,
            width: rect.width * sx,
            height: rect.height * sy
        )
    }

    private func designPoint(fromView point: CGPoint) -> CGPoint {
        let plate = plateRect
        let design = calibration.designSize
        guard design.width > 0, design.height > 0, plate.width > 0, plate.height > 0 else {
            return .zero
        }
        return CGPoint(
            x: (point.x - plate.minX) * (design.width / plate.width),
            y: (point.y - plate.minY) * (design.height / plate.height)
        )
    }

    override func draw(_ dirtyRect: NSRect) {
        NSColor.black.setFill()
        bounds.fill()

        let plateFrame = plateRect
        plate.draw(
            in: plateFrame,
            from: .zero,
            operation: .sourceOver,
            fraction: 1,
            respectFlipped: true,
            hints: [.interpolation: NSNumber(value: NSImageInterpolation.none.rawValue)]
        )

        // Thin guide around the plate
        NSColor.white.withAlphaComponent(0.35).setStroke()
        let outline = NSBezierPath(rect: plateFrame.insetBy(dx: 0.5, dy: 0.5))
        outline.lineWidth = 1
        outline.stroke()

        drawCalibrationOverlays()
        drawCalibrationHUD()
    }

    private func drawCalibrationOverlays() {
        for id in ControlStripLayout.orderedIDs {
            guard let spot = calibration.working[id] else { continue }
            let selected = id == calibration.selectedID
            let frame = viewRect(fromDesign: spot.rect)
            let color = selected
                ? NSColor.systemYellow.withAlphaComponent(0.95)
                : NSColor.cyan.withAlphaComponent(0.75)
            let path = NSBezierPath(rect: frame.insetBy(dx: 0.5, dy: 0.5))
            path.lineWidth = selected ? 3 : 1.5
            color.setStroke()
            path.stroke()

            if calibration.showCenters {
                let cross = NSBezierPath()
                cross.move(to: NSPoint(x: frame.midX - 6, y: frame.midY))
                cross.line(to: NSPoint(x: frame.midX + 6, y: frame.midY))
                cross.move(to: NSPoint(x: frame.midX, y: frame.midY - 6))
                cross.line(to: NSPoint(x: frame.midX, y: frame.midY + 6))
                cross.lineWidth = 1.5
                color.setStroke()
                cross.stroke()
            }

            let label = NSAttributedString(
                string: id.displayName,
                attributes: [
                    .font: NSFont.systemFont(ofSize: 11, weight: .semibold),
                    .foregroundColor: NSColor.black,
                    .backgroundColor: color.withAlphaComponent(0.9),
                ]
            )
            label.draw(at: NSPoint(x: frame.minX + 3, y: frame.minY + 3))

            if selected {
                let handle = resizeHandle(in: frame)
                NSColor.systemYellow.setFill()
                handle.fill()
                NSColor.black.setStroke()
                NSBezierPath(rect: handle).stroke()
            }
        }
    }

    private func drawCalibrationHUD() {
        let percent = Int((userScale * 100).rounded())
        let shown = plateRect
        var lines = calibration.readoutLines()
        lines.append(
            "Zoom \(percent)% of fit  ·  shown \(Int(shown.width.rounded()))×\(Int(shown.height.rounded())) pt"
        )
        let text = lines.joined(separator: "\n")
        let attrs: [NSAttributedString.Key: Any] = [
            .font: NSFont.monospacedSystemFont(ofSize: 12, weight: .regular),
            .foregroundColor: NSColor.white,
        ]
        let attr = NSAttributedString(string: text, attributes: attrs)
        let size = attr.size()
        let pad: CGFloat = 10
        let box = CGRect(x: 16, y: 16, width: size.width + pad * 2, height: size.height + pad * 2)
        NSColor.black.withAlphaComponent(0.8).setFill()
        box.fill()
        attr.draw(at: NSPoint(x: box.minX + pad, y: box.minY + pad))
    }

    override func mouseDown(with event: NSEvent) {
        window?.makeFirstResponder(self)
        let point = convert(event.locationInWindow, from: nil)
        guard let id = hotspot(atViewPoint: point) else {
            drag = .pan(point)
            needsDisplay = true
            return
        }
        calibration.selectedID = id
        let design = designPoint(fromView: point)
        if let spot = calibration.working[id],
           resizeHandle(in: viewRect(fromDesign: spot.rect)).contains(point) {
            drag = .resize(id, design)
        } else {
            drag = .move(id, design)
        }
        needsDisplay = true
    }

    override func mouseDragged(with event: NSEvent) {
        guard let drag else { return }
        let viewPoint = convert(event.locationInWindow, from: nil)
        switch drag {
        case .pan(let last):
            pan.x += viewPoint.x - last.x
            pan.y += viewPoint.y - last.y
            clampPan()
            self.drag = .pan(viewPoint)
        case .move(let id, let last):
            let design = designPoint(fromView: viewPoint)
            calibration.selectedID = id
            calibration.nudge(dx: design.x - last.x, dy: design.y - last.y)
            self.drag = .move(id, design)
        case .resize(let id, let last):
            let design = designPoint(fromView: viewPoint)
            calibration.selectedID = id
            calibration.resize(dWidth: design.x - last.x, dHeight: design.y - last.y)
            self.drag = .resize(id, design)
        }
        needsDisplay = true
    }

    override func scrollWheel(with event: NSEvent) {
        let anchor = convert(event.locationInWindow, from: nil)
        if event.modifierFlags.contains(.option) {
            let delta = event.scrollingDeltaY
            guard delta != 0 else { return }
            let factor: CGFloat = event.hasPreciseScrollingDeltas
                ? CGFloat(exp(Double(delta) * 0.01))
                : (delta > 0 ? 1.15 : 1 / 1.15)
            zoom(by: factor, anchor: anchor)
            return
        }
        let dx = event.hasPreciseScrollingDeltas ? event.scrollingDeltaX : event.scrollingDeltaX * 8
        let dy = event.hasPreciseScrollingDeltas ? event.scrollingDeltaY : event.scrollingDeltaY * 8
        pan.x += dx
        pan.y += dy
        clampPan()
        needsDisplay = true
    }

    override func magnify(with event: NSEvent) {
        let factor = 1 + event.magnification
        guard factor > 0 else { return }
        zoom(by: factor, anchor: convert(event.locationInWindow, from: nil))
    }

    override func mouseUp(with event: NSEvent) {
        drag = nil
    }

    override func keyDown(with event: NSEvent) {
        if !handleKey(event) {
            super.keyDown(with: event)
        }
    }

    private func hotspot(atViewPoint point: CGPoint) -> ControlStripHotspotID? {
        var best: (ControlStripHotspotID, CGFloat)?
        for id in ControlStripLayout.orderedIDs {
            guard let spot = calibration.working[id] else { continue }
            let frame = viewRect(fromDesign: spot.rect)
            guard frame.contains(point), frame.width > 1, frame.height > 1 else { continue }
            let area = frame.width * frame.height
            if best == nil || area < best!.1 {
                best = (id, area)
            }
        }
        return best?.0
    }

    private func resizeHandle(in frame: CGRect) -> CGRect {
        CGRect(
            x: frame.maxX - handleSize,
            y: frame.maxY - handleSize,
            width: handleSize,
            height: handleSize
        )
    }

    private func handleKey(_ event: NSEvent) -> Bool {
        let flags = event.modifierFlags.intersection(.deviceIndependentFlagsMask)
        let chars = event.charactersIgnoringModifiers ?? ""

        if chars == "`" || chars == "~" || event.keyCode == 53 {
            onClose?()
            return true
        }

        if flags.contains(.command) { return false }

        let step: CGFloat = flags.contains(.shift) ? 10 : 1
        let option = flags.contains(.option)

        switch event.keyCode {
        case 123:
            if option { calibration.resize(dWidth: -step, dHeight: 0) }
            else { calibration.nudge(dx: -step, dy: 0) }
        case 124:
            if option { calibration.resize(dWidth: step, dHeight: 0) }
            else { calibration.nudge(dx: step, dy: 0) }
        case 125:
            if option { calibration.resize(dWidth: 0, dHeight: step) }
            else { calibration.nudge(dx: 0, dy: step) }
        case 126:
            if option { calibration.resize(dWidth: 0, dHeight: -step) }
            else { calibration.nudge(dx: 0, dy: -step) }
        case 48:
            calibration.selectNext(reverse: flags.contains(.shift))
        default:
            switch chars.lowercased() {
            case "c":
                calibration.showCenters.toggle()
            case "=", "+":
                zoom(by: 1.25, anchor: CGPoint(x: bounds.midX, y: bounds.midY))
            case "-", "_":
                zoom(by: 0.8, anchor: CGPoint(x: bounds.midX, y: bounds.midY))
            case "0":
                userScale = 1
                pan = .zero
            case "p":
                copySwiftDumpToPasteboard()
            case "r":
                if flags.contains(.shift) {
                    calibration.resetAll()
                } else {
                    calibration.resetSelected()
                }
            default:
                return false
            }
        }
        needsDisplay = true
        return true
    }

    /// Keep the design point under `anchor` fixed while changing `userScale`.
    private func zoom(by factor: CGFloat, anchor: CGPoint) {
        guard factor > 0, factor.isFinite else { return }
        let before = designPoint(fromView: anchor)
        let next = min(maxUserScale, max(minUserScale, userScale * factor))
        guard abs(next - userScale) > 0.0001 else { return }
        userScale = next
        let design = calibration.designSize
        let scale = fitScale() * userScale
        let centeredX = (bounds.width - design.width * scale) / 2
        let centeredY = (bounds.height - design.height * scale) / 2
        pan.x = anchor.x - before.x * scale - centeredX
        pan.y = anchor.y - before.y * scale - centeredY
        clampPan()
        needsDisplay = true
    }

    /// Leave a sliver of the plate on screen so a zoom can't lose it.
    private func clampPan() {
        let design = calibration.designSize
        guard design.width > 0, design.height > 0, bounds.width > 0, bounds.height > 0 else { return }
        let scale = fitScale() * userScale
        let w = design.width * scale
        let h = design.height * scale
        let margin: CGFloat = 48
        let centeredX = (bounds.width - w) / 2
        let centeredY = (bounds.height - h) / 2
        let minPanX = margin - w - centeredX
        let maxPanX = bounds.width - margin - centeredX
        let minPanY = margin - h - centeredY
        let maxPanY = bounds.height - margin - centeredY
        pan.x = minPanX <= maxPanX ? min(max(pan.x, minPanX), maxPanX) : 0
        pan.y = minPanY <= maxPanY ? min(max(pan.y, minPanY), maxPanY) : 0
    }

    private func copySwiftDumpToPasteboard() {
        let dump = calibration.swiftSourceDump()
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(dump, forType: .string)
        NSLog("[BananaPeel] Calibrated layout copied to pasteboard:\n%@", dump)
    }
}
