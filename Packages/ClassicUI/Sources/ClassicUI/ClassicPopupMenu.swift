import AppKit

/// Presents a Classic Platinum popup menu at a screen point.
public enum ClassicPopupMenu {
    static let contentTop: CGFloat = 2
    static let contentBottom: CGFloat = 2
    static let contentLeading: CGFloat = 2
    static let shadow: CGFloat = 1
    static let separatorHeight: CGFloat = 6
    private static let submenuArrowExtra: CGFloat = 14

    private static var window: NSPanel?
    private static var flyoutWindow: NSPanel?
    private static var flyoutParentIndex: Int?
    private static var rootItems: [ClassicPopupItem] = []
    private static var menuFont: NSFont = ClassicTypography.standard.body
    private static var menuTracking: CGFloat = 0
    private static var menuRowHeight: CGFloat = 24
    private static var menuIsCompact = false
    private static var selectedTag = 0
    private static var outsideClickMonitor: Any?
    private static var onPick: ((Int) -> Void)?
    private static var onDismiss: (() -> Void)?

    public static var isPresented: Bool { window != nil }

    /// Natural (unbounded) menu size for `items` with a floor of `minWidth` (plus the 1px drop shadow).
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
                let arrow = item.hasChildren ? submenuArrowExtra : 0
                return text + (item.icon?.layoutWidth ?? 0) + arrow
            }
            .max() ?? 0
        let contentWidth = longest + textPad + contentLeading
        let width = max(contentWidth, minWidth) + shadow
        return NSSize(width: width, height: height)
    }

    /// Cap menu height to the screen so long lists (e.g. MilkDrop presets) can scroll.
    static func visibleSize(for natural: NSSize, on screen: NSScreen?) -> NSSize {
        let visible = screen?.visibleFrame.height ?? 640
        let maxHeight = max(160, visible - 48)
        return NSSize(width: natural.width, height: min(natural.height, maxHeight))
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

        let resolvedFont = font ?? (isCompact
            ? ClassicTypography.charcoal(ofSize: 12)
            : ClassicTypography.standard.body)
        let row = rowHeight ?? (isCompact ? 24 : ClassicMetrics.standard.menuRowHeight)
        let floor = minWidth > 0 ? minWidth : (isCompact ? 88 : 160)

        self.rootItems = items
        self.menuFont = resolvedFont
        self.menuTracking = tracking
        self.menuRowHeight = row
        self.menuIsCompact = isCompact
        self.selectedTag = selectedTag
        self.onPick = onPick
        self.onDismiss = onDismiss

        let natural = layoutSize(
            items: items,
            font: resolvedFont,
            tracking: tracking,
            rowHeight: row,
            minWidth: floor,
            isCompact: isCompact
        )
        let screen = screenContaining(screenPoint) ?? NSScreen.main
        let size = visibleSize(for: natural, on: screen)
        let frame = clampedFrame(size: size, preferringTopLeft: screenPoint, on: screen)
        window = makePanel(
            items: items,
            frame: frame,
            contentHeight: natural.height,
            isFlyout: false
        )

        outsideClickMonitor = NSEvent.addLocalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown]) { event in
            if isMenuWindow(event.window) {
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
        flyoutWindow?.orderOut(nil)
        flyoutWindow = nil
        flyoutParentIndex = nil
        window?.orderOut(nil)
        window = nil
        rootItems = []
        let pick = onPick
        onPick = nil
        _ = pick
        let callback = onDismiss
        onDismiss = nil
        callback?()
    }

    private static func pick(_ tag: Int) {
        let handler = onPick
        // Clear dismiss callback so button doesn't treat pick as cancel-only.
        let dismissCallback = onDismiss
        onDismiss = nil
        if let monitor = outsideClickMonitor {
            NSEvent.removeMonitor(monitor)
            outsideClickMonitor = nil
        }
        flyoutWindow?.orderOut(nil)
        flyoutWindow = nil
        flyoutParentIndex = nil
        window?.orderOut(nil)
        window = nil
        rootItems = []
        onPick = nil
        dismissCallback?()
        handler?(tag)
    }

    private static func isMenuWindow(_ window: NSWindow?) -> Bool {
        window === Self.window || window === flyoutWindow
    }

    private static func presentFlyout(for parentIndex: Int, rowRectInRoot: NSRect) {
        guard rootItems.indices.contains(parentIndex),
              let children = rootItems[parentIndex].children,
              !children.isEmpty,
              let root = window
        else {
            dismissFlyout()
            return
        }

        // Reusing the same flyout avoids tearing down / rebuilding ~50 rows on every hover twitch.
        if flyoutParentIndex == parentIndex, flyoutWindow != nil {
            return
        }

        let floor: CGFloat = menuIsCompact ? 120 : 160
        let natural = layoutSize(
            items: children,
            font: menuFont,
            tracking: menuTracking,
            rowHeight: menuRowHeight,
            minWidth: floor,
            isCompact: menuIsCompact
        )
        let rootFrame = root.frame
        let rowScreen = root.convertToScreen(rowRectInRoot)
        let screen = screenContaining(NSPoint(x: rootFrame.maxX, y: rowScreen.midY))
            ?? root.screen
            ?? NSScreen.main
        let size = visibleSize(for: natural, on: screen)
        var topLeft = NSPoint(x: rootFrame.maxX - shadow, y: rowScreen.maxY)
        if let screen {
            let visible = screen.visibleFrame
            if topLeft.x + size.width > visible.maxX {
                topLeft.x = rootFrame.minX - size.width + shadow
            }
            // Prefer aligning the flyout top with the parent row; clamp so it stays on-screen.
            if topLeft.y > visible.maxY {
                topLeft.y = visible.maxY
            }
            if topLeft.y - size.height < visible.minY {
                topLeft.y = visible.minY + size.height
            }
        }

        dismissFlyout()
        let frame = NSRect(
            x: topLeft.x,
            y: topLeft.y - size.height,
            width: size.width,
            height: size.height
        )
        flyoutParentIndex = parentIndex
        flyoutWindow = makePanel(
            items: children,
            frame: frame,
            contentHeight: natural.height,
            isFlyout: true
        )
    }

    private static func dismissFlyout() {
        flyoutWindow?.orderOut(nil)
        flyoutWindow = nil
        flyoutParentIndex = nil
    }

    private static func makePanel(
        items: [ClassicPopupItem],
        frame: NSRect,
        contentHeight: CGFloat,
        isFlyout: Bool
    ) -> NSPanel {
        let panel = ClassicPopupMenuPanel(
            items: items,
            selectedTag: selectedTag,
            width: frame.width,
            height: frame.height,
            contentHeight: contentHeight,
            isCompact: menuIsCompact,
            font: menuFont,
            tracking: menuTracking,
            rowHeight: menuRowHeight
        )
        panel.onPick = { tag in
            pick(tag)
        }
        panel.onDismiss = {
            dismiss()
        }
        if !isFlyout {
            panel.onSubmenuHover = { index, rowRect in
                if let index {
                    presentFlyout(for: index, rowRectInRoot: rowRect)
                } else {
                    dismissFlyout()
                }
            }
        } else {
            panel.onSubmenuHover = nil
        }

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
        return menuWin
    }

    private static func clampedFrame(
        size: NSSize,
        preferringTopLeft screenPoint: NSPoint,
        on screen: NSScreen?
    ) -> NSRect {
        var frame = NSRect(
            x: screenPoint.x,
            y: screenPoint.y - size.height,
            width: size.width,
            height: size.height
        )
        if let screen {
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
        return frame
    }

    private static func screenContaining(_ point: NSPoint) -> NSScreen? {
        NSScreen.screens.first { $0.frame.contains(point) }
    }
}
