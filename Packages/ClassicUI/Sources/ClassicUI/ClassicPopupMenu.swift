import AppKit

/// Presents a Classic Platinum popup menu at a screen point.
public enum ClassicPopupMenu {
    static let contentTop: CGFloat = 2
    static let contentBottom: CGFloat = 2
    static let contentLeading: CGFloat = 2
    static let shadow: CGFloat = 1
    static let separatorHeight: CGFloat = 6

    private static var window: NSPanel?
    private static var outsideClickMonitor: Any?
    private static var onDismiss: (() -> Void)?

    public static var isPresented: Bool { window != nil }

    /// Menu size for `items` with a floor of `minWidth` (plus the 1px drop shadow).
    public static func layoutSize(
        items: [ClassicPopupItem],
        font: NSFont,
        tracking: CGFloat,
        rowHeight: CGFloat,
        minWidth: CGFloat,
        isCompact: Bool
    ) -> NSSize {
        let gap = ClassicMetrics.standard.menuItemGap
        let textPad: CGFloat = isCompact ? 18 : 28
        let rows = items.map { item -> CGFloat in
            item.isSeparator ? separatorHeight : rowHeight
        }
        let listHeight = rows.reduce(0, +) + gap * CGFloat(max(0, items.count - 1))
        let height = listHeight + contentTop + contentBottom

        let longest = items
            .filter { !$0.isSeparator }
            .map { item -> CGFloat in
                var attrs: [NSAttributedString.Key: Any] = [.font: font]
                if tracking != 0 {
                    attrs[.kern] = tracking
                }
                let text = ceil((item.title as NSString).size(withAttributes: attrs).width)
                return text + (item.icon?.layoutWidth ?? 0)
            }
            .max() ?? 0
        let contentWidth = longest + textPad + contentLeading
        let width = max(contentWidth, minWidth) + shadow
        return NSSize(width: width, height: height)
    }

    /// Show the menu with its top-left at `screenPoint` (screen coords, y-up), then clamp.
    public static func present(
        items: [ClassicPopupItem],
        selectedTag: Int,
        at screenPoint: NSPoint,
        isCompact: Bool = false,
        font: NSFont? = nil,
        tracking: CGFloat = 0,
        rowHeight: CGFloat? = nil,
        minWidth: CGFloat = 0,
        onPick: @escaping (Int) -> Void,
        onDismiss: (() -> Void)? = nil
    ) {
        dismiss()
        guard !items.isEmpty else { return }

        let menuFont = font ?? (isCompact
            ? ClassicTypography.charcoal(ofSize: 12)
            : ClassicTypography.standard.body)
        let row = rowHeight ?? (isCompact ? 24 : ClassicMetrics.standard.menuRowHeight)
        let floor = minWidth > 0 ? minWidth : (isCompact ? 88 : 160)
        let size = layoutSize(
            items: items,
            font: menuFont,
            tracking: tracking,
            rowHeight: row,
            minWidth: floor,
            isCompact: isCompact
        )

        var frame = NSRect(
            x: screenPoint.x,
            y: screenPoint.y - size.height,
            width: size.width,
            height: size.height
        )
        if let screen = screenContaining(screenPoint) ?? NSScreen.main {
            let visible = screen.visibleFrame
            if frame.maxY > visible.maxY {
                frame.origin.y = visible.maxY - size.height
            }
            if frame.minY < visible.minY {
                frame.origin.y = visible.minY
            }
            if frame.maxX > visible.maxX {
                frame.origin.x = max(visible.minX, visible.maxX - size.width)
            }
            if frame.minX < visible.minX {
                frame.origin.x = visible.minX
            }
        }

        let panel = ClassicPopupMenuPanel(
            items: items,
            selectedTag: selectedTag,
            width: size.width,
            height: size.height,
            isCompact: isCompact,
            font: menuFont,
            tracking: tracking,
            rowHeight: row
        )
        panel.onPick = { tag in
            dismiss()
            onPick(tag)
        }
        panel.onDismiss = {
            dismiss()
        }
        self.onDismiss = onDismiss

        let menuWin = NSPanel(
            contentRect: frame,
            styleMask: [.borderless],
            backing: .buffered,
            defer: false
        )
        menuWin.isOpaque = false
        menuWin.backgroundColor = .clear
        menuWin.hasShadow = false
        menuWin.level = .popUpMenu
        menuWin.isReleasedWhenClosed = false
        menuWin.contentView = panel
        menuWin.setFrame(frame, display: true)
        menuWin.orderFront(nil)
        window = menuWin

        outsideClickMonitor = NSEvent.addLocalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown]) { event in
            guard let menuWindow = window else { return event }
            if event.window === menuWindow {
                return event
            }
            dismiss()
            return event
        }
    }

    public static func dismiss() {
        if let monitor = outsideClickMonitor {
            NSEvent.removeMonitor(monitor)
            outsideClickMonitor = nil
        }
        window?.orderOut(nil)
        window = nil
        let callback = onDismiss
        onDismiss = nil
        callback?()
    }

    private static func screenContaining(_ point: NSPoint) -> NSScreen? {
        NSScreen.screens.first { $0.frame.contains(point) }
    }
}
