import AppKit

/// `NSTextView` for Classic chrome. Uses normal outline-font smoothing (Charcoal).
public final class ClassicTextView: NSTextView {
    public override init(frame frameRect: NSRect, textContainer container: NSTextContainer?) {
        super.init(frame: frameRect, textContainer: container)
        wantsLayer = false
        allowsUndo = true
    }

    public override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        wantsLayer = false
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }
}
