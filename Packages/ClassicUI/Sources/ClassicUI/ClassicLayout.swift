import AppKit

/// Dialog and document layout from the Mac OS 9 kit. Screens should not invent padding.
///
/// Fill the dialog: fields, labels, scroll views, button *rows*.
/// Hug content: `ClassicButton`, `ClassicCheckbox`.
public enum ClassicLayout {
    public static func paintWindowBackground(_ view: NSView) {
        view.wantsLayer = true
        view.layer?.backgroundColor = ClassicColors.standard.windowBackground.cgColor
    }

    public static func stack(_ views: [NSView]) -> NSStackView {
        let stack = NSStackView(views: views)
        stack.orientation = .vertical
        stack.alignment = .leading
        stack.spacing = ClassicMetrics.standard.stackSpacing
        stack.translatesAutoresizingMaskIntoConstraints = false
        stack.setContentHuggingPriority(.required, for: .vertical)
        return stack
    }

    public static func install(_ stack: NSStackView, in view: NSView, inset: CGFloat? = nil) {
        let inset = inset ?? ClassicMetrics.standard.dialogInset
        view.addSubview(stack)
        var constraints: [NSLayoutConstraint] = [
            stack.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: inset),
            stack.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -inset),
            stack.topAnchor.constraint(equalTo: view.topAnchor, constant: inset),
            stack.bottomAnchor.constraint(equalTo: view.bottomAnchor, constant: -inset),
        ]
        for arranged in stack.arrangedSubviews where !hugsWidth(arranged) {
            constraints.append(arranged.widthAnchor.constraint(equalTo: stack.widthAnchor))
        }
        NSLayoutConstraint.activate(constraints)
    }

    public static func installDialog(_ rows: [NSView], in view: NSView) {
        paintWindowBackground(view)
        install(stack(rows), in: view)
    }

    public static func hugsWidth(_ view: NSView) -> Bool {
        view is ClassicButton || view is ClassicCheckbox || view is ClassicIconButton
    }

    public static func pinContent(
        _ content: NSView,
        in view: NSView,
        inset: CGFloat? = nil,
        bottomExtra: CGFloat = 0
    ) {
        let inset = inset ?? ClassicMetrics.standard.contentInset
        content.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(content)
        NSLayoutConstraint.activate([
            content.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: inset),
            content.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -inset),
            content.topAnchor.constraint(equalTo: view.topAnchor, constant: inset),
            content.bottomAnchor.constraint(equalTo: view.bottomAnchor, constant: -(inset + bottomExtra)),
        ])
    }

    public static func labeledField(_ title: String, _ field: NSView) -> NSView {
        let caption = label(title)
        let stack = NSStackView(views: [caption, field])
        stack.orientation = .vertical
        stack.alignment = .leading
        stack.spacing = ClassicMetrics.standard.labelSpacing
        stack.translatesAutoresizingMaskIntoConstraints = false
        field.widthAnchor.constraint(equalTo: stack.widthAnchor).isActive = true
        return stack
    }

    public static func label(_ text: String) -> NSTextField {
        ClassicLabel(text)
    }

    public static func wrappingLabel(_ text: String) -> NSTextField {
        let field = ClassicLabel(text)
        field.lineBreakMode = .byWordWrapping
        field.maximumNumberOfLines = 0
        field.usesSingleLineMode = false
        field.setContentCompressionResistancePriority(.required, for: .vertical)
        let metrics = ClassicMetrics.standard
        field.preferredMaxLayoutWidth = metrics.dialogWidth - metrics.dialogInset * 2
        return field
    }

    public static func errorLabel() -> NSTextField {
        let field = wrappingLabel("")
        field.textColor = ClassicColors.standard.errorText
        field.isHidden = true
        return field
    }

    public static func buttonRow(secondary: NSButton?, primary: NSButton) -> NSView {
        let spacer = NSView()
        spacer.setContentHuggingPriority(.defaultLow, for: .horizontal)
        spacer.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        var views: [NSView] = [spacer]
        if let secondary {
            views.append(secondary)
        }
        views.append(primary)
        let row = NSStackView(views: views)
        row.orientation = .horizontal
        row.alignment = .centerY
        row.spacing = ClassicMetrics.standard.buttonGap
        row.translatesAutoresizingMaskIntoConstraints = false
        row.setHuggingPriority(.defaultLow, for: .horizontal)
        row.setContentHuggingPriority(.defaultLow, for: .horizontal)
        row.identifier = NSUserInterfaceItemIdentifier("classic-button-row")
        return row
    }
}

