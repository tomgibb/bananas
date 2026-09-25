import AppKit

/// Native `NSTextField` with a Platinum inset well. Editing stays AppKit.
public final class ClassicTextField: NSTextField {
    /// Extra space between glyphs (AppKit kern / tracking), in points.
    public var letterSpacing: CGFloat = 0 {
        didSet {
            needsDisplay = true
            ClassicTextLayout.syncEditor(of: self)
        }
    }

    public init(placeholder: String = "") {
        super.init(frame: .zero)
        cell = ClassicTextFieldCell(textCell: "")
        ClassicTextLayout.applyControlDefaults(self, placeholder: placeholder)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    public override func draw(_ dirtyRect: NSRect) {
        ClassicTextLayout.drawField(self, bullets: false)
    }

    public override func layout() {
        super.layout()
        ClassicTextLayout.syncEditor(of: self)
    }

    public override func becomeFirstResponder() -> Bool {
        let ok = super.becomeFirstResponder()
        ClassicTextLayout.syncEditor(of: self)
        return ok
    }
}

public final class ClassicSecureTextField: NSSecureTextField {
    public init(placeholder: String = "") {
        super.init(frame: .zero)
        cell = ClassicSecureFieldCell(textCell: "")
        ClassicTextLayout.applyControlDefaults(self, placeholder: placeholder)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    public override func draw(_ dirtyRect: NSRect) {
        ClassicTextLayout.drawField(self, bullets: true)
    }

    public override func layout() {
        super.layout()
        ClassicTextLayout.syncEditor(of: self)
    }

    public override func becomeFirstResponder() -> Bool {
        let ok = super.becomeFirstResponder()
        ClassicTextLayout.syncEditor(of: self)
        return ok
    }
}

final class ClassicTextFieldCell: NSTextFieldCell {
    override init(textCell string: String) {
        super.init(textCell: string)
        ClassicTextLayout.applyCellDefaults(self, string: string)
    }

    required init(coder: NSCoder) {
        super.init(coder: coder)
    }

    override func draw(withFrame cellFrame: NSRect, in controlView: NSView) {}
    override func drawInterior(withFrame cellFrame: NSRect, in controlView: NSView) {}

    override func titleRect(forBounds rect: NSRect) -> NSRect {
        ClassicTextLayout.contentRect(forBounds: rect)
    }

    /// AppKit’s field editor fills this rect. Padding is inset *inside* the editor,
    /// not a smaller frame — shrinking the frame is undone on focus.
    override func drawingRect(forBounds rect: NSRect) -> NSRect {
        rect
    }

    override func edit(
        withFrame rect: NSRect,
        in controlView: NSView,
        editor textObj: NSText,
        delegate: Any?,
        event: NSEvent?
    ) {
        super.edit(withFrame: rect, in: controlView, editor: textObj, delegate: delegate, event: event)
        ClassicTextLayout.syncEditor(in: controlView)
    }

    override func select(
        withFrame rect: NSRect,
        in controlView: NSView,
        editor textObj: NSText,
        delegate: Any?,
        start selStart: Int,
        length selLength: Int
    ) {
        super.select(
            withFrame: rect,
            in: controlView,
            editor: textObj,
            delegate: delegate,
            start: selStart,
            length: selLength
        )
        ClassicTextLayout.syncEditor(in: controlView)
    }

    override func setUpFieldEditorAttributes(_ textObj: NSText) -> NSText {
        let spacing = (controlView as? ClassicTextField)?.letterSpacing ?? 0
        return ClassicTextLayout.configureFieldEditor(
            super.setUpFieldEditorAttributes(textObj),
            font: font,
            color: textColor,
            letterSpacing: spacing
        )
    }
}

final class ClassicSecureFieldCell: NSSecureTextFieldCell {
    override init(textCell string: String) {
        super.init(textCell: string)
        ClassicTextLayout.applyCellDefaults(self, string: string)
    }

    required init(coder: NSCoder) {
        super.init(coder: coder)
    }

    override func draw(withFrame cellFrame: NSRect, in controlView: NSView) {}
    override func drawInterior(withFrame cellFrame: NSRect, in controlView: NSView) {}

