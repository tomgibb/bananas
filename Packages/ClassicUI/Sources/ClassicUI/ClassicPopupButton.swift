import AppKit

/// Optional leading icon for a Classic popup row / select face.
public enum ClassicPopupIcon: Equatable {
    /// Mac OS 9 Sound control-panel style speaker (`SoundIcon.png`).
    case sound
    /// Solid color chip (palette rows).
    case swatch(NSColor)

    static let size: CGFloat = 16
    static let textGap: CGFloat = 4

    var layoutWidth: CGFloat { Self.size + Self.textGap }

    func draw(in rect: NSRect, color: NSColor) {
        switch self {
        case .sound:
            _ = color
            Self.soundImage.draw(
                in: rect,
                from: .zero,
                operation: .sourceOver,
                fraction: 1,
                respectFlipped: true,
                hints: [.interpolation: NSNumber(value: Int(NSImageInterpolation.none.rawValue))]
            )
        case .swatch(let fill):
            let chip = rect.insetBy(dx: 1, dy: 1).integral
            fill.setFill()
            chip.fill()
            NSColor.black.setStroke()
            let outline = NSBezierPath(rect: chip.insetBy(dx: 0.5, dy: 0.5))
            outline.lineWidth = 1
            outline.stroke()
        }
    }

    private static let soundImage: NSImage = {
        guard let url = Bundle.module.url(forResource: "SoundIcon", withExtension: "png"),
              let image = NSImage(contentsOf: url)
        else {
            return NSImage(size: NSSize(width: size, height: size))
        }
        image.size = NSSize(width: size, height: size)
        return image
    }()
}

/// One row in a Classic popup menu (Charcoal list + optional checkmark).
public struct ClassicPopupItem: Equatable {
    public var title: String
    public var tag: Int
    public var isSeparator: Bool
    public var isEnabled: Bool
    /// When true, a checkmark is drawn in the menu list (multi-select style).
    public var isChecked: Bool
    public var icon: ClassicPopupIcon?

    public init(
        title: String,
        tag: Int,
        isEnabled: Bool = true,
        isChecked: Bool = false,
        icon: ClassicPopupIcon? = nil
    ) {
        self.title = title
        self.tag = tag
        self.isSeparator = false
        self.isEnabled = isEnabled
        self.isChecked = isChecked
        self.icon = icon
    }

    public static func separator(tag: Int = -1) -> ClassicPopupItem {
        ClassicPopupItem(separatorTag: tag)
    }

    private init(separatorTag: Int) {
        self.title = ""
        self.tag = separatorTag
        self.isSeparator = true
        self.isEnabled = false
        self.isChecked = false
        self.icon = nil
    }
}

/// Platinum popup face + menu list.
/// Face matches Figma Select: #ddd inset well, black outline, groove + black ▲▼.
/// Menu matches Figma Molecule / Dropdown Menu: #DDD face, 1px #262626 border,
/// raised inset bevel, 1px drop shadow. Compact (FX) uses Charcoal like the select face.
public final class ClassicPopupButton: NSControl {
    public var items: [ClassicPopupItem] = [] {
        didSet {
            needsDisplay = true
            invalidateIntrinsicContentSize()
        }
    }

    public var selectedTag: Int = 0 {
        didSet {
            needsDisplay = true
            invalidateIntrinsicContentSize()
        }
    }

    /// When set, shown on the button face instead of the selected item title.
    public var faceTitle: String? {
        didSet {
            needsDisplay = true
            invalidateIntrinsicContentSize()
        }
    }

    /// Compact FX-style control: shorter select face (Figma Dropdown Menu Small).
    public var isCompact = false {
        didSet {
            needsDisplay = true
            invalidateIntrinsicContentSize()
            if let constraint = heightConstraint {
                constraint.constant = faceHeight
            }
        }
    }

    /// Charcoal size when `isCompact` (set by the owning plugin).
    public var compactFontSize: CGFloat = 12 {
        didSet {
            needsDisplay = true
            invalidateIntrinsicContentSize()
        }
    }

