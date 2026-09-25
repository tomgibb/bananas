import AppKit

/// Multiline Platinum text well — same inset chrome as `ClassicTextField`.
///
/// Figma “Text field/Default/Large” used for Bio: white fill, black outline,
/// outer highlight/shadow, 5px content inset. Not a `ClassicScrollView`
/// (that control’s clip view paints over the well stroke).
public final class ClassicMultilineField: NSView {
    public let textView: NSTextView
    private let scrollView: NSScrollView

    public var string: String {
        get { textView.string }
        set { textView.string = newValue }
    }

    public var font: NSFont? {
        get { textView.font }
        set {
            textView.font = newValue
            needsDisplay = true
        }
    }

    public init(
        string: String = "",
        font: NSFont = ClassicTypography.genevaExact(ofSize: 22),
        height: CGFloat = 57
    ) {
        let text = ClassicTextView()
        text.string = string
        text.isRichText = false
        text.allowsUndo = true
        text.isVerticallyResizable = true
        text.isHorizontallyResizable = false
        text.autoresizingMask = [.width]
        text.textContainer?.containerSize = NSSize(width: 0, height: CGFloat.greatestFiniteMagnitude)
        text.textContainer?.widthTracksTextView = true
        text.textContainer?.lineFragmentPadding = 0
        text.minSize = NSSize(width: 0, height: 0)
        text.maxSize = NSSize(width: CGFloat.greatestFiniteMagnitude, height: CGFloat.greatestFiniteMagnitude)
        text.drawsBackground = false
        text.font = font
        text.textColor = ClassicColors.standard.bodyText
        text.insertionPointColor = ClassicColors.standard.bodyText
        text.textContainerInset = .zero
        text.focusRingType = .none
        self.textView = text

        let scroll = NSScrollView()
        scroll.borderType = .noBorder
        scroll.drawsBackground = false
        scroll.hasVerticalScroller = true
        scroll.hasHorizontalScroller = false
        scroll.autohidesScrollers = true
        scroll.scrollerStyle = .legacy
        scroll.scrollerKnobStyle = .dark
        scroll.focusRingType = .none
        scroll.documentView = text
        scroll.translatesAutoresizingMaskIntoConstraints = false
        self.scrollView = scroll

        super.init(frame: .zero)
        wantsLayer = false
        translatesAutoresizingMaskIntoConstraints = false
        addSubview(scroll)

        let pad = ClassicMetrics.standard.fieldInset
        NSLayoutConstraint.activate([
            heightAnchor.constraint(equalToConstant: height),
            scroll.leadingAnchor.constraint(equalTo: leadingAnchor, constant: pad),
            scroll.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -pad),
            scroll.topAnchor.constraint(equalTo: topAnchor, constant: pad),
            scroll.bottomAnchor.constraint(equalTo: bottomAnchor, constant: -pad),
        ])
        setContentHuggingPriority(.defaultLow, for: .horizontal)
        setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    public override var isFlipped: Bool { true }

    public override var isOpaque: Bool { true }

    public override func draw(_ dirtyRect: NSRect) {
        ClassicBezel.drawInsetWell(
            in: bounds,
            enabled: true,
            flipped: isFlipped,
            colors: ClassicColors.standard
        )
    }

    public override func layout() {
        super.layout()
        let pad = ClassicMetrics.standard.fieldInset
        let innerWidth = max(0, bounds.width - pad * 2)
        textView.minSize = NSSize(width: innerWidth, height: 0)
        textView.frame.size.width = innerWidth
    }
}
