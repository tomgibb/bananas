import AppKit

/// Scroll view in a Platinum inset well. Scrolling stays native.
public final class ClassicScrollView: NSScrollView {
    public override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        borderType = .noBorder
        drawsBackground = false
        hasVerticalScroller = true
        hasHorizontalScroller = false
        autohidesScrollers = true
        focusRingType = .exterior
        translatesAutoresizingMaskIntoConstraints = false
        contentView.drawsBackground = true
        contentView.backgroundColor = ClassicColors.standard.controlBackground
        automaticallyAdjustsContentInsets = false
        contentInsets = NSEdgeInsets(top: 2, left: 2, bottom: 2, right: 2)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    public override func draw(_ dirtyRect: NSRect) {
        ClassicBezel.drawInsetWell(
            in: bounds,
            enabled: true,
            flipped: isFlipped,
            colors: ClassicColors.standard
        )
    }
}
