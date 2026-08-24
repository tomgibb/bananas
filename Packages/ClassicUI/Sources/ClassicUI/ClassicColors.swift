import AppKit

/// Platinum / Mac OS 9 palette. Crisp 1px bevels, no novelty texture.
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

    public init(
        windowBorder: NSColor = NSColor(calibratedWhite: 0, alpha: 1),
        windowBackground: NSColor = NSColor(calibratedWhite: 0.87, alpha: 1),
        controlFace: NSColor = NSColor(calibratedWhite: 0.87, alpha: 1),
        controlFaceDisabled: NSColor = NSColor(calibratedWhite: 0.82, alpha: 1),
        controlBackground: NSColor = .white,
        pressedFill: NSColor = NSColor(calibratedWhite: 0.78, alpha: 1),
        highlight: NSColor = .white,
        shadow: NSColor = NSColor(calibratedWhite: 0.35, alpha: 1),
        selectedBackground: NSColor = NSColor(calibratedWhite: 0, alpha: 1),
        selectedText: NSColor = .white,
        titleBarFill: NSColor = NSColor(calibratedWhite: 0.78, alpha: 1),
        titleBarFillInactive: NSColor = NSColor(calibratedWhite: 0.87, alpha: 1),
        ridge: NSColor = NSColor(calibratedWhite: 0.12, alpha: 1),
        ridgeLight: NSColor = NSColor(calibratedWhite: 0.95, alpha: 1),
        ridgeInactive: NSColor = NSColor(calibratedWhite: 0.62, alpha: 1),
        ridgeInactiveLight: NSColor = NSColor(calibratedWhite: 0.92, alpha: 1),
        title: NSColor = NSColor(calibratedWhite: 0, alpha: 1),
        titleInactive: NSColor = NSColor(calibratedWhite: 0.35, alpha: 1),
        bodyText: NSColor = NSColor(calibratedWhite: 0, alpha: 1),
        disabledText: NSColor = NSColor(calibratedWhite: 0.45, alpha: 1)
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
    }

    public static let standard = ClassicColors()
}
