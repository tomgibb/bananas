import AppKit

/// Menu / list row text (playlist, etc.). Defaults to Charcoal; set `usesCrispText` for Geneva.
public final class ClassicMenuLabel: NSView {
    public var stringValue = "" {
        didSet { needsDisplay = true }
    }

    public var textColor: NSColor = ClassicColors.standard.bodyText {
        didSet { needsDisplay = true }
    }

    public var font: NSFont = ClassicTypography.charcoal(ofSize: 11) {
        didSet {
            invalidateIntrinsicContentSize()
            needsDisplay = true
        }
    }

    /// When true, draws with AA off (Geneva pixel fonts). Leave false for Charcoal.
    public var usesCrispText = false {
        didSet { needsDisplay = true }
    }

    public var lineBreakMode: NSLineBreakMode = .byTruncatingTail {
        didSet { needsDisplay = true }
    }

    /// Figma “Selected dot (Optional)” — 5×5, drawn in the leading padding.
    public var showsMarker = false {
        didSet { needsDisplay = true }
    }

    public var markerColor: NSColor = ClassicColors.standard.bodyText {
        didSet { needsDisplay = true }
    }

    /// Extra space between glyphs (AppKit kern), in points.
    public var letterSpacing: CGFloat = 0 {
        didSet { needsDisplay = true }
    }

    public override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        translatesAutoresizingMaskIntoConstraints = false
        wantsLayer = false
        setContentHuggingPriority(.defaultLow, for: .horizontal)
        setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        setContentHuggingPriority(.required, for: .vertical)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    public override var intrinsicContentSize: NSSize {
        NSSize(width: NSView.noIntrinsicMetric, height: ClassicMetrics.standard.menuRowHeight)
    }

    public override var isFlipped: Bool { true }

    public override func draw(_ dirtyRect: NSRect) {
        let drawBody = {
            // Keep titles flush left; marker sits in the 2pt cell inset, not a text gutter.
            if self.showsMarker {
                let dot = NSRect(
                    x: ClassicDrawing.pixelAligned(0, in: self),
                    y: ClassicDrawing.pixelAligned((self.bounds.height - 5) / 2, in: self),
                    width: 5,
                    height: 5
                )
                self.markerColor.setFill()
                NSBezierPath(ovalIn: dot).fill()
            }

            guard !self.stringValue.isEmpty, self.bounds.width > 1 else { return }
            var attributes: [NSAttributedString.Key: Any] = [
                .font: self.font,
                .foregroundColor: self.textColor,
            ]
            if self.letterSpacing != 0 {
                attributes[.kern] = self.letterSpacing
            }
            let textWidth = self.bounds.width.rounded(.down)
            let drawn = Self.fittingString(
                self.stringValue,
                attributes: attributes,
                maxWidth: textWidth,
                mode: self.lineBreakMode
            )
            let origin = NSPoint(
                x: ClassicDrawing.pixelAligned(0, in: self),
                y: ClassicDrawing.pixelAligned(
                    ClassicDrawing.capCenteredDrawY(font: self.font, in: self.bounds),
                    in: self
                )
            )
            ClassicDrawing.drawPixelString(drawn, at: origin, attributes: attributes, in: self)
        }
        if usesCrispText {
            ClassicDrawing.withCrispText(drawBody)
        } else {
            drawBody()
        }
    }

    /// Truncate to `maxWidth` before `draw(at:)` so pixel fonts stay on integer baselines.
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
            return headTruncated(string, attributes: attributes, maxWidth: maxWidth, ellipsis: ellipsis)
        case .byTruncatingMiddle:
            return middleTruncated(string, attributes: attributes, maxWidth: maxWidth, ellipsis: ellipsis)
        default:
            return tailTruncated(string, attributes: attributes, maxWidth: maxWidth, ellipsis: ellipsis)
        }
    }

    private static func tailTruncated(
        _ string: String,
        attributes: [NSAttributedString.Key: Any],
        maxWidth: CGFloat,
        ellipsis: String
    ) -> String {
        var low = 0
        var high = string.count
        var best = ellipsis
        while low <= high {
            let mid = (low + high) / 2
            let end = string.index(string.startIndex, offsetBy: mid)
            let candidate = String(string[..<end]) + ellipsis
            if (candidate as NSString).size(withAttributes: attributes).width <= maxWidth {
                best = candidate
                low = mid + 1
            } else {
                high = mid - 1
            }
        }
        return best
    }

    private static func headTruncated(
        _ string: String,
        attributes: [NSAttributedString.Key: Any],
        maxWidth: CGFloat,
        ellipsis: String
    ) -> String {
        var low = 0
        var high = string.count
        var best = ellipsis
        while low <= high {
            let mid = (low + high) / 2
            let start = string.index(string.endIndex, offsetBy: -mid)
            let candidate = ellipsis + String(string[start...])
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
