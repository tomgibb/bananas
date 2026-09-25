import AppKit

/// Layout numbers from the Mac OS 9 Figma kit (Michael Feeney).
/// Buttons hug their title plus 8px caps, min 58px; fields fill the container and pad 5px.
public struct ClassicMetrics: Sendable, Equatable {
    public var titleBarHeight: CGFloat
    public var titleBarRidgeCount: Int
    public var titleBarRidgePitch: CGFloat
    public var rowHeight: CGFloat
    public var cornerRadius: CGFloat
    public var separatorThickness: CGFloat
    public var windowBorderWidth: CGFloat
    public var windowFrameWidth: CGFloat
    public var widgetSize: CGFloat
    public var widgetInset: CGFloat
    public var widgetTrailingInset: CGFloat
    public var widgetGap: CGFloat
    public var growBoxSize: CGFloat
    public var spacingSmall: CGFloat
    public var spacingMedium: CGFloat
    public var buttonFaceHeight: CGFloat
    public var buttonCapWidth: CGFloat
    public var buttonCornerRadius: CGFloat
    public var buttonMinWidth: CGFloat
    /// HTML `.action` vertical padding: `--window-padding-size / 2`.
    public var buttonPaddingY: CGFloat
    public var defaultRing: CGFloat
    public var wellInset: CGFloat
    public var fieldInset: CGFloat
    public var fieldHeight: CGFloat
    public var listIconSize: CGFloat
    public var listRowHeight: CGFloat
    public var listRowHeightWithStatus: CGFloat
    public var labelHeight: CGFloat
    public var checkboxSize: CGFloat
    public var progressHeight: CGFloat
    public var sliderHeight: CGFloat
    public var sliderThumbWidth: CGFloat
    public var sliderThumbHeight: CGFloat
    public var menuRowHeight: CGFloat
    public var menuItemGap: CGFloat
    public var dialogInset: CGFloat
    public var contentInset: CGFloat
    public var stackSpacing: CGFloat
    public var labelSpacing: CGFloat
    public var fieldStackSpacing: CGFloat
    public var buttonGap: CGFloat
    public var dialogWidth: CGFloat

    public init(
        titleBarHeight: CGFloat = 19,
        titleBarRidgeCount: Int = 6,
        titleBarRidgePitch: CGFloat = 2,
        rowHeight: CGFloat = 16,
        cornerRadius: CGFloat = 0,
        separatorThickness: CGFloat = 2,
        windowBorderWidth: CGFloat = 1,
        windowFrameWidth: CGFloat = 4,
        widgetSize: CGFloat = 13,
        widgetInset: CGFloat = 3,
        widgetTrailingInset: CGFloat = 4,
        widgetGap: CGFloat = 4,
        growBoxSize: CGFloat = 16,
        spacingSmall: CGFloat = 6,
        spacingMedium: CGFloat = 12,
        buttonFaceHeight: CGFloat = 20,
        buttonCapWidth: CGFloat = 8,
        buttonCornerRadius: CGFloat = 6,
        buttonMinWidth: CGFloat = 58,
        buttonPaddingY: CGFloat = 3,
        defaultRing: CGFloat = 2,
        wellInset: CGFloat = 2,
        fieldInset: CGFloat = 5,
        fieldHeight: CGFloat = 22,
        listIconSize: CGFloat = 20,
        listRowHeight: CGFloat = 26,
        listRowHeightWithStatus: CGFloat = 32,
        labelHeight: CGFloat = 16,
        checkboxSize: CGFloat = 12,
        progressHeight: CGFloat = 12,
        sliderHeight: CGFloat = 14,
        sliderThumbWidth: CGFloat = 11,
        sliderThumbHeight: CGFloat = 13,
        menuRowHeight: CGFloat = 24,
        menuItemGap: CGFloat = 1,
        dialogInset: CGFloat = 20,
        contentInset: CGFloat = 12,
        stackSpacing: CGFloat = 10,
        labelSpacing: CGFloat = 5,
        fieldStackSpacing: CGFloat = 6,
        buttonGap: CGFloat = 12,
        dialogWidth: CGFloat = 320
    ) {
        self.titleBarHeight = titleBarHeight
        self.titleBarRidgeCount = titleBarRidgeCount
        self.titleBarRidgePitch = titleBarRidgePitch
        self.rowHeight = rowHeight
        self.cornerRadius = cornerRadius
        self.separatorThickness = separatorThickness
        self.windowBorderWidth = windowBorderWidth
        self.windowFrameWidth = windowFrameWidth
        self.widgetSize = widgetSize
        self.widgetInset = widgetInset
        self.widgetTrailingInset = widgetTrailingInset
        self.widgetGap = widgetGap
        self.growBoxSize = growBoxSize
        self.spacingSmall = spacingSmall
        self.spacingMedium = spacingMedium
        self.buttonFaceHeight = buttonFaceHeight
        self.buttonCapWidth = buttonCapWidth
        self.buttonCornerRadius = buttonCornerRadius
        self.buttonMinWidth = buttonMinWidth
        self.buttonPaddingY = buttonPaddingY
        self.defaultRing = defaultRing
        self.wellInset = wellInset
        self.fieldInset = fieldInset
        self.fieldHeight = fieldHeight
        self.listIconSize = listIconSize
        self.listRowHeight = listRowHeight
        self.listRowHeightWithStatus = listRowHeightWithStatus
        self.labelHeight = labelHeight
        self.checkboxSize = checkboxSize
        self.progressHeight = progressHeight
        self.sliderHeight = sliderHeight
        self.sliderThumbWidth = sliderThumbWidth
        self.sliderThumbHeight = sliderThumbHeight
        self.menuRowHeight = menuRowHeight
        self.menuItemGap = menuItemGap
        self.dialogInset = dialogInset
        self.contentInset = contentInset
        self.stackSpacing = stackSpacing
        self.labelSpacing = labelSpacing
        self.fieldStackSpacing = fieldStackSpacing
        self.buttonGap = buttonGap
        self.dialogWidth = dialogWidth
    }

