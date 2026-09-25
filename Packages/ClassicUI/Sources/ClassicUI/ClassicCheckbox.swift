import AppKit

/// Platinum checkbox: same inset well as text fields, Charcoal label, hugs the title.
public final class ClassicCheckbox: NSButton {
    public init(title: String) {
        super.init(frame: .zero)
        cell = ClassicCheckboxCell(textCell: "")
        setButtonType(.switch)
        isBordered = false
        bezelStyle = .shadowlessSquare
        self.title = title
        font = ClassicTypography.standard.body
        imagePosition = .imageLeft
        focusRingType = .none
        translatesAutoresizingMaskIntoConstraints = false
        setContentHuggingPriority(.required, for: .horizontal)
        setContentHuggingPriority(.required, for: .vertical)
        setContentCompressionResistancePriority(.required, for: .horizontal)
        setContentCompressionResistancePriority(.required, for: .vertical)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    public override var font: NSFont? {
        didSet { invalidateIntrinsicContentSize() }
    }

    public override var intrinsicContentSize: NSSize {
        ClassicMetrics.standard.sizeOfCheckbox(
            title: title,
            font: font ?? ClassicTypography.standard.body
        )
    }

    public override func acceptsFirstMouse(for event: NSEvent?) -> Bool {
        true
    }
}

final class ClassicCheckboxCell: NSButtonCell {
    override init(textCell string: String) {
        super.init(textCell: string)
        isBordered = false
        bezelStyle = .shadowlessSquare
    }

    required init(coder: NSCoder) {
        super.init(coder: coder)
    }

    override var cellSize: NSSize {
        let font = (controlView as? NSButton)?.font ?? ClassicTypography.standard.body
        return ClassicMetrics.standard.sizeOfCheckbox(title: title, font: font)
    }

    override func draw(withFrame cellFrame: NSRect, in controlView: NSView) {
        let metrics = ClassicMetrics.standard
        let colors = ClassicColors.standard
        let font = (controlView as? NSButton)?.font ?? ClassicTypography.standard.body
        let box = NSRect(
            x: cellFrame.minX.rounded(.down),
            y: (cellFrame.midY - metrics.checkboxSize / 2).rounded(.down),
            width: metrics.checkboxSize,
            height: metrics.checkboxSize
        )
        ClassicBezel.drawInsetWell(
            in: box,
            enabled: isEnabled,
            flipped: controlView.isFlipped,
            colors: colors
        )
        if state == .on {
            drawCheck(in: box.insetBy(dx: 2, dy: 2), flipped: controlView.isFlipped, color: colors.bodyText)
        }
        let labelRect = NSRect(
            x: box.maxX + metrics.spacingSmall,
            y: cellFrame.minY,
            width: max(0, cellFrame.maxX - box.maxX - metrics.spacingSmall),
            height: cellFrame.height
        )
        let color = isEnabled ? colors.bodyText : colors.disabledText
        let origin = ClassicDrawing.originForCapCenteredText(
            title,
            font: font,
            in: labelRect
        )
        let textOrigin = NSPoint(x: labelRect.minX.rounded(.down), y: origin.y)
        ClassicDrawing.drawPixelString(
            title,
            at: textOrigin,
            attributes: [
                .font: font,
                .foregroundColor: color,
            ],
            in: controlView
        )
    }

    private func drawCheck(in rect: NSRect, flipped: Bool, color: NSColor) {
        color.setStroke()
        let path = NSBezierPath()
        path.lineWidth = 1.5
        path.lineCapStyle = .square
        if flipped {
            path.move(to: NSPoint(x: rect.minX + 1, y: rect.midY))
            path.line(to: NSPoint(x: rect.midX - 0.5, y: rect.maxY - 1.5))
            path.line(to: NSPoint(x: rect.maxX - 1, y: rect.minY + 1.5))
        } else {
            path.move(to: NSPoint(x: rect.minX + 1, y: rect.midY))
            path.line(to: NSPoint(x: rect.midX - 0.5, y: rect.minY + 1.5))
            path.line(to: NSPoint(x: rect.maxX - 1, y: rect.maxY - 1.5))
        }
        path.stroke()
    }
}

/// Determinate Platinum progress bar. Same inset well as fields.
public final class ClassicProgressBar: NSView {
    public var progress: CGFloat = 0 {
        didSet { needsDisplay = true }
    }

    public override var isFlipped: Bool { true }
    public override var isOpaque: Bool { false }

    public init() {
        super.init(frame: .zero)
        translatesAutoresizingMaskIntoConstraints = false
        heightAnchor.constraint(equalToConstant: ClassicMetrics.standard.progressHeight).isActive = true
        setContentHuggingPriority(.defaultLow, for: .horizontal)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    public override func draw(_ dirtyRect: NSRect) {
        let colors = ClassicColors.standard
        let inset = ClassicMetrics.standard.wellInset
        ClassicBezel.drawInsetWell(in: bounds, enabled: true, flipped: isFlipped, colors: colors)
        let inner = bounds.insetBy(dx: inset, dy: inset).integral
        let width = max(0, (inner.width * min(1, max(0, progress))).rounded(.down))
        guard width > 0 else { return }
        colors.accent.setFill()
        var x = inner.minX
        let stripe: CGFloat = 6
        while x < inner.minX + width {
            let slice = min(stripe, inner.minX + width - x)
            NSRect(x: x, y: inner.minY, width: slice, height: inner.height).fill()
            x += stripe * 2
        }
    }
}
