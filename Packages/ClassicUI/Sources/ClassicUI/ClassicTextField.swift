import AppKit

/// Native `NSTextField` with a Platinum inset well. Editing stays AppKit.
public final class ClassicTextField: NSTextField {
    public init(placeholder: String = "") {
        super.init(frame: .zero)
        cell = ClassicTextFieldCell(textCell: "")
        isBezeled = true
        isEditable = true
        isSelectable = true
        isBordered = false
        drawsBackground = false
        stringValue = ""
        font = ClassicTypography.standard.body
        textColor = ClassicColors.standard.bodyText
        focusRingType = .exterior
        placeholderString = placeholder.isEmpty ? nil : placeholder
        translatesAutoresizingMaskIntoConstraints = false
        heightAnchor.constraint(equalToConstant: ClassicMetrics.standard.fieldHeight).isActive = true
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }
}

public final class ClassicSecureTextField: NSSecureTextField {
    public init(placeholder: String = "") {
        super.init(frame: .zero)
        cell = ClassicSecureFieldCell(textCell: "")
        isBezeled = true
        isEditable = true
        isSelectable = true
        isBordered = false
        drawsBackground = false
        stringValue = ""
        font = ClassicTypography.standard.body
        textColor = ClassicColors.standard.bodyText
        focusRingType = .exterior
        placeholderString = placeholder.isEmpty ? nil : placeholder
        translatesAutoresizingMaskIntoConstraints = false
        heightAnchor.constraint(equalToConstant: ClassicMetrics.standard.fieldHeight).isActive = true
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }
}

final class ClassicTextFieldCell: NSTextFieldCell {
    override init(textCell string: String) {
        super.init(textCell: string)
        isBezeled = true
        wraps = false
        isScrollable = true
        font = ClassicTypography.standard.body
        stringValue = string
    }

    required init(coder: NSCoder) {
        super.init(coder: coder)
    }

    override func draw(withFrame cellFrame: NSRect, in controlView: NSView) {
        ClassicBezel.drawInsetWell(
            in: cellFrame,
            enabled: isEnabled,
            flipped: controlView.isFlipped,
            colors: ClassicColors.standard
        )
        drawInterior(withFrame: titleRect(forBounds: cellFrame), in: controlView)
    }

    override func titleRect(forBounds rect: NSRect) -> NSRect {
        ClassicTextLayout.titleRect(forBounds: rect, font: font, flipped: true)
    }

    override func drawingRect(forBounds rect: NSRect) -> NSRect {
        titleRect(forBounds: rect)
    }

    override func edit(withFrame rect: NSRect, in controlView: NSView, editor textObj: NSText, delegate: Any?, event: NSEvent?) {
        super.edit(withFrame: titleRect(forBounds: rect), in: controlView, editor: textObj, delegate: delegate, event: event)
    }

    override func select(withFrame rect: NSRect, in controlView: NSView, editor textObj: NSText, delegate: Any?, start selStart: Int, length selLength: Int) {
        super.select(withFrame: titleRect(forBounds: rect), in: controlView, editor: textObj, delegate: delegate, start: selStart, length: selLength)
    }
}

final class ClassicSecureFieldCell: NSSecureTextFieldCell {
    override init(textCell string: String) {
        super.init(textCell: string)
        isBezeled = true
        wraps = false
        isScrollable = true
        font = ClassicTypography.standard.body
        stringValue = string
    }

    required init(coder: NSCoder) {
        super.init(coder: coder)
    }

    override func draw(withFrame cellFrame: NSRect, in controlView: NSView) {
        ClassicBezel.drawInsetWell(
            in: cellFrame,
            enabled: isEnabled,
            flipped: controlView.isFlipped,
            colors: ClassicColors.standard
        )
        drawInterior(withFrame: titleRect(forBounds: cellFrame), in: controlView)
    }

    override func titleRect(forBounds rect: NSRect) -> NSRect {
        ClassicTextLayout.titleRect(forBounds: rect, font: font, flipped: true)
    }

    override func drawingRect(forBounds rect: NSRect) -> NSRect {
        titleRect(forBounds: rect)
    }
}

enum ClassicTextLayout {
    static func titleRect(forBounds rect: NSRect, font: NSFont?, flipped: Bool) -> NSRect {
        _ = flipped
        let font = font ?? ClassicTypography.standard.body
        var inner = rect.insetBy(dx: 6, dy: 2)
        let lineHeight = ceil(font.ascender - font.descender) + 2
        if inner.height > lineHeight {
            inner.origin.y += ((inner.height - lineHeight) / 2).rounded(.down)
            inner.size.height = lineHeight
        }
        return inner.integral
    }
}