public final class ClassicLabel: NSTextField {
    /// When true, draws with AA off (only for true pixel fonts like Geneva).
    /// Charcoal is an outline face — leave this false so it smooths normally.
    public var usesCrispText = false {
        didSet { needsDisplay = true }
    }

    /// Extra space between glyphs (AppKit kern), in points.
    public var letterSpacing: CGFloat = 0 {
        didSet { refreshTextAttributes() }
    }

    public init(_ text: String) {
        super.init(frame: .zero)
        cell = ClassicLabelCell(textCell: text)
        stringValue = text
        isEditable = false
        isSelectable = false
        isBezeled = false
        isBordered = false
        drawsBackground = false
        wantsLayer = false
        font = ClassicTypography.standard.body
        textColor = ClassicColors.standard.bodyText
        lineBreakMode = .byTruncatingTail
        maximumNumberOfLines = 1
        usesSingleLineMode = true
        translatesAutoresizingMaskIntoConstraints = false
        setContentHuggingPriority(.defaultHigh, for: .vertical)
        setContentHuggingPriority(.defaultLow, for: .horizontal)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    public override var font: NSFont? {
        get { super.font }
        set {
            super.font = newValue
            refreshTextAttributes()
        }
    }

    public override var textColor: NSColor? {
        get { super.textColor }
        set {
            super.textColor = newValue
            refreshTextAttributes()
        }
    }

    public override var stringValue: String {
        get { super.stringValue }
        set {
            super.stringValue = newValue
            refreshTextAttributes()
        }
    }

    public override func draw(_ dirtyRect: NSRect) {
        if usesCrispText {
            ClassicLabelDrawing.draw(self)
        } else {
            super.draw(dirtyRect)
        }
    }

    private func refreshTextAttributes() {
        guard !usesCrispText else {
            needsDisplay = true
            return
        }
        let font = font ?? ClassicTypography.standard.body
        let color = textColor ?? ClassicColors.standard.bodyText
        var attributes: [NSAttributedString.Key: Any] = [
            .font: font,
            .foregroundColor: color,
        ]
        if letterSpacing != 0 {
            attributes[.kern] = letterSpacing
        }
        attributedStringValue = NSAttributedString(string: stringValue, attributes: attributes)
    }
}

final class ClassicLabelCell: NSTextFieldCell {
    override func draw(withFrame cellFrame: NSRect, in controlView: NSView) {
        if let label = controlView as? ClassicLabel, label.usesCrispText {
            return
        }
        super.draw(withFrame: cellFrame, in: controlView)
    }