    override func titleRect(forBounds rect: NSRect) -> NSRect {
        ClassicTextLayout.contentRect(forBounds: rect)
    }

    override func drawingRect(forBounds rect: NSRect) -> NSRect {
        rect
    }

    override func edit(
        withFrame rect: NSRect,
        in controlView: NSView,
        editor textObj: NSText,
        delegate: Any?,
        event: NSEvent?
    ) {
        super.edit(withFrame: rect, in: controlView, editor: textObj, delegate: delegate, event: event)
        ClassicTextLayout.syncEditor(in: controlView)
    }

    override func select(
        withFrame rect: NSRect,
        in controlView: NSView,
        editor textObj: NSText,
        delegate: Any?,
        start selStart: Int,
        length selLength: Int
    ) {
        super.select(
            withFrame: rect,
            in: controlView,
            editor: textObj,
            delegate: delegate,
            start: selStart,
            length: selLength
        )
        ClassicTextLayout.syncEditor(in: controlView)
    }

    override func setUpFieldEditorAttributes(_ textObj: NSText) -> NSText {
        ClassicTextLayout.configureFieldEditor(
            super.setUpFieldEditorAttributes(textObj),
            font: font,
            color: textColor
        )
    }
}

enum ClassicTextLayout {
    static var pad: CGFloat { ClassicMetrics.standard.fieldInset }

    /// Idle glyphs and the editor’s text box. Focus does not change this.
    static func contentRect(forBounds rect: NSRect) -> NSRect {
        rect.insetBy(dx: pad, dy: pad).integral
    }

    static func applyControlDefaults(_ field: NSTextField, placeholder: String) {
        field.isBezeled = false
        field.isEditable = true
        field.isSelectable = true
        field.isBordered = false
        field.drawsBackground = false
        field.usesSingleLineMode = true
        field.alignment = .left
        field.lineBreakMode = .byClipping
        field.stringValue = ""
        field.font = ClassicTypography.standard.body
        field.textColor = ClassicColors.standard.bodyText
        field.focusRingType = .none
        field.placeholderString = placeholder.isEmpty ? nil : placeholder
        field.translatesAutoresizingMaskIntoConstraints = false
        field.heightAnchor.constraint(equalToConstant: ClassicMetrics.standard.fittedFieldHeight).isActive = true
        field.setContentHuggingPriority(.defaultLow, for: .horizontal)
        field.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
    }

    static func applyCellDefaults(_ cell: NSTextFieldCell, string: String) {
        cell.isBezeled = false
        cell.isBordered = false
        cell.isScrollable = true
        cell.wraps = false
        cell.usesSingleLineMode = true
        cell.alignment = .left
        cell.lineBreakMode = .byClipping
        cell.font = ClassicTypography.standard.body
        cell.stringValue = string
    }

    static func drawField(_ field: NSTextField, bullets: Bool) {
        drawWell(field.bounds, enabled: field.isEnabled, in: field)
        guard field.currentEditor() == nil else { return }
        let text = bullets
            ? String(repeating: "\u{2022}", count: field.stringValue.count)
            : field.stringValue
        drawInterior(
            text: text,
            placeholder: field.placeholderString,
            font: field.font,
            color: field.textColor,
            letterSpacing: (field as? ClassicTextField)?.letterSpacing ?? 0,
            in: field.bounds,
            flipped: field.isFlipped,
            controlView: field
        )
    }

    static func drawWell(_ cellFrame: NSRect, enabled: Bool, in controlView: NSView) {
        ClassicBezel.drawInsetWell(
            in: cellFrame,
            enabled: enabled,
            flipped: controlView.isFlipped,
            colors: ClassicColors.standard
        )
    }

