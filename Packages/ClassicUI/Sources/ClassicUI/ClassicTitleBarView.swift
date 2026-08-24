import AppKit

/// Pinstripe title bar with Platinum close, zoom, and collapse widgets.
public final class ClassicTitleBarView: NSView {
    public var appearanceTokens: ClassicAppearance {
        didSet { needsDisplay = true }
    }

    public var title: String {
        didSet { needsDisplay = true }
    }

    var swallowWidgetOnThisClick = false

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
        false
    }

    public override func draw(_ dirtyRect: NSRect) {
        let tokens = appearanceTokens
        let active = window?.isKeyWindow ?? false
        let fill = active ? tokens.colors.titleBarFill : tokens.colors.titleBarFillInactive
        fill.setFill()
        bounds.fill()

        let titleLayout = titleLayout(font: tokens.typography.title)
        drawRidges(active: active, tokens: tokens, clearing: titleLayout?.gap)
        if active {
            drawWidgets(tokens: tokens)
        }
        if let titleLayout {
            let attributes: [NSAttributedString.Key: Any] = [
                .font: tokens.typography.title,
                .foregroundColor: active ? tokens.colors.title : tokens.colors.titleInactive,
            ]
            ClassicDrawing.withCrispText {
                title.draw(at: titleLayout.origin, withAttributes: attributes)
            }
        }

        tokens.colors.windowBorder.setFill()
        NSRect(x: 0, y: bounds.maxY - 1, width: bounds.width, height: 1).fill()
        tokens.colors.highlight.setFill()
        NSRect(x: 0, y: 0, width: bounds.width, height: 1).fill()
    }

    public override func mouseDown(with event: NSEvent) {
        guard let window else { return }
        let point = convert(event.locationInWindow, from: nil)

        if swallowWidgetOnThisClick {
            swallowWidgetOnThisClick = false
            if event.clickCount >= 2 {
                (window as? ClassicWindow)?.toggleWindowShade()
                return
            }
            dragWindow(with: event, window: window)
            return
        }

        if window.isKeyWindow, let hit = widget(at: point) {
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
        guard window?.isKeyWindow == true else { return nil }
        if closeRect().contains(point) { return .close }
        if zoomRect().contains(point) { return .zoom }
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
        let dark = active ? tokens.colors.ridge : tokens.colors.ridgeInactive
        let light = active ? tokens.colors.ridgeLight : tokens.colors.ridgeInactiveLight
        var y: CGFloat = 2
        let maxY = bounds.height - 3
        var useDark = true
        let gap = gap?.integral
        while y <= maxY {
            (useDark ? dark : light).setFill()
            let full = NSRect(x: 1, y: y, width: max(0, bounds.width - 2), height: 1)
            if let gap, full.intersects(gap) {
                let leftWidth = max(0, gap.minX - full.minX)
                if leftWidth > 0 {
                    NSRect(x: full.minX, y: y, width: leftWidth, height: 1).fill()
                }
                let rightX = gap.maxX
                let rightWidth = max(0, full.maxX - rightX)
                if rightWidth > 0 {
                    NSRect(x: rightX, y: y, width: rightWidth, height: 1).fill()
                }
            } else {
                full.fill()
            }
            useDark.toggle()
            y += 1
        }
    }

    private func drawWidgets(tokens: ClassicAppearance) {
        let fill = tokens.colors.titleBarFill
        for widget in [ClassicWindowWidget.close, .zoom, .collapse] {
            let rect = rect(for: widget).insetBy(dx: -2, dy: -2)
            fill.setFill()
            rect.fill()
            ClassicBezel.drawWindowWidget(
                in: self.rect(for: widget),
                kind: widget,
                pressed: pressedWidget == widget,
                flipped: isFlipped,
                colors: tokens.colors
            )
        }
    }

    private func titleLayout(font: NSFont) -> (origin: NSPoint, gap: NSRect)? {
        let text = title
        guard !text.isEmpty else { return nil }
        let origin = ClassicDrawing.originForCapCenteredText(text, font: font, in: bounds)
        let width = ceil(text.size(withAttributes: [.font: font]).width)
        let gap = NSRect(
            x: origin.x - 4,
            y: (bounds.midY - font.capHeight / 2).rounded(.down) - 1,
            width: width + 8,
            height: ceil(font.capHeight) + 2
        )
        return (origin, gap)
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
            x: bounds.width - metrics.widgetInset - metrics.widgetSize,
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
