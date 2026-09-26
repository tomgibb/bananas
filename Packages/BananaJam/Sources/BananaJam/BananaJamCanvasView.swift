import AppKit

/// Scales the full 1518×1036 instrument composition uniformly into the host viewport.
final class BananaJamCanvasView: NSView {
    private let faceplateImage: NSImage?
    let calibration = BananaJamCalibration()
    var onInstrumentChange: ((BananaJamState) -> Void)?

    var instrumentState = BananaJamState.default {
        didSet {
            needsDisplay = true
            if !suppressInstrumentNotify {
                onInstrumentChange?(instrumentState)
            }
        }
    }

    /// Updates playhead without re-notifying the audio/persist pipeline.
    func setPlayheadStep(_ step: Int?) {
        guard instrumentState.playheadStep != step else { return }
        suppressInstrumentNotify = true
        instrumentState.playheadStep = step
        suppressInstrumentNotify = false
    }

    private var suppressInstrumentNotify = false

    /// Design-space rect of the last draw (for hit-testing / calibration).
    private(set) var contentRectInView = CGRect.zero
    private(set) var contentScale: CGFloat = 1

    private enum DragSession {
        case none
        case tempo
        case swing
        case slider(BananaJamInteraction.Target)
        case keyboard
        case stepPaint(row: Int, paint: PaintSound)
        case playPause
        case memoryIn
        case memoryOut
    }

    private var drag: DragSession = .none
    /// Monophonic stack of Mac-keyboard notes. The last entry is the one sounding.
    private var heldComputerNotes: [Int] = []
    private var lastPaintedCell: (row: Int, step: Int)?
    private var playPausePressed = false {
        didSet { if oldValue != playPausePressed { needsDisplay = true } }
    }
    private var memoryInPressed = false {
        didSet { if oldValue != memoryInPressed { needsDisplay = true } }
    }
    private var memoryOutPressed = false {
        didSet { if oldValue != memoryOutPressed { needsDisplay = true } }
    }

    override var isFlipped: Bool { true }
    override var isOpaque: Bool { true }
    override var acceptsFirstResponder: Bool { true }

    init(faceplate: NSImage?) {
        self.faceplateImage = faceplate
        super.init(frame: .zero)
        wantsLayer = false
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        window?.makeFirstResponder(self)
    }

    override func draw(_ dirtyRect: NSRect) {
        NSColor.black.setFill()
        bounds.fill()

        let design = BananaJamLayout.designSize
        guard design.width > 0, design.height > 0, bounds.width > 0, bounds.height > 0 else { return }

        let scale = min(bounds.width / design.width, bounds.height / design.height)
        let drawSize = CGSize(width: design.width * scale, height: design.height * scale)
        let origin = CGPoint(
            x: ((bounds.width - drawSize.width) * 0.5).rounded(.down),
            y: ((bounds.height - drawSize.height) * 0.5).rounded(.down)
        )
        let dest = CGRect(origin: origin, size: drawSize)
        contentScale = scale
        contentRectInView = dest

        if let faceplateImage {
            faceplateImage.draw(
                in: dest,
                from: .zero,
                operation: .copy,
                fraction: 1,
                respectFlipped: true,
                hints: [.interpolation: NSImageInterpolation.high]
            )
        }

        NSGraphicsContext.saveGraphicsState()
        let transform = NSAffineTransform()
        transform.translateX(by: dest.minX, yBy: dest.minY)
        transform.scale(by: scale)
        transform.concat()
        BananaJamComposer.draw(
            state: instrumentState,
            playPausePressed: playPausePressed,
            memoryInPressed: memoryInPressed,
            memoryOutPressed: memoryOutPressed,
            controls: calibration.isEnabled ? calibration.working : BananaJamLayout.controls,
            in: CGRect(origin: .zero, size: design)
        )
        NSGraphicsContext.restoreGraphicsState()

        if calibration.isEnabled {
            drawCalibrationOverlays()
            drawCalibrationHUD()
        }
    }