    /// When set, used instead of Charcoal for the compact face and menu.
    public var compactFaceFont: NSFont? {
        didSet {
            needsDisplay = true
            invalidateIntrinsicContentSize()
        }
    }

    /// Charcoal tracking when `isCompact`.
    public var compactTracking: CGFloat = 0 {
        didSet { needsDisplay = true }
    }

    public var compactFaceHeight: CGFloat = 22 {
        didSet {
            if let constraint = heightConstraint {
                constraint.constant = faceHeight
            }
            invalidateIntrinsicContentSize()
        }
    }

    public var compactMenuRowHeight: CGFloat = 24

    public var selectedTitle: String {
        if let faceTitle, !faceTitle.isEmpty { return faceTitle }
        return items.first(where: { !$0.isSeparator && $0.tag == selectedTag })?.title ?? ""
    }

    private var showingMenu = false
    private var tracking = false
    private var heightConstraint: NSLayoutConstraint?

    private static let arrowWellWidth: CGFloat = 22
    private static let compactArrowWellWidth: CGFloat = 16

    private var faceFont: NSFont {
        if isCompact {
            return compactFaceFont ?? ClassicTypography.charcoal(ofSize: compactFontSize)
        }
        return Self.standardFaceFont
    }

    private static var standardFaceFont: NSFont { ClassicTypography.standard.body }

    private var arrowWell: CGFloat {
        isCompact ? Self.compactArrowWellWidth : Self.arrowWellWidth
    }

    private var faceHeight: CGFloat {
        isCompact ? compactFaceHeight : ClassicMetrics.standard.fittedFieldHeight
    }