    override func drawInterior(withFrame cellFrame: NSRect, in controlView: NSView) {
        if let label = controlView as? ClassicLabel, label.usesCrispText {
            return
        }
        super.drawInterior(withFrame: cellFrame, in: controlView)
    }
}

enum ClassicLabelDrawing {
    static func draw(_ field: ClassicLabel) {
        let text = field.stringValue
        guard !text.isEmpty else { return }
        let font = field.font ?? ClassicTypography.standard.body
        let color = field.textColor ?? ClassicColors.standard.bodyText
        let attributes: [NSAttributedString.Key: Any] = {
            var attrs: [NSAttributedString.Key: Any] = [
                .font: font,
                .foregroundColor: color,
            ]
            if field.letterSpacing != 0 {
                attrs[.kern] = field.letterSpacing
            }
            return attrs
        }()
        let singleLine = field.maximumNumberOfLines == 1
        let drawBody = {
            if singleLine {
                let drawn = fittingString(
                    text,
                    attributes: attributes,
                    maxWidth: field.bounds.width,
                    mode: field.lineBreakMode
                )
                let origin = NSPoint(
                    x: ClassicDrawing.pixelAligned(0, in: field),
                    y: ClassicDrawing.pixelAligned(
                        ClassicDrawing.capCenteredDrawY(font: font, in: field.bounds),
                        in: field
                    )
                )
                ClassicDrawing.drawPixelString(drawn, at: origin, attributes: attributes, in: field)
            } else {
                var rect = field.bounds
                rect.origin.x = ClassicDrawing.pixelAligned(rect.origin.x, in: field)
                rect.origin.y = ClassicDrawing.pixelAligned(rect.origin.y, in: field)
                ClassicDrawing.drawPixelString(
                    text,
                    in: rect,
                    options: [.usesLineFragmentOrigin, .usesFontLeading, .truncatesLastVisibleLine],
                    attributes: attributes,
                    in: field
                )
            }
        }
        if field.usesCrispText {
            ClassicDrawing.withCrispText(drawBody)
        } else {
            drawBody()
        }
    }

    private static func fittingString(
        _ string: String,
        attributes: [NSAttributedString.Key: Any],
        maxWidth: CGFloat,
        mode: NSLineBreakMode
    ) -> String {
        let full = string as NSString
        if full.size(withAttributes: attributes).width <= maxWidth {
            return string
        }
        let ellipsis = "…"
        let ellipsisWidth = (ellipsis as NSString).size(withAttributes: attributes).width
        guard maxWidth > ellipsisWidth else { return ellipsis }

        switch mode {
        case .byTruncatingHead:
            return truncated(string, attributes: attributes, maxWidth: maxWidth, ellipsis: ellipsis, head: true)
        case .byTruncatingMiddle:
            return middleTruncated(string, attributes: attributes, maxWidth: maxWidth, ellipsis: ellipsis)
        default:
            return truncated(string, attributes: attributes, maxWidth: maxWidth, ellipsis: ellipsis, head: false)
        }
    }

    private static func truncated(
        _ string: String,
        attributes: [NSAttributedString.Key: Any],
        maxWidth: CGFloat,
        ellipsis: String,
        head: Bool
    ) -> String {
        var low = 0
        var high = string.count
        var best = ellipsis
        while low <= high {
            let mid = (low + high) / 2
            let candidate: String
            if head {
                let start = string.index(string.endIndex, offsetBy: -mid)
                candidate = ellipsis + String(string[start...])
            } else {
                let end = string.index(string.startIndex, offsetBy: mid)
                candidate = String(string[..<end]) + ellipsis
            }
            if (candidate as NSString).size(withAttributes: attributes).width <= maxWidth {
                best = candidate
                low = mid + 1
            } else {
                high = mid - 1
            }
        }
        return best
    }

    private static func middleTruncated(
        _ string: String,
        attributes: [NSAttributedString.Key: Any],
        maxWidth: CGFloat,
        ellipsis: String
    ) -> String {
        guard !string.isEmpty else { return ellipsis }
        var low = 0
        var high = string.count
        var best = ellipsis
        while low <= high {
            let keep = (low + high) / 2
            let headLen = keep / 2
            let tailLen = keep - headLen
            let headEnd = string.index(string.startIndex, offsetBy: headLen)
            let tailStart = string.index(string.endIndex, offsetBy: -tailLen)
            let candidate = String(string[..<headEnd]) + ellipsis + String(string[tailStart...])
            if (candidate as NSString).size(withAttributes: attributes).width <= maxWidth {
                best = candidate
                low = keep + 1
            } else {
                high = keep - 1
            }
        }
        return best
    }
}