    override func layout() {
        super.layout()
        needsDisplay = true
    }

    // MARK: - Coordinate mapping

    func designPoint(fromView point: CGPoint) -> CGPoint? {
        guard contentScale > 0, contentRectInView.contains(point) else { return nil }
        return CGPoint(
            x: (point.x - contentRectInView.minX) / contentScale,
            y: (point.y - contentRectInView.minY) / contentScale
        )
    }

    func viewRect(fromDesign rect: CGRect) -> CGRect {
        CGRect(
            x: contentRectInView.minX + rect.minX * contentScale,
            y: contentRectInView.minY + rect.minY * contentScale,
            width: rect.width * contentScale,
            height: rect.height * contentScale
        )
    }

    // MARK: - Mouse

    override func mouseDown(with event: NSEvent) {
        window?.makeFirstResponder(self)
        let point = convert(event.locationInWindow, from: nil)
        guard let design = designPoint(fromView: point) else { return }

        if calibration.isEnabled {
            calibration.select(atDesignPoint: design)
            needsDisplay = true
            return
        }

        guard let target = BananaJamInteraction.hitTest(design) else { return }
        handleMouseDown(target: target, design: design, event: event)
    }

    override func mouseDragged(with event: NSEvent) {
        guard !calibration.isEnabled else { return }
        let point = convert(event.locationInWindow, from: nil)
        guard let design = designPoint(fromView: point) else { return }
        handleMouseDragged(design: design)
    }

    override func mouseUp(with event: NSEvent) {
        switch drag {
        case .keyboard:
            restoreComputerKeyboardNote()
        case .playPause:
            let point = convert(event.locationInWindow, from: nil)
            let stillInside: Bool = {
                guard let design = designPoint(fromView: point) else { return false }
                return BananaJamLayout.control(.playPause).rect.contains(design)
            }()
            if stillInside {
                var state = instrumentState
                state.isPlaying.toggle()
                instrumentState = state
            }
            playPausePressed = false
        case .memoryIn:
            let point = convert(event.locationInWindow, from: nil)
            let stillInside: Bool = {
                guard let design = designPoint(fromView: point) else { return false }
                return BananaJamLayout.control(.memoryIn).rect.contains(design)
            }()
            if stillInside {
                var state = instrumentState
                state.savePatternMemory()
                instrumentState = state
            }
            memoryInPressed = false
        case .memoryOut:
            let point = convert(event.locationInWindow, from: nil)
            let stillInside: Bool = {
                guard let design = designPoint(fromView: point) else { return false }
                return BananaJamLayout.control(.memoryOut).rect.contains(design)
            }()
            if stillInside {
                var state = instrumentState
                state.recallPatternMemory()
                instrumentState = state
            }
            memoryOutPressed = false
        default:
            break
        }
        drag = .none
        lastPaintedCell = nil
    }

    override func mouseMoved(with event: NSEvent) {
        // Tracking area keeps the view ready for scroll-wheel targeting.
    }

