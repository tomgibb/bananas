import AppKit

/// Platinum palette from the Mac OS 9 Figma UI kit (Michael Feeney).
/// Grays, 1px black outlines, white highlights, Azul (`#333399`) selection.
public struct ClassicColors: Equatable {
    public var windowBorder: NSColor
    public var windowBackground: NSColor
    public var controlFace: NSColor
    public var controlFaceDisabled: NSColor
    public var controlBackground: NSColor
    public var pressedFill: NSColor
    public var highlight: NSColor
    public var shadow: NSColor
    public var selectedBackground: NSColor
    /// Menu list selection — Figma Colours / Azul `#333399`.
    public var menuSelectedBackground: NSColor
    public var selectedText: NSColor
    public var titleBarFill: NSColor
    public var titleBarFillInactive: NSColor
    public var ridge: NSColor
    public var ridgeLight: NSColor
    public var ridgeInactive: NSColor
    public var ridgeInactiveLight: NSColor
    public var title: NSColor
    public var titleInactive: NSColor
    public var bodyText: NSColor
    public var disabledText: NSColor
    public var errorText: NSColor
    public var accent: NSColor

    public init(
        windowBorder: NSColor = ClassicColors.rgb(38, 38, 38),
        windowBackground: NSColor = ClassicColors.rgb(221, 221, 221),
        controlFace: NSColor = ClassicColors.rgb(221, 221, 221),
        controlFaceDisabled: NSColor = ClassicColors.rgb(209, 209, 209),
        controlBackground: NSColor = ClassicColors.rgb(255, 255, 255),
        pressedFill: NSColor = ClassicColors.rgb(187, 187, 187),
        highlight: NSColor = ClassicColors.rgb(255, 255, 255),
        shadow: NSColor = ClassicColors.rgb(136, 136, 136),
        selectedBackground: NSColor = ClassicColors.rgb(51, 51, 153),
        menuSelectedBackground: NSColor = ClassicColors.rgb(51, 51, 153),
        selectedText: NSColor = ClassicColors.rgb(255, 255, 255),
        titleBarFill: NSColor = ClassicColors.rgb(204, 204, 204),
        titleBarFillInactive: NSColor = ClassicColors.rgb(204, 204, 204),
        ridge: NSColor = ClassicColors.rgb(153, 153, 153),
        ridgeLight: NSColor = ClassicColors.rgb(221, 221, 221),
        ridgeInactive: NSColor = ClassicColors.rgb(187, 187, 187),
        ridgeInactiveLight: NSColor = ClassicColors.rgb(221, 221, 221),
        title: NSColor = ClassicColors.rgb(38, 38, 38),
        titleInactive: NSColor = ClassicColors.rgb(89, 89, 89),
        bodyText: NSColor = ClassicColors.rgb(38, 38, 38),
        disabledText: NSColor = ClassicColors.rgb(115, 115, 115),
        errorText: NSColor = ClassicColors.rgb(176, 0, 0),
        accent: NSColor = ClassicColors.rgb(49, 106, 197)
    ) {
        self.windowBorder = windowBorder
        self.windowBackground = windowBackground
        self.controlFace = controlFace
        self.controlFaceDisabled = controlFaceDisabled
        self.controlBackground = controlBackground
        self.pressedFill = pressedFill
        self.highlight = highlight
        self.shadow = shadow
        self.selectedBackground = selectedBackground
        self.menuSelectedBackground = menuSelectedBackground
        self.selectedText = selectedText
        self.titleBarFill = titleBarFill
        self.titleBarFillInactive = titleBarFillInactive
        self.ridge = ridge
        self.ridgeLight = ridgeLight
        self.ridgeInactive = ridgeInactive
        self.ridgeInactiveLight = ridgeInactiveLight
        self.title = title
        self.titleInactive = titleInactive
        self.bodyText = bodyText
        self.disabledText = disabledText
        self.errorText = errorText
        self.accent = accent
    }

    public static let standard = ClassicColors()

    public static func rgb(_ r: Int, _ g: Int, _ b: Int) -> NSColor {
        NSColor(
            calibratedRed: CGFloat(r) / 255,
            green: CGFloat(g) / 255,
            blue: CGFloat(b) / 255,
            alpha: 1
        )
    }
}