    public override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        translatesAutoresizingMaskIntoConstraints = false
        isEnabled = true
        focusRingType = .none
        setContentHuggingPriority(.defaultLow, for: .horizontal)
        setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        let height = heightAnchor.constraint(equalToConstant: faceHeight)
        height.isActive = true
        heightConstraint = height
    }

    public convenience init() {
        self.init(frame: .zero)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    deinit {
        ClassicPopupMenu.dismiss()
    }

    public override var intrinsicContentSize: NSSize {
        let font = faceFont
        let textWidth = ceil((selectedTitle as NSString).size(withAttributes: [.font: font]).width)
        let iconExtra = selectedItem?.icon?.layoutWidth ?? 0
        let minWidth: CGFloat = isCompact ? 72 : 120
        let pad: CGFloat = isCompact ? 10 : 16
        let width = max(minWidth, textWidth + iconExtra + arrowWell + pad)
        return NSSize(width: width, height: faceHeight)
    }

    private var selectedItem: ClassicPopupItem? {
        items.first(where: { !$0.isSeparator && $0.tag == selectedTag })
    }

    public override var isFlipped: Bool { true }

    public override func draw(_ dirtyRect: NSRect) {
        let pressed = tracking || showingMenu
        let bounds = self.bounds.integral
        let colors = ClassicColors.standard
        let radius: CGFloat = isCompact ? 0 : 2
        let arrowW = arrowWell

        // Face: light grey (#ddd) with inset bevel + black outline (Figma Select).
        let faceFill = pressed ? colors.controlFaceDisabled : ClassicColors.rgb(221, 221, 221)
        let facePath = NSBezierPath(roundedRect: bounds, xRadius: radius, yRadius: radius)
        faceFill.setFill()
        facePath.fill()

        // Inset edge: top/left light, bottom/right dark (recessed).
        NSGraphicsContext.saveGraphicsState()
        facePath.addClip()
        if isFlipped {
            colors.highlight.setFill()
            NSRect(x: bounds.minX + 1, y: bounds.minY + 1, width: bounds.width - 2, height: 1).fill()
            NSRect(x: bounds.minX + 1, y: bounds.minY + 1, width: 1, height: bounds.height - 2).fill()
            colors.shadow.setFill()
            NSRect(x: bounds.minX + 1, y: bounds.maxY - 2, width: bounds.width - 2, height: 1).fill()
            NSRect(x: bounds.maxX - 2, y: bounds.minY + 1, width: 1, height: bounds.height - 2).fill()
        } else {
            colors.highlight.setFill()
            NSRect(x: bounds.minX + 1, y: bounds.maxY - 2, width: bounds.width - 2, height: 1).fill()
            NSRect(x: bounds.minX + 1, y: bounds.minY + 1, width: 1, height: bounds.height - 2).fill()
            colors.shadow.setFill()
            NSRect(x: bounds.minX + 1, y: bounds.minY + 1, width: bounds.width - 2, height: 1).fill()
            NSRect(x: bounds.maxX - 2, y: bounds.minY + 1, width: 1, height: bounds.height - 2).fill()
        }
        NSGraphicsContext.restoreGraphicsState()

        colors.windowBorder.setStroke()
        let outline = NSBezierPath(
            roundedRect: bounds.insetBy(dx: 0.5, dy: 0.5),
            xRadius: radius,
            yRadius: radius
        )
        outline.lineWidth = 1
        outline.stroke()

        // Arrow well on the right + groove separator (dark | light).
        let arrowRect = NSRect(
            x: bounds.maxX - arrowW,
            y: bounds.minY,
            width: arrowW,
            height: bounds.height
        )
        let grooveX = arrowRect.minX
        colors.shadow.setFill()
        NSRect(x: grooveX, y: bounds.minY + 2, width: 1, height: bounds.height - 4).fill()
        colors.highlight.setFill()
        NSRect(x: grooveX + 1, y: bounds.minY + 2, width: 1, height: bounds.height - 4).fill()

        let drawFaceTextAndChevrons = {
            let font = self.faceFont
            let color = self.isEnabled ? colors.bodyText : colors.disabledText
            let textRect = NSRect(
                x: bounds.minX + (self.isCompact ? 4 : 6),
                y: bounds.minY,
                width: max(0, grooveX - bounds.minX - (self.isCompact ? 6 : 10)),
                height: bounds.height
            )
            var textX = ClassicDrawing.pixelAligned(textRect.minX, in: self)
            if let icon = self.selectedItem?.icon {
                let iconRect = NSRect(
                    x: textX,
                    y: ClassicDrawing.pixelAligned(
                        textRect.minY + (textRect.height - ClassicPopupIcon.size) / 2,
                        in: self
                    ),
                    width: ClassicPopupIcon.size,
                    height: ClassicPopupIcon.size
                )
                icon.draw(in: iconRect, color: color)
                textX += icon.layoutWidth
            }
            let origin = NSPoint(
                x: textX,
                y: ClassicDrawing.pixelAligned(
                    ClassicDrawing.capCenteredDrawY(font: font, in: textRect),
                    in: self
                )
            )
            var textAttrs: [NSAttributedString.Key: Any] = [
                .font: font,
                .foregroundColor: color,
            ]
            if self.isCompact, self.compactTracking != 0 {
                textAttrs[.kern] = self.compactTracking
            }
            ClassicDrawing.drawPixelString(
                self.selectedTitle,
                at: origin,
                attributes: textAttrs,
                in: self
            )

            // Black up / down triangles (Figma Atom / Dropdown chevrons).
            let midX = (arrowRect.minX + arrowRect.maxX) / 2
            let midY = (arrowRect.minY + arrowRect.maxY) / 2
            let cx = midX.rounded(.toNearestOrAwayFromZero)
            let cy = midY.rounded(.toNearestOrAwayFromZero)
            let tip: CGFloat = self.isCompact ? 3.5 : 5
            let half: CGFloat = self.isCompact ? 2.5 : 3.5
            colors.bodyText.setFill()
            let up = NSBezierPath()
            up.move(to: NSPoint(x: cx, y: cy - tip))
            up.line(to: NSPoint(x: cx - half, y: cy - 1))
            up.line(to: NSPoint(x: cx + half, y: cy - 1))
            up.close()
            up.fill()
            let down = NSBezierPath()
            down.move(to: NSPoint(x: cx, y: cy + tip))
            down.line(to: NSPoint(x: cx - half, y: cy + 1))
            down.line(to: NSPoint(x: cx + half, y: cy + 1))
            down.close()
            down.fill()
        }
        // Charcoal is an outline face — leave AA on (same as standard popups).
        drawFaceTextAndChevrons()
    }

    public override func mouseDown(with event: NSEvent) {
        guard isEnabled else { return }
        if showingMenu || ClassicPopupMenu.isPresented {
            dismissMenu()
            return
        }
        tracking = true
        needsDisplay = true
        presentMenu()
    }

    public override func mouseUp(with event: NSEvent) {
        tracking = false
        needsDisplay = true
    }

    private func presentMenu() {
        dismissMenu()
        guard let window, !items.isEmpty else { return }

        let kerning = isCompact ? compactTracking : 0
        let rowHeight = isCompact ? compactMenuRowHeight : ClassicMetrics.standard.menuRowHeight
        let minWidth: CGFloat = isCompact ? max(bounds.width, 88) : max(bounds.width, 160)
        let size = ClassicPopupMenu.layoutSize(
            items: items,
            font: faceFont,
            tracking: kerning,
            rowHeight: rowHeight,
            minWidth: minWidth,
            isCompact: isCompact
        )

        let buttonScreen = window.convertToScreen(convert(bounds, to: nil))
        // Open above the select (attached to its top edge). Fall back below only if clipped.
        var topLeft = NSPoint(x: buttonScreen.minX, y: buttonScreen.maxY + size.height)
        if let screen = window.screen ?? NSScreen.main {
            let visible = screen.visibleFrame
            if topLeft.y > visible.maxY {
                topLeft.y = buttonScreen.minY
            }
            if topLeft.y - size.height < visible.minY {
                topLeft.y = visible.minY + size.height
            }
            if topLeft.x + size.width > visible.maxX {
                topLeft.x = max(visible.minX, visible.maxX - size.width)
            }
        }

        showingMenu = true
        ClassicPopupMenu.present(
            items: items,
            selectedTag: selectedTag,
            at: topLeft,
            isCompact: isCompact,
            font: faceFont,
            tracking: kerning,
            rowHeight: rowHeight,
            minWidth: minWidth,
            onPick: { [weak self] tag in
                guard let self else { return }
                self.showingMenu = false
                self.tracking = false
                self.selectedTag = tag
                self.sendAction(self.action, to: self.target)
                self.needsDisplay = true
            },
            onDismiss: { [weak self] in
                self?.showingMenu = false
                self?.tracking = false
                self?.needsDisplay = true
            }
        )
        needsDisplay = true
    }

    private func dismissMenu() {
        ClassicPopupMenu.dismiss()
        showingMenu = false
        tracking = false
        needsDisplay = true
    }
}

