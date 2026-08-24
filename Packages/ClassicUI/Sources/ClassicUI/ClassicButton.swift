import AppKit

/// Native `NSButton` with Platinum push-button chrome.
public final class ClassicButton: NSButton {
    public init(title: String, keyEquivalent: String = "") {
        super.init(frame: .zero)
        cell = ClassicButtonCell(textCell: title)
        self.title = title
        self.keyEquivalent = keyEquivalent
        bezelStyle = .shadowlessSquare
        isBordered = true
        alignment = .center
        font = ClassicTypography.standard.body
        focusRingType = .exterior
        setButtonType(.momentaryPushIn)
        translatesAutoresizingMaskIntoConstraints = false
        heightAnchor.constraint(equalToConstant: ClassicMetrics.standard.buttonHeight).isActive = true
        widthAnchor.constraint(greaterThanOrEqualToConstant: 80).isActive = true
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }
}

final class ClassicButtonCell: NSButtonCell {
    override init(textCell string: String) {
        super.init(textCell: string)
        alignment = .center
        isBordered = true
        bezelStyle = .shadowlessSquare
    }

    required init(coder: NSCoder) {
        super.init(coder: coder)
        alignment = .center
    }

    override func draw(withFrame cellFrame: NSRect, in controlView: NSView) {
        drawBezel(withFrame: cellFrame, in: controlView)
        _ = drawTitle(attributedTitle, withFrame: cellFrame, in: controlView)
    }

    override func drawBezel(withFrame frame: NSRect, in controlView: NSView) {
        ClassicBezel.drawPushButton(
            in: frame,
            pressed: isHighlighted,
            enabled: isEnabled,
            isDefault: isDefaultButton(in: controlView),
            flipped: controlView.isFlipped,
            colors: ClassicColors.standard
        )
    }

    override func drawTitle(_ title: NSAttributedString, withFrame frame: NSRect, in controlView: NSView) -> NSRect {
        let color = isEnabled ? ClassicColors.standard.bodyText : ClassicColors.standard.disabledText
        let attributes: [NSAttributedString.Key: Any] = [
            .font: ClassicTypography.standard.body,
            .foregroundColor: color,
        ]
        let text = title.string
        let size = text.size(withAttributes: attributes)
        var face = faceRect(for: frame, in: controlView)
        if isHighlighted {
            face.origin.x += 1
            face.origin.y += controlView.isFlipped ? 1 : -1
        }
        let origin = NSPoint(
            x: (face.midX - size.width / 2).rounded(.down),
            y: (face.midY - size.height / 2).rounded(.down)
        )
        ClassicDrawing.withCrispText {
            text.draw(at: origin, withAttributes: attributes)
        }
        return NSRect(origin: origin, size: size)
    }

    private func isDefaultButton(in controlView: NSView) -> Bool {
        controlView.window?.defaultButtonCell === self
    }

    private func faceRect(for rect: NSRect, in controlView: NSView) -> NSRect {
        var face = rect.integral
        if isDefaultButton(in: controlView) {
            face = face.insetBy(dx: 2, dy: 2)
        }
        return face
    }
}
