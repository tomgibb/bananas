import AppKit

/// Semantic metrics for Classic presentation. Keep this set small.
/// Numbers follow Mac OS 8/9 Platinum (19px title bar, 4px frame, 13px widgets).
public struct ClassicMetrics: Sendable, Equatable {
    public var titleBarHeight: CGFloat
    public var rowHeight: CGFloat
    public var cornerRadius: CGFloat
    public var separatorThickness: CGFloat
    public var windowBorderWidth: CGFloat
    public var windowFrameWidth: CGFloat
    public var widgetSize: CGFloat
    public var widgetInset: CGFloat
    public var widgetGap: CGFloat
    public var growBoxSize: CGFloat
    public var spacingSmall: CGFloat
    public var spacingMedium: CGFloat
    public var buttonHeight: CGFloat
    public var buttonCornerRadius: CGFloat
    public var fieldHeight: CGFloat

    public init(
        titleBarHeight: CGFloat = 19,
        rowHeight: CGFloat = 16,
        cornerRadius: CGFloat = 0,
        separatorThickness: CGFloat = 2,
        windowBorderWidth: CGFloat = 1,
        windowFrameWidth: CGFloat = 4,
        widgetSize: CGFloat = 13,
        widgetInset: CGFloat = 4,
        widgetGap: CGFloat = 6,
        growBoxSize: CGFloat = 16,
        spacingSmall: CGFloat = 8,
        spacingMedium: CGFloat = 12,
        buttonHeight: CGFloat = 22,
        buttonCornerRadius: CGFloat = 5,
        fieldHeight: CGFloat = 26
    ) {
        self.titleBarHeight = titleBarHeight
        self.rowHeight = rowHeight
        self.cornerRadius = cornerRadius
        self.separatorThickness = separatorThickness
        self.windowBorderWidth = windowBorderWidth
        self.windowFrameWidth = windowFrameWidth
        self.widgetSize = widgetSize
        self.widgetInset = widgetInset
        self.widgetGap = widgetGap
        self.growBoxSize = growBoxSize
        self.spacingSmall = spacingSmall
        self.spacingMedium = spacingMedium
        self.buttonHeight = buttonHeight
        self.buttonCornerRadius = buttonCornerRadius
        self.fieldHeight = fieldHeight
    }

    public static let standard = ClassicMetrics()

    public var shadedWindowHeight: CGFloat {
        titleBarHeight + windowBorderWidth * 2
    }
}