    /// Sign-in banner well height for a 4:3 image, capped at 300pt wide.
    public var bannerHeight: CGFloat {
        min(dialogWidth - dialogInset * 2, 300) * 3 / 4
    }

    public static let standard = ClassicMetrics()

    /// Tallest push button (primary / default ring). Secondary buttons use
    /// `pushButtonSize(title:isDefault:).height`.
    public var buttonHeight: CGFloat {
        pushButtonSize(title: "OK", isDefault: true).height
    }

    /// Well height that fits Charcoal plus the kit’s 5px inset.
    public var fittedFieldHeight: CGFloat {
        let font = ClassicTypography.standard.body
        let line = max(ceil(font.ascender - font.descender), ceil(font.pointSize))
        return max(fieldHeight, fieldInset * 2 + line)
    }

    /// Width and height of a checkbox plus its label.
    public func sizeOfCheckbox(title: String, font: NSFont = ClassicTypography.standard.body) -> NSSize {
        let titleWidth = ceil((title as NSString).size(withAttributes: [.font: font]).width)
        let line = max(ceil(font.ascender - font.descender), checkboxSize)
        return NSSize(
            width: checkboxSize + spacingSmall + titleWidth,
            height: line
        )
    }
    /// HTML `.action` box: `padding: 3px 8px`, `border: 1px`, `min-height: 20`,
    /// `min-width: 58`. Height grows with Charcoal 14 so the padding is real.
    public func pushButtonSize(title: String, isDefault: Bool) -> NSSize {
        let font = ClassicTypography.standard.button
        let titleWidth = ceil((title as NSString).size(withAttributes: [.font: font]).width)
        let line = ceil(font.ascender - font.descender)
        let border = windowBorderWidth
        let ring = isDefault ? defaultRing * 2 : 0
        let faceWidth = max(buttonMinWidth, titleWidth + buttonCapWidth * 2 + border * 2)
        let faceHeight = max(buttonFaceHeight, line + buttonPaddingY * 2 + border * 2)
        return NSSize(
            width: faceWidth + ring,
            height: faceHeight + ring
        )
    }

    public func pushButtonContentRect(forFace face: NSRect) -> NSRect {
        face.insetBy(
            dx: windowBorderWidth + buttonCapWidth,
            dy: windowBorderWidth + buttonPaddingY
        )
    }

    public var shadedWindowHeight: CGFloat {
        titleBarHeight + windowBorderWidth * 2
    }

    public var chromeHeight: CGFloat {
        titleBarHeight + windowFrameWidth
    }
}
