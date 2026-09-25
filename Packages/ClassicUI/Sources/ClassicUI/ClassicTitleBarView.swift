import AppKit

/// Pinstripe title bar with Platinum close, zoom, and collapse widgets.
public final class ClassicTitleBarView: NSView {
    public var appearanceTokens: ClassicAppearance {
        didSet { needsDisplay = true }
    }

    public var title: String {
        didSet { needsDisplay = true }
    }

    public var titleIcon: NSImage? {
        didSet { needsDisplay = true }
    }

    public var titleIconInitials: String = "" {
        didSet { needsDisplay = true }
    }

    /// Fixed-size windows have no zoom box.
    public var showsZoomWidget = true {
        didSet { needsDisplay = true }
    }

    private var pressedWidget: ClassicWindowWidget?

    public override var isFlipped: Bool { true }
    public override var isOpaque: Bool { true }

    public init(title: String, appearance: ClassicAppearance = .standard) {
        self.title = title
        self.appearanceTokens = appearance
        super.init(frame: .zero)
        wantsLayer = false
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    public override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        needsDisplay = true
    }

    public override func acceptsFirstMouse(for event: NSEvent?) -> Bool {
        true
    }

    public override func draw(_ dirtyRect: NSRect) {
        let tokens = appearanceTokens
        let active = window?.isKeyWindow ?? false
        let fill = active ? tokens.colors.titleBarFill : tokens.colors.titleBarFillInactive
        fill.setFill()
        bounds.fill()

        ClassicColors.rgb(235, 235, 235).setFill()
        NSRect(x: 0, y: 0, width: bounds.width, height: 1).fill()
        ClassicColors.rgb(138, 138, 138).setFill()
        NSRect(x: 0, y: bounds.maxY - 2, width: bounds.width, height: 1).fill()
        tokens.colors.windowBorder.setFill()
        NSRect(x: 0, y: bounds.maxY - 1, width: bounds.width, height: 1).fill()

        let titleLayout = titleLayout(font: tokens.typography.title)
        drawRidges(active: active, tokens: tokens, clearing: titleLayout?.gap)
        if active {
            drawWidgets(tokens: tokens)
        }
        if let titleLayout {
            if let iconRect = titleLayout.iconRect {
                drawTitleIcon(in: iconRect, active: active)
            }
            let attributes: [NSAttributedString.Key: Any] = [
                .font: tokens.typography.title,
                .foregroundColor: active ? tokens.colors.title : tokens.colors.titleInactive,
            ]
            ClassicDrawing.drawPixelString(
                title,
                at: titleLayout.origin,
                attributes: attributes,
                in: self
            )
        }
    }

    public override func mouseDown(with event: NSEvent) {
        guard let window else { return }
        let point = convert(event.locationInWindow, from: nil)

        if let hit = widget(at: point) {
            trackWidget(hit, window: window)
            return
        }

        if event.clickCount >= 2 {
            (window as? ClassicWindow)?.toggleWindowShade()
            return
        }

        dragWindow(with: event, window: window)
    }

    func widget(at point: NSPoint) -> ClassicWindowWidget? {
        if closeRect().contains(point) { return .close }
        if showsZoomWidget, zoomRect().contains(point) { return .zoom }
        if collapseRect().contains(point) { return .collapse }
        return nil
    }

    private func trackWidget(_ widget: ClassicWindowWidget, window: NSWindow) {
        pressedWidget = widget
        needsDisplay = true
        var currentEvent: NSEvent?
        while true {
            guard let next = window.nextEvent(
                matching: [.leftMouseUp, .leftMouseDragged],
                until: .distantFuture,
                inMode: .eventTracking,
                dequeue: true
            ) else { break }
            currentEvent = next
            if next.type == .leftMouseUp {
                break
            }
            let point = convert(next.locationInWindow, from: nil)
            let inside = self.widget(at: point) == widget
            let nextPressed: ClassicWindowWidget? = inside ? widget : nil
            if nextPressed != pressedWidget {
                pressedWidget = nextPressed
                needsDisplay = true
            }
        }
        let endedInside: Bool
        if let currentEvent {
            endedInside = self.widget(at: convert(currentEvent.locationInWindow, from: nil)) == widget
        } else {
            endedInside = false
        }
        pressedWidget = nil
        needsDisplay = true
        if endedInside {
            activateWidget(widget)
        }
    }

    private func dragWindow(with event: NSEvent, window: NSWindow) {
        let startMouse = NSEvent.mouseLocation
        let startOrigin = window.frame.origin
        while let next = window.nextEvent(
            matching: [.leftMouseUp, .leftMouseDragged],
            until: .distantFuture,
            inMode: .eventTracking,
            dequeue: true
        ) {
            if next.type == .leftMouseUp { break }
            let now = NSEvent.mouseLocation
            window.setFrameOrigin(NSPoint(
                x: startOrigin.x + (now.x - startMouse.x),
                y: startOrigin.y + (now.y - startMouse.y)
            ))
        }
    }

    private func activateWidget(_ widget: ClassicWindowWidget) {
        guard let window = window as? ClassicWindow else { return }
        switch widget {
        case .close:
            window.close()
        case .zoom:
            window.zoom(self)
        case .collapse:
            window.toggleWindowShade()
        }
    }

