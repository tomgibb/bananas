import AppKit

/// Scrollable Figma “Menu” list: `#DDD` face, black border + inset bevel + drop shadow.
public final class ClassicMenuScrollView: NSScrollView {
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
        contentView.backgroundColor = ClassicColors.rgb(221, 221, 221)
        automaticallyAdjustsContentInsets = false
        // Menu padding 0 2px + 1px border + 2px inset bevel + 1px drop shadow
        contentInsets = NSEdgeInsets(top: 3, left: 3, bottom: 4, right: 4)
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
        ClassicBezel.drawMenuPanel(
            in: bounds,
            flipped: isFlipped,
            colors: ClassicColors.standard
        )
    }
}

/// Menu rows: 2× pixel-grid Geneva (32pt) / 24pt rows, 1px gap, Azul selection.
public final class ClassicMenuTableView: NSTableView {
    public override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        headerView = nil
        backgroundColor = ClassicColors.rgb(221, 221, 221)
        selectionHighlightStyle = .regular
        allowsEmptySelection = true
        allowsMultipleSelection = false
        focusRingType = .none
        rowHeight = ClassicMetrics.standard.menuRowHeight
        intercellSpacing = NSSize(width: 0, height: ClassicMetrics.standard.menuItemGap)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }
}
