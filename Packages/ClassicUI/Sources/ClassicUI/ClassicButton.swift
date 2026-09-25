import AppKit

/// Platinum text button. Matches the HTML `.action` control: Charcoal 14,
/// `#DDD` face, 6px radius, 3×8 padding, 58px min width.
public final class ClassicButton: NSButton {
    /// When true, `state == .on` draws the pressed face (latched toggles).
    public var showsToggleState = false {
        didSet { needsDisplay = true }
    }

    public init(title: String, keyEquivalent: String = "") {
        super.init(frame: .zero)
        cell = ClassicButtonCell(textCell: title)
        self.title = title
        self.keyEquivalent = keyEquivalent
        bezelStyle = .shadowlessSquare
        isBordered = false
        alignment = .center
        font = ClassicTypography.standard.button
        focusRingType = .none
        setButtonType(.momentaryPushIn)
        translatesAutoresizingMaskIntoConstraints = false
        setContentHuggingPriority(.required, for: .horizontal)
        setContentHuggingPriority(.required, for: .vertical)
        setContentCompressionResistancePriority(.required, for: .horizontal)
        setContentCompressionResistancePriority(.required, for: .vertical)
    }

    public override var alignmentRectInsets: NSEdgeInsets { .init() }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    public override var intrinsicContentSize: NSSize {
        ClassicMetrics.standard.pushButtonSize(title: title, isDefault: showsDefaultRing)
    }

    public override var title: String {
        get { super.title }
        set {
            super.title = newValue
            invalidateIntrinsicContentSize()
        }
    }

    public override var keyEquivalent: String {
        get { super.keyEquivalent }
        set {
            super.keyEquivalent = newValue
            invalidateIntrinsicContentSize()
        }
    }

    public override var state: NSControl.StateValue {
        get { super.state }
        set {
            super.state = newValue
            if showsToggleState { needsDisplay = true }
        }
    }

    public override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        invalidateIntrinsicContentSize()
    }

    public override func acceptsFirstMouse(for event: NSEvent?) -> Bool {
        true
    }

    var showsDefaultRing: Bool {
        keyEquivalent == "\r" || window?.defaultButtonCell === cell
    }
}

final class ClassicButtonCell: NSButtonCell {
    override init(textCell string: String) {
        super.init(textCell: string)
        alignment = .center
        isBordered = false
        bezelStyle = .shadowlessSquare
    }

    required init(coder: NSCoder) {
        super.init(coder: coder)
        alignment = .center
    }

    override var cellSize: NSSize {
        ClassicMetrics.standard.pushButtonSize(title: title, isDefault: showsDefaultRing)
    }

    override func cellSize(forBounds bounds: NSRect) -> NSSize {
        _ = bounds
        return cellSize
    }

    override func draw(withFrame cellFrame: NSRect, in controlView: NSView) {
        drawBezel(withFrame: cellFrame, in: controlView)
        _ = drawTitle(attributedTitle, withFrame: cellFrame, in: controlView)
    }

    override func drawBezel(withFrame frame: NSRect, in controlView: NSView) {
        let toggle = (controlView as? ClassicButton)?.showsToggleState == true && state == .on
        ClassicBezel.drawPushButton(
            in: frame,
            pressed: isHighlighted || toggle,
            enabled: isEnabled,
            isDefault: showsDefaultRing,
            flipped: controlView.isFlipped,
            colors: ClassicColors.standard
        )
    }

    override func drawTitle(_ title: NSAttributedString, withFrame frame: NSRect, in controlView: NSView) -> NSRect {
        let color = isEnabled ? ClassicColors.rgb(0, 0, 0) : ClassicColors.rgb(128, 128, 128)
        let font = ClassicTypography.standard.button
        let attributes: [NSAttributedString.Key: Any] = [
            .font: font,
            .foregroundColor: color,
        ]
        let text = title.string
        let size = text.size(withAttributes: attributes)
        var face = ClassicMetrics.standard.pushButtonContentRect(forFace: faceRect(for: frame))
        if face.width < size.width || face.height < size.height {
            face = faceRect(for: frame).insetBy(dx: 3, dy: 2)
        }
        let toggle = (controlView as? ClassicButton)?.showsToggleState == true && state == .on
        if isHighlighted || toggle {
            face.origin.x += 1
            face.origin.y += controlView.isFlipped ? 1 : -1
        }
        let origin = ClassicDrawing.originForCapCenteredText(text, font: font, in: face)
        ClassicDrawing.drawPixelString(text, at: origin, attributes: attributes, in: controlView)
        return NSRect(origin: origin, size: size)
    }

    private var showsDefaultRing: Bool {
        if let button = controlView as? ClassicButton {
            return button.showsDefaultRing
        }
        if (controlView as? NSButton)?.keyEquivalent == "\r" {
            return true
        }
        return controlView?.window?.defaultButtonCell === self
    }

    private func faceRect(for rect: NSRect) -> NSRect {
        let ring = showsDefaultRing ? ClassicMetrics.standard.defaultRing : 0
        return rect.integral.insetBy(dx: ring, dy: ring)
    }
}
