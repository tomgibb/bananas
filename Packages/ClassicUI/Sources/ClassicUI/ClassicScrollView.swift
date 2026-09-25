import AppKit

/// Scroll view in a Platinum inset well. Legacy bars, not overlay Aqua.
public final class ClassicScrollView: NSScrollView {
    public override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        borderType = .noBorder
        drawsBackground = false
        hasVerticalScroller = true
        hasHorizontalScroller = false
        autohidesScrollers = false
        scrollerStyle = .legacy
        scrollerKnobStyle = .dark
        focusRingType = .none
        translatesAutoresizingMaskIntoConstraints = false
        contentView.drawsBackground = true
        contentView.backgroundColor = ClassicColors.standard.controlBackground
        automaticallyAdjustsContentInsets = false
        let inset = ClassicMetrics.standard.wellInset
        contentInsets = NSEdgeInsets(top: inset, left: inset, bottom: inset, right: inset)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    public override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        scrollerStyle = .legacy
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
