import AppKit

/// Platinum horizontal slider (recessed track + shield thumb).
public final class ClassicSlider: NSControl {
    public var minValue: Double = 0 {
        didSet { needsDisplay = true }
    }

    public var maxValue: Double = 1 {
        didSet { needsDisplay = true }
    }

    public var doubleValueStorage: Double = 0

    public override var doubleValue: Double {
        get { doubleValueStorage }
        set {
            doubleValueStorage = clamped(newValue)
            needsDisplay = true
        }
    }

    public override var isFlipped: Bool { true }

    private var tracking = false

    public override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        translatesAutoresizingMaskIntoConstraints = false
        isEnabled = true
        focusRingType = .none
        setContentHuggingPriority(.defaultLow, for: .horizontal)
        setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        heightAnchor.constraint(equalToConstant: ClassicMetrics.standard.sliderHeight).isActive = true
    }

    public convenience init() {
        self.init(frame: .zero)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    public override var intrinsicContentSize: NSSize {
        NSSize(width: NSView.noIntrinsicMetric, height: ClassicMetrics.standard.sliderHeight)
    }

    public override func draw(_ dirtyRect: NSRect) {
        let colors = ClassicColors.standard
        let metrics = ClassicMetrics.standard
        let thumbW = metrics.sliderThumbWidth
        let thumbH = metrics.sliderThumbHeight
        // Thin recessed groove through the upper shield body.
        let trackHeight: CGFloat = 3
        let trackY = ((thumbH * 0.38) - trackHeight / 2).rounded(.down)
        let track = NSRect(
            x: thumbW / 2,
            y: max(0, trackY),
            width: max(0, bounds.width - thumbW),
            height: trackHeight
        ).integral

        colors.shadow.setFill()
        track.fill()
        colors.windowBorder.setFill()
        NSRect(x: track.minX, y: track.midY.rounded(.down), width: track.width, height: 1).fill()
        colors.highlight.setFill()
        NSRect(x: track.minX, y: track.maxY - 1, width: track.width, height: 1).fill()
        colors.windowBorder.setFill()
        NSRect(x: track.minX, y: track.minY, width: track.width, height: 1).fill()
        NSRect(x: track.minX, y: track.minY, width: 1, height: track.height).fill()
        NSRect(x: track.maxX - 1, y: track.minY, width: 1, height: track.height).fill()

        let filledWidth = track.width * CGFloat(normalized)
        if filledWidth > 1 {
            colors.accent.setFill()
            NSRect(
                x: track.minX + 1,
                y: track.minY + 1,
                width: filledWidth - 1,
                height: max(1, track.height - 2)
            ).fill()
        }

        let thumbRect = NSRect(
            x: (thumbCenterX(in: track) - thumbW / 2).rounded(.down),
            y: 0,
            width: thumbW,
            height: thumbH
        )
        drawShieldThumb(in: thumbRect)
    }

    /// Compact down-pointing shield thumb (~11×13).
    private func drawShieldThumb(in rect: NSRect) {
        let fill = tracking ? ClassicColors.rgb(110, 108, 200) : ClassicColors.rgb(128, 127, 226)
        let light = ClassicColors.rgb(186, 184, 242)
        let dark = ClassicColors.rgb(96, 94, 180)
        let ridgeDark = ClassicColors.rgb(72, 70, 150)
        let ridgeLight = ClassicColors.rgb(210, 208, 240)
        let border = ClassicColors.standard.windowBorder

        let path = shieldPath(in: rect.insetBy(dx: 0.5, dy: 0.5))
        fill.setFill()
        path.fill()

        light.setStroke()
        let hi = NSBezierPath()
        hi.move(to: NSPoint(x: rect.minX + 1.5, y: rect.minY + rect.height * 0.45))
        hi.line(to: NSPoint(x: rect.minX + 1.5, y: rect.minY + 1.5))
        hi.line(to: NSPoint(x: rect.maxX - 2.5, y: rect.minY + 1.5))
        hi.lineWidth = 1
        hi.stroke()
        dark.setStroke()
        let sh = NSBezierPath()
        sh.move(to: NSPoint(x: rect.maxX - 1.5, y: rect.minY + 2))
        sh.line(to: NSPoint(x: rect.maxX - 1.5, y: rect.minY + rect.height * 0.45))
        sh.line(to: NSPoint(x: rect.midX, y: rect.maxY - 2))
        sh.lineWidth = 1
        sh.stroke()

        // Three 1×5 grip bars.
        let ridgeTop = rect.minY + 3
        let ridgeHeight: CGFloat = 5
        let centers: [CGFloat] = [
            rect.minX + 3.5,
            rect.midX,
            rect.maxX - 3.5,
        ]
        for center in centers {
            let x = (center - 0.5).rounded(.down)
            ridgeDark.setFill()
            NSRect(x: x, y: ridgeTop, width: 1, height: ridgeHeight).fill()
            ridgeLight.setFill()
            NSRect(x: x, y: ridgeTop, width: 1, height: 1).fill()
        }

        border.setStroke()
        path.lineWidth = 1
        path.stroke()
    }

    private func shieldPath(in rect: NSRect) -> NSBezierPath {
        let path = NSBezierPath()
        let left = rect.minX
        let right = rect.maxX
        let top = rect.minY
        let bottom = rect.maxY
        let shoulder = top + rect.height * 0.55
        path.move(to: NSPoint(x: left + 1, y: top))
        path.line(to: NSPoint(x: right - 1, y: top))
        path.line(to: NSPoint(x: right, y: top + 1))
        path.line(to: NSPoint(x: right, y: shoulder))
        path.line(to: NSPoint(x: rect.midX, y: bottom))
        path.line(to: NSPoint(x: left, y: shoulder))
        path.line(to: NSPoint(x: left, y: top + 1))
        path.close()
        return path
    }

    public override func mouseDown(with event: NSEvent) {
        guard isEnabled else { return }
        tracking = true
        update(from: event)
        needsDisplay = true
    }

    public override func mouseDragged(with event: NSEvent) {
        guard tracking else { return }
        update(from: event)
    }

    public override func mouseUp(with event: NSEvent) {
        guard tracking else { return }
        update(from: event)
        tracking = false
        needsDisplay = true
    }

    private func update(from event: NSEvent) {
        let point = convert(event.locationInWindow, from: nil)
        let thumbWidth = ClassicMetrics.standard.sliderThumbWidth
        let trackWidth = max(1, bounds.width - thumbWidth)
        let x = point.x - thumbWidth / 2
        let normalized = min(1, max(0, Double(x / trackWidth)))
        doubleValueStorage = minValue + (maxValue - minValue) * normalized
        needsDisplay = true
        sendAction(action, to: target)
    }

    private var normalized: Double {
        let span = maxValue - minValue
        guard span > 0 else { return 0 }
        return (doubleValueStorage - minValue) / span
    }

    private func thumbCenterX(in track: NSRect) -> CGFloat {
        track.minX + track.width * CGFloat(normalized)
    }

    private func clamped(_ value: Double) -> Double {
        min(maxValue, max(minValue, value))
    }
}
