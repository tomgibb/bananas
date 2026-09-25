import AppKit

/// Square Platinum icon button. Same bezel as `ClassicButton`, image only.
public final class ClassicIconButton: NSButton {
    /// When true, `state == .on` draws the pressed face (shuffle / playlist toggles).
    public var showsToggleState = false

    public init(symbolName: String, toolTip: String = "") {
        super.init(frame: .zero)
        cell = ClassicIconButtonCell()
        image = Self.symbol(symbolName)
        imagePosition = .imageOnly
        isBordered = false
        bezelStyle = .shadowlessSquare
        focusRingType = .none
        setButtonType(.momentaryPushIn)
        self.toolTip = toolTip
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

    public override var intrinsicContentSize: NSSize {
        let side = ClassicMetrics.standard.buttonFaceHeight
        return NSSize(width: side, height: side)
    }

    public func setSymbol(_ name: String) {
        image = Self.symbol(name)
        needsDisplay = true
    }

    public override func acceptsFirstMouse(for event: NSEvent?) -> Bool {
        true
    }

    private static func symbol(_ name: String) -> NSImage {
        let config = NSImage.SymbolConfiguration(pointSize: 11, weight: .medium)
        return NSImage(systemSymbolName: name, accessibilityDescription: name)?
            .withSymbolConfiguration(config) ?? NSImage()
    }
}

final class ClassicIconButtonCell: NSButtonCell {
    override init(imageCell image: NSImage?) {
        super.init(imageCell: image)
        isBordered = false
        bezelStyle = .shadowlessSquare
    }

    override init(textCell string: String) {
        super.init(textCell: string)
        isBordered = false
        bezelStyle = .shadowlessSquare
    }

    required init(coder: NSCoder) {
        super.init(coder: coder)
        isBordered = false
        bezelStyle = .shadowlessSquare
    }

    override var cellSize: NSSize {
        let side = ClassicMetrics.standard.buttonFaceHeight
        return NSSize(width: side, height: side)
    }

    override func cellSize(forBounds bounds: NSRect) -> NSSize {
        _ = bounds
        return cellSize
    }

    override func draw(withFrame cellFrame: NSRect, in controlView: NSView) {
        let toggle = (controlView as? ClassicIconButton)?.showsToggleState == true && state == .on
        let pressed = isHighlighted || toggle
        ClassicBezel.drawPushButton(
            in: cellFrame,
            pressed: pressed,
            enabled: isEnabled,
            isDefault: false,
            flipped: controlView.isFlipped,
            colors: ClassicColors.standard
        )
        guard let image else { return }
        var face = cellFrame.integral.insetBy(dx: 3, dy: 3)
        if pressed {
            face.origin.x += 1
            face.origin.y += controlView.isFlipped ? 1 : -1
        }
        let tint: NSColor
        if toggle {
            tint = ClassicColors.standard.highlight
        } else {
            tint = isEnabled ? ClassicColors.standard.bodyText : ClassicColors.standard.disabledText
        }
        let size = NSSize(width: 11, height: 11)
        let rect = NSRect(
            x: face.midX - size.width / 2,
            y: face.midY - size.height / 2,
            width: size.width,
            height: size.height
        )
        Self.tinted(image, tint: tint, size: size).draw(
            in: rect,
            from: .zero,
            operation: .sourceOver,
            fraction: 1,
            respectFlipped: true,
            hints: nil
        )
    }

    private static func tinted(_ image: NSImage, tint: NSColor, size: NSSize) -> NSImage {
        let output = NSImage(size: size)
        output.lockFocus()
        let rect = NSRect(origin: .zero, size: size)
        image.draw(in: rect, from: .zero, operation: .sourceOver, fraction: 1)
        tint.set()
        rect.fill(using: .sourceAtop)
        output.unlockFocus()
        return output
    }
}
