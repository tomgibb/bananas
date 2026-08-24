import AppKit

public final class ClassicSeparator: NSView {
    public init() {
        super.init(frame: .zero)
        translatesAutoresizingMaskIntoConstraints = false
        heightAnchor.constraint(equalToConstant: ClassicMetrics.standard.separatorThickness).isActive = true
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    public override var isOpaque: Bool { false }

    public override func draw(_ dirtyRect: NSRect) {
        ClassicBezel.drawGroove(in: bounds, flipped: isFlipped, colors: ClassicColors.standard)
    }
}