    static func drawInterior(
        text: String,
        placeholder: String?,
        font: NSFont?,
        color: NSColor?,
        letterSpacing: CGFloat = 0,
        in rect: NSRect,
        flipped: Bool,
        controlView: NSView
    ) {
        let isPlaceholder = text.isEmpty
        let display = isPlaceholder ? (placeholder ?? "") : text
        guard !display.isEmpty else { return }
        let font = font ?? ClassicTypography.standard.body
        let color = isPlaceholder
            ? ClassicColors.standard.disabledText
            : (color ?? ClassicColors.standard.bodyText)
        var attributes: [NSAttributedString.Key: Any] = [
            .font: font,
            .foregroundColor: color,
        ]
        if letterSpacing != 0 {
            attributes[.kern] = letterSpacing
        }
        let drawRect = contentRect(forBounds: rect)
        ClassicDrawing.drawPixelString(
            display,
            in: drawRect,
            options: [.usesLineFragmentOrigin, .truncatesLastVisibleLine],
            attributes: attributes,
            in: controlView
        )
        _ = flipped
    }

    static func configureFieldEditor(
        _ editor: NSText,
        font: NSFont?,
        color: NSColor?,
        letterSpacing: CGFloat = 0
    ) -> NSText {
        if let textView = editor as? NSTextView {
            applyEditorChrome(textView)
            if let font {
                textView.font = font
            }
            if let color {
                textView.textColor = color
            }
            applyLetterSpacing(letterSpacing, to: textView)
        }
        return editor
    }

    static func applyLetterSpacing(_ spacing: CGFloat, to textView: NSTextView) {
        var typing = textView.typingAttributes
        if spacing == 0 {
            typing.removeValue(forKey: .kern)
        } else {
            typing[.kern] = spacing
        }
        textView.typingAttributes = typing
        guard let storage = textView.textStorage else { return }
        let full = NSRange(location: 0, length: storage.length)
        guard full.length > 0 else { return }
        if spacing == 0 {
            storage.removeAttribute(.kern, range: full)
        } else {
            storage.addAttribute(.kern, value: spacing, range: full)
        }
    }

    /// Text box in field coordinates — idle `contentRect`, or the editor’s padded interior.
    static func textRect(in field: NSTextField) -> NSRect {
        guard let editor = field.currentEditor() else {
            return contentRect(forBounds: field.bounds)
        }
        return textRect(of: editor, in: field)
    }

    static func syncEditor(in controlView: NSView) {
        guard let field = controlView as? NSTextField else { return }
        syncEditor(of: field)
    }

    static func syncEditor(of field: NSTextField) {
        guard let editor = field.currentEditor() else { return }
        applyPadding(editor, in: field)
        if let textView = editor as? NSTextView {
            applyLetterSpacing((field as? ClassicTextField)?.letterSpacing ?? 0, to: textView)
        }
    }

    /// Keep the editor as large as AppKit wants. Put `fieldInset` inside it so that
    /// when AppKit resets `editor.frame` to the full well, padding does not vanish.
    static func applyPadding(_ editor: NSText, in field: NSTextField) {
        let desired = contentRect(forBounds: field.bounds)
        guard let textView = editor as? NSTextView else {
            if let parent = editor.superview {
                editor.frame = field.convert(desired, to: parent)
            }
            return
        }
        applyEditorChrome(textView)
        let local = field.convert(desired, to: textView)
        let dx = max(0, (local.minX - textView.bounds.minX).rounded(.down))
        let dy = max(0, (local.minY - textView.bounds.minY).rounded(.down))
        textView.textContainerInset = NSSize(width: dx, height: dy)
    }

    private static func applyEditorChrome(_ textView: NSTextView) {
        textView.textContainer?.lineFragmentPadding = 0
        textView.textContainer?.maximumNumberOfLines = 1
        textView.textContainer?.lineBreakMode = .byClipping
        textView.textContainer?.heightTracksTextView = false
        textView.isVerticallyResizable = false
        textView.drawsBackground = false
        textView.isRichText = false
        textView.focusRingType = .none
    }

    private static func textRect(of editor: NSText, in field: NSTextField) -> NSRect {
        guard let textView = editor as? NSTextView else {
            return field.convert(editor.bounds, from: editor)
        }
        let extraX = textView.textContainerInset.width + (textView.textContainer?.lineFragmentPadding ?? 0)
        let extraY = textView.textContainerInset.height
        let inner = textView.bounds.insetBy(dx: extraX, dy: extraY)
        return field.convert(inner, from: textView)
    }
}