    override func scrollWheel(with event: NSEvent) {
        guard !calibration.isEnabled else {
            super.scrollWheel(with: event)
            return
        }
        let point = convert(event.locationInWindow, from: nil)
        guard let design = designPoint(fromView: point),
              let target = BananaJamInteraction.hitTest(design)
        else {
            super.scrollWheel(with: event)
            return
        }

        let delta = Double(event.scrollingDeltaY != 0 ? event.scrollingDeltaY : event.scrollingDeltaX)
        guard abs(delta) > 0.01 else { return }
        let step = delta > 0 ? -0.04 : 0.04

        var state = instrumentState
        switch target {
        case .tempo:
            if event.modifierFlags.contains(.option) {
                let t = (state.swing - 0.50) / 0.16 + step
                BananaJamInteraction.applySwing(normalized: t, to: &state)
            } else {
                BananaJamInteraction.applyTempo(normalized: state.tempoNormalized + step, to: &state)
            }
        case .wave, .tune, .cutoff, .volume:
            let current: Double = {
                switch target {
                case .wave: return state.waveNormalized
                case .tune: return state.tuneNormalized
                case .cutoff: return state.cutoff
                case .volume: return state.masterVolume
                default: return 0
                }
            }()
            BananaJamInteraction.applyHorizontalSlider(target, normalized: current + step, to: &state)
        default:
            super.scrollWheel(with: event)
            return
        }
        instrumentState = state
    }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        trackingAreas.forEach(removeTrackingArea)
        addTrackingArea(NSTrackingArea(
            rect: bounds,
            options: [.activeInKeyWindow, .mouseMoved, .inVisibleRect],
            owner: self,
            userInfo: nil
        ))
    }

    private func handleMouseDown(target: BananaJamInteraction.Target, design: CGPoint, event: NSEvent) {
        var state = instrumentState
        switch target {
        case .abWell(let row):
            // Set by side — left = A, right = B. Never toggle through the other paint.
            let well = BananaJamLayout.control(
                [.bassWell, .snareWell, .hhWell, .effectWell][row]
            ).rect
            state.lanes[row].paintSound = design.x < well.midX ? .a : .b
            instrumentState = state

        case .step(let row, let step):
            let paint = state.lanes[row].paintSound
            state.lanes[row].steps[step] = BananaJamInteraction.paintStep(
                state.lanes[row].steps[step],
                with: paint
            )
            instrumentState = state
            drag = .stepPaint(row: row, paint: paint)
            lastPaintedCell = (row, step)

        case .rowButton(let row):
            state.lanes[row].fx = state.lanes[row].fx.next
            instrumentState = state

        case .fxSwitch(let sw):
            state.fx.toggle(sw)
            instrumentState = state

        case .playPause:
            guard state.isPoweredOn else { return }
            playPausePressed = true
            drag = .playPause

        case .memoryIn:
            memoryInPressed = true
            drag = .memoryIn

        case .memoryOut:
            memoryOutPressed = true
            drag = .memoryOut

        case .tempo:
            if event.modifierFlags.contains(.option) {
                drag = .swing
                BananaJamInteraction.applySwing(
                    normalized: BananaJamInteraction.verticalNormalized(
                        point: design,
                        in: BananaJamLayout.control(.tempo).rect
                    ),
                    to: &state
                )
            } else {
                drag = .tempo
                BananaJamInteraction.applyTempo(
                    normalized: BananaJamInteraction.verticalNormalized(
                        point: design,
                        in: BananaJamLayout.control(.tempo).rect
                    ),
                    to: &state
                )
            }
            instrumentState = state

        case .wave, .tune, .cutoff, .volume:
            drag = .slider(target)
            if let id = BananaJamInteraction.controlID(for: target) {
                let n = BananaJamInteraction.horizontalNormalized(
                    point: design,
                    in: BananaJamLayout.control(id).rect
                )
                BananaJamInteraction.applyHorizontalSlider(target, normalized: n, to: &state)
                instrumentState = state
            }

        case .powerLamp, .powerSwitch:
            state.isPoweredOn.toggle()
            if !state.isPoweredOn {
                state.isPlaying = false
                state.pressedKeyIndex = nil
            } else if let note = heldComputerNotes.last {
                state.pressedKeyIndex = note
            }
            instrumentState = state

        case .keyboard(let note):
            guard state.isPoweredOn else { return }
            state.pressedKeyIndex = note
            instrumentState = state
            drag = .keyboard
        }
    }

    private func handleMouseDragged(design: CGPoint) {
        var state = instrumentState
        switch drag {
        case .none:
            return

        case .playPause:
            playPausePressed = BananaJamLayout.control(.playPause).rect.contains(design)

        case .memoryIn:
            memoryInPressed = BananaJamLayout.control(.memoryIn).rect.contains(design)

        case .memoryOut:
            memoryOutPressed = BananaJamLayout.control(.memoryOut).rect.contains(design)

        case .tempo:
            BananaJamInteraction.applyTempo(
                normalized: BananaJamInteraction.verticalNormalized(
                    point: design,
                    in: BananaJamLayout.control(.tempo).rect
                ),
                to: &state
            )
            instrumentState = state

        case .swing:
            BananaJamInteraction.applySwing(
                normalized: BananaJamInteraction.verticalNormalized(
                    point: design,
                    in: BananaJamLayout.control(.tempo).rect
                ),
                to: &state
            )
            instrumentState = state

        case .slider(let target):
            guard let id = BananaJamInteraction.controlID(for: target) else { return }
            let n = BananaJamInteraction.horizontalNormalized(
                point: design,
                in: BananaJamLayout.control(id).rect
            )
            BananaJamInteraction.applyHorizontalSlider(target, normalized: n, to: &state)
            instrumentState = state

        case .keyboard:
            if let hit = BananaJamInteraction.hitTest(design), case .keyboard(let note) = hit {
                if state.pressedKeyIndex != note {
                    state.pressedKeyIndex = note
                    instrumentState = state
                }
            }

        case .stepPaint(let row, let paint):
            let bay = BananaJamLayout.control(.sequencerBay).rect
            for step in 0..<16 {
                let cell = BananaJamGeometry.stepPadRect(row: row, step: step, bay: bay)
                guard cell.contains(design) else { continue }
                if lastPaintedCell?.row == row, lastPaintedCell?.step == step { return }
                // Drag paint: force to paint color (don't toggle off mid-drag).
                state.lanes[row].steps[step] = paint == .a ? .a : .b
                lastPaintedCell = (row, step)
                instrumentState = state
                return
            }
        }
    }

    // MARK: - Keys

    override func keyDown(with event: NSEvent) {
        let flags = event.modifierFlags.intersection(.deviceIndependentFlagsMask)
        let chars = event.charactersIgnoringModifiers ?? ""

        if chars == "`" || chars == "~" {
            calibration.isEnabled.toggle()
            if calibration.isEnabled {
                releaseAllComputerKeys()
            }
            needsDisplay = true
            return
        }

        if !calibration.isEnabled,
           !flags.contains(.command),
           !flags.contains(.control),
           let note = BananaJamComputerKeyboard.noteIndex(forKeyCode: event.keyCode) {
            if !event.isARepeat {
                pressComputerNote(note)
            }
            return
        }

        guard calibration.isEnabled else {
            super.keyDown(with: event)
            return
        }

        if flags.contains(.command) {
            super.keyDown(with: event)
            return
        }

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
            case "p":
                copySwiftDumpToPasteboard()
            case "r":
                if flags.contains(.shift) {
                    calibration.resetAll()
                } else {
                    calibration.resetSelected()
                }
            default:
                super.keyDown(with: event)
                return
            }
        }
        needsDisplay = true
    }

    override func keyUp(with event: NSEvent) {
        guard !calibration.isEnabled,
              let note = BananaJamComputerKeyboard.noteIndex(forKeyCode: event.keyCode)
        else {
            super.keyUp(with: event)
            return
        }
        releaseComputerNote(note)
    }

    override func resignFirstResponder() -> Bool {
        releaseAllComputerKeys()
        return super.resignFirstResponder()
    }

    private func pressComputerNote(_ note: Int) {
        heldComputerNotes.removeAll { $0 == note }
        heldComputerNotes.append(note)
        guard instrumentState.isPoweredOn else { return }
        guard instrumentState.pressedKeyIndex != note else { return }
        instrumentState.pressedKeyIndex = note
    }

    private func releaseComputerNote(_ note: Int) {
        heldComputerNotes.removeAll { $0 == note }
        if case .keyboard = drag { return }
        restoreComputerKeyboardNote()
    }

    private func releaseAllComputerKeys() {
        heldComputerNotes.removeAll()
        if case .keyboard = drag { return }
        restoreComputerKeyboardNote()
    }

    /// Lights the newest held Mac key, or clears the keyboard when none are held.
    private func restoreComputerKeyboardNote() {
        let next: Int? = instrumentState.isPoweredOn ? heldComputerNotes.last : nil
        guard instrumentState.pressedKeyIndex != next else { return }
        instrumentState.pressedKeyIndex = next
    }

    private func copySwiftDumpToPasteboard() {
        let dump = calibration.swiftSourceDump()
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(dump, forType: .string)
        NSLog("[BananaJam] Calibrated layout copied to pasteboard:\n%@", dump)
    }

    // MARK: - Overlay drawing

    private func drawCalibrationOverlays() {
        for id in BananaJamLayout.orderedIDs {
            guard let control = calibration.working[id] else { continue }
            let selected = id == calibration.selectedID

            let frame = viewRect(fromDesign: control.rect)
            let color = selected
                ? NSColor.systemYellow.withAlphaComponent(0.95)
                : NSColor.cyan.withAlphaComponent(0.75)
            stroke(frame, color: color, lineWidth: selected ? 2 : 1)

            if calibration.showCenters {
                drawCrosshair(at: CGPoint(x: frame.midX, y: frame.midY), color: color)
            }

            drawLabel(id.displayName, in: frame, selected: selected)
        }
    }

    private func stroke(_ rect: CGRect, color: NSColor, lineWidth: CGFloat) {
        let path = NSBezierPath(rect: rect.insetBy(dx: 0.5, dy: 0.5))
        path.lineWidth = lineWidth
        color.setStroke()
        path.stroke()
    }

    private func drawCrosshair(at point: CGPoint, color: NSColor) {
        let arm: CGFloat = 6
        let path = NSBezierPath()
        path.move(to: CGPoint(x: point.x - arm, y: point.y))
        path.line(to: CGPoint(x: point.x + arm, y: point.y))
        path.move(to: CGPoint(x: point.x, y: point.y - arm))
        path.line(to: CGPoint(x: point.x, y: point.y + arm))
        path.lineWidth = 1
        color.setStroke()
        path.stroke()
    }

    private func drawLabel(_ text: String, in rect: CGRect, selected: Bool) {
        let attrs: [NSAttributedString.Key: Any] = [
            .font: NSFont.monospacedSystemFont(ofSize: 9, weight: selected ? .bold : .regular),
            .foregroundColor: selected ? NSColor.systemYellow : NSColor.cyan.withAlphaComponent(0.9),
        ]
        let size = text.size(withAttributes: attrs)
        let origin = CGPoint(x: rect.minX + 3, y: rect.minY + 2)
        let bg = CGRect(x: origin.x - 1, y: origin.y - 1, width: size.width + 4, height: size.height + 2)
        NSColor.black.withAlphaComponent(0.55).setFill()
        bg.fill()
        text.draw(at: origin, withAttributes: attrs)
    }

    private func drawCalibrationHUD() {
        let lines = calibration.readoutLines()
        let font = NSFont.monospacedSystemFont(ofSize: 11, weight: .medium)
        let attrs: [NSAttributedString.Key: Any] = [
            .font: font,
            .foregroundColor: NSColor.white,
        ]
        let lineHeight = font.ascender - font.descender + 4
        let padding: CGFloat = 8
        let maxWidth = lines.map { $0.size(withAttributes: attrs).width }.max() ?? 0
        let box = CGRect(
            x: contentRectInView.minX + 8,
            y: contentRectInView.minY + 8,
            width: maxWidth + padding * 2,
            height: CGFloat(lines.count) * lineHeight + padding * 2
        )
        NSColor.black.withAlphaComponent(0.72).setFill()
        NSBezierPath(roundedRect: box, xRadius: 4, yRadius: 4).fill()

        var y = box.minY + padding
        for line in lines {
            line.draw(at: CGPoint(x: box.minX + padding, y: y), withAttributes: attrs)
            y += lineHeight
        }
    }
}
