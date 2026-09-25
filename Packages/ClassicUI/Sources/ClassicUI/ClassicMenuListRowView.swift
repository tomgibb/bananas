import AppKit

/// Menu list row with Figma Azul (`#333399`) selection fill.
public final class ClassicMenuListRowView: NSTableRowView {
    public var appearanceTokens: ClassicAppearance = .standard

    public override func drawSelection(in dirtyRect: NSRect) {
        guard selectionHighlightStyle != .none else { return }
        let color = isEmphasized
            ? appearanceTokens.colors.menuSelectedBackground
            : appearanceTokens.colors.shadow
        color.setFill()
        bounds.fill()
    }

    public override var interiorBackgroundStyle: NSView.BackgroundStyle {
        isSelected ? .emphasized : .normal
    }
}