final class ClassicPopupMenuPanel: NSView {
    var onPick: ((Int) -> Void)?
    var onDismiss: (() -> Void)?

    private let items: [ClassicPopupItem]
    private let selectedTag: Int
    private let menuFont: NSFont
    private let textTracking: CGFloat
    private let rowHeight: CGFloat
    private var hoverIndex: Int?

    init(
        items: [ClassicPopupItem],
        selectedTag: Int,
        width: CGFloat,
        height: CGFloat,
        isCompact: Bool,
        font: NSFont,
        tracking: CGFloat,
        rowHeight: CGFloat
    ) {
        self.items = items
        self.selectedTag = selectedTag
        self.menuFont = font
        self.textTracking = tracking
        self.rowHeight = rowHeight
        _ = isCompact
        super.init(frame: NSRect(x: 0, y: 0, width: width, height: height))
        wantsLayer = false
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override var isFlipped: Bool { true }

    private var gap: CGFloat {
        ClassicMetrics.standard.menuItemGap
    }

    private var separatorHeight: CGFloat {
        ClassicPopupMenu.separatorHeight
    }

    private var dropShadow: CGFloat {
        ClassicPopupMenu.shadow
    }

    private var listTop: CGFloat {
        ClassicPopupMenu.contentTop
    }

    private var contentLeading: CGFloat {
        ClassicPopupMenu.contentLeading
    }

    override func draw(_ dirtyRect: NSRect) {
        let colors = ClassicColors.standard
        // Figma Molecule / Dropdown Menu: #DDD, 1px #262626, inset bevel, 1px shadow.
        ClassicBezel.drawMenuPanel(in: bounds, flipped: isFlipped, colors: colors)

        let faceWidth = bounds.width - dropShadow
        var y: CGFloat = listTop
        let usesChecks = items.contains(where: \.isChecked)

        for (index, item) in items.enumerated() {
            if item.isSeparator {
                drawSeparator(at: y + (separatorHeight - 1) / 2, width: faceWidth)
                y += separatorHeight + gap
                continue
            }

            let row = NSRect(
                x: contentLeading,
                y: y,
                width: max(0, faceWidth - contentLeading - 2),
                height: rowHeight
            )
            let hovered = hoverIndex == index
            let singleSelected = !usesChecks && item.tag == selectedTag
            if hovered || singleSelected {
                colors.menuSelectedBackground.setFill()
                row.fill()
            }

            let textColor: NSColor
            if !item.isEnabled {
                textColor = colors.disabledText
            } else if hovered || singleSelected {
                textColor = colors.selectedText
            } else {
                textColor = colors.bodyText
            }

            let font = self.menuFont
            var textAttrs: [NSAttributedString.Key: Any] = [
                .font: font,
                .foregroundColor: textColor,
            ]
            if self.textTracking != 0 {
                textAttrs[.kern] = self.textTracking
            }
            if item.isChecked {
                ClassicDrawing.drawPixelString(
                    "✓",
                    at: NSPoint(
                        x: row.minX + 2,
                        y: ClassicDrawing.capCenteredDrawY(font: font, in: row)
                    ),
                    attributes: textAttrs,
                    in: self
                )
            } else if singleSelected {
                let dotSize: CGFloat = 5
                let dot = NSRect(
                    x: row.minX + 4,
                    y: row.minY + (self.rowHeight - dotSize) / 2,
                    width: dotSize,
                    height: dotSize
                )
                textColor.setFill()
                NSBezierPath(ovalIn: dot).fill()
            }
            var textX = row.minX + 14
            if let icon = item.icon {
                let iconRect = NSRect(
                    x: textX,
                    y: row.minY + (self.rowHeight - ClassicPopupIcon.size) / 2,
                    width: ClassicPopupIcon.size,
                    height: ClassicPopupIcon.size
                )
                icon.draw(in: iconRect, color: textColor)
                textX += icon.layoutWidth
            }
            let origin = NSPoint(
                x: textX,
                y: ClassicDrawing.capCenteredDrawY(font: font, in: row)
            )
            ClassicDrawing.drawPixelString(
                item.title,
                at: origin,
                attributes: textAttrs,
                in: self
            )
            y += rowHeight + gap
        }
    }

    private func drawSeparator(at y: CGFloat, width: CGFloat) {
        let x = contentLeading
        let w = width - contentLeading - 2 - dropShadow
        ClassicColors.rgb(153, 153, 153).setFill()
        NSRect(x: x, y: y, width: max(0, w), height: 1).fill()
    }

    override func mouseMoved(with event: NSEvent) {
        updateHover(with: event)
    }

    override func mouseDragged(with event: NSEvent) {
        updateHover(with: event)
    }

    override func mouseDown(with event: NSEvent) {
        updateHover(with: event)
    }

    override func mouseUp(with event: NSEvent) {
        if let index = index(at: convert(event.locationInWindow, from: nil)),
           items.indices.contains(index),
           !items[index].isSeparator,
           items[index].isEnabled {
            onPick?(items[index].tag)
        } else {
            onDismiss?()
        }
    }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        window?.acceptsMouseMovedEvents = true
    }

    private func updateHover(with event: NSEvent) {
        let next = index(at: convert(event.locationInWindow, from: nil))
        if next != hoverIndex {
            hoverIndex = next
            needsDisplay = true
        }
    }

    private func index(at point: NSPoint) -> Int? {
        var y: CGFloat = listTop
        let hitWidth = bounds.width - dropShadow
        for (index, item) in items.enumerated() {
            let h: CGFloat = item.isSeparator ? separatorHeight : rowHeight
            let row = NSRect(x: 0, y: y, width: hitWidth, height: h)
            if row.contains(point) { return index }
            y += h + gap
        }
        return nil
    }
}