    private func drawRidges(active: Bool, tokens: ClassicAppearance, clearing gap: NSRect?) {
        let ridge = active ? tokens.colors.ridge : tokens.colors.ridgeInactive
        let metrics = tokens.metrics
        let y = ((bounds.height - metrics.widgetSize) / 2).rounded(.down)
        let left = closeRect().maxX + 1
        let right = zoomRect().minX - metrics.widgetGap
        guard right > left else { return }
        let band = NSRect(x: left, y: y, width: right - left, height: metrics.widgetSize)
        if let gap {
            let leftWidth = min(band.width, max(0, gap.minX - band.minX))
            if leftWidth > 2 {
                ClassicBezel.drawTitleBarPicker(
                    in: NSRect(x: band.minX, y: band.minY, width: leftWidth, height: band.height),
                    ridgeCount: metrics.titleBarRidgeCount,
                    ridgePitch: metrics.titleBarRidgePitch,
                    ridge: ridge
                )
            }
            let rightX = max(band.minX, gap.maxX)
            let rightWidth = band.maxX - rightX
            if rightWidth > 2 {
                ClassicBezel.drawTitleBarPicker(
                    in: NSRect(x: rightX, y: band.minY, width: rightWidth, height: band.height),
                    ridgeCount: metrics.titleBarRidgeCount,
                    ridgePitch: metrics.titleBarRidgePitch,
                    ridge: ridge
                )
            }
        } else {
            ClassicBezel.drawTitleBarPicker(
                in: band,
                ridgeCount: metrics.titleBarRidgeCount,
                ridgePitch: metrics.titleBarRidgePitch,
                ridge: ridge
            )
        }
    }

    private func drawWidgets(tokens: ClassicAppearance) {
        var widgets: [ClassicWindowWidget] = [.close, .collapse]
        if showsZoomWidget {
            widgets.append(.zoom)
        }
        for widget in widgets {
            ClassicBezel.drawWindowWidget(
                in: rect(for: widget),
                kind: widget,
                pressed: pressedWidget == widget,
                flipped: isFlipped,
                colors: tokens.colors
            )
        }
    }

    private var showsTitleIcon: Bool {
        titleIcon != nil || !titleIconInitials.isEmpty
    }

    private var titleIconSize: CGFloat { 13 }

    private func drawTitleIcon(in rect: NSRect, active: Bool) {
        let inset = rect.insetBy(dx: 0.5, dy: 0.5)
        let path = NSBezierPath(ovalIn: inset)
        NSGraphicsContext.saveGraphicsState()
        path.addClip()
        if let titleIcon {
            titleIcon.draw(
                in: inset,
                from: .zero,
                operation: .sourceOver,
                fraction: 1,
                respectFlipped: true,
                hints: nil
            )
        } else {
            NSColor(calibratedWhite: 0.75, alpha: 1).setFill()
            inset.fill()
            let letter = String(titleIconInitials.prefix(1)).uppercased()
            let font = ClassicTypography.charcoal(ofSize: 8)
            let color = active
                ? ClassicColors.standard.bodyText
                : ClassicColors.standard.disabledText
            let size = letter.size(withAttributes: [.font: font])
            ClassicDrawing.drawPixelString(
                letter,
                at: NSPoint(x: inset.midX - size.width / 2, y: inset.midY - size.height / 2),
                attributes: [.font: font, .foregroundColor: color],
                in: self
            )
        }
        NSGraphicsContext.restoreGraphicsState()
        NSColor.black.setStroke()
        path.lineWidth = 1
        path.stroke()
    }

    private func titleLayout(font: NSFont) -> (origin: NSPoint, gap: NSRect, iconRect: NSRect?)? {
        let text = title
        guard !text.isEmpty || showsTitleIcon else { return nil }
        let textWidth = text.isEmpty ? 0 : ceil(text.size(withAttributes: [.font: font]).width)
        let iconExtra: CGFloat = showsTitleIcon ? titleIconSize + 4 : 0
        let groupWidth = iconExtra + textWidth
        let groupX = ((bounds.width - groupWidth) / 2).rounded(.down)
        var iconRect: NSRect?
        if showsTitleIcon {
            iconRect = NSRect(
                x: groupX,
                y: ((bounds.height - titleIconSize) / 2).rounded(.down),
                width: titleIconSize,
                height: titleIconSize
            )
        }
        let textX = groupX + iconExtra
        let origin = NSPoint(x: textX, y: ClassicDrawing.capCenteredDrawY(font: font, in: bounds))
        let gapMinX = groupX - 4
        let gap = NSRect(
            x: gapMinX,
            y: (bounds.midY - font.capHeight / 2).rounded(.down) - 1,
            width: groupWidth + 8,
            height: max(titleIconSize, ceil(font.capHeight) + 2)
        )
        return (origin, gap, iconRect)
    }

    private func rect(for widget: ClassicWindowWidget) -> NSRect {
        switch widget {
        case .close: return closeRect()
        case .zoom: return zoomRect()
        case .collapse: return collapseRect()
        }
    }

    private func closeRect() -> NSRect {
        let metrics = appearanceTokens.metrics
        let y = ((bounds.height - metrics.widgetSize) / 2).rounded(.down)
        return NSRect(x: metrics.widgetInset, y: y, width: metrics.widgetSize, height: metrics.widgetSize)
    }

    private func collapseRect() -> NSRect {
        let metrics = appearanceTokens.metrics
        let y = ((bounds.height - metrics.widgetSize) / 2).rounded(.down)
        return NSRect(
            x: bounds.width - metrics.widgetTrailingInset - metrics.widgetSize,
            y: y,
            width: metrics.widgetSize,
            height: metrics.widgetSize
        )
    }

    private func zoomRect() -> NSRect {
        let metrics = appearanceTokens.metrics
        let collapse = collapseRect()
        return NSRect(
            x: collapse.minX - metrics.widgetGap - metrics.widgetSize,
            y: collapse.minY,
            width: metrics.widgetSize,
            height: metrics.widgetSize
        )
    }
}
