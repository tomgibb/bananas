import AppKit

/// Native table row with Platinum navy selection from the Figma kit.
public final class ClassicListRowView: NSTableRowView {
    public var appearanceTokens: ClassicAppearance = .standard

    public override func drawSelection(in dirtyRect: NSRect) {
        guard selectionHighlightStyle != .none else { return }
        let color = isEmphasized
            ? appearanceTokens.colors.selectedBackground
            : appearanceTokens.colors.shadow
        color.setFill()
        bounds.fill()
    }

    public override var interiorBackgroundStyle: NSView.BackgroundStyle {
        isSelected ? .emphasized : .normal
    }
}
