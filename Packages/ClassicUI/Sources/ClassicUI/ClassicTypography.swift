import AppKit
import CoreText

public struct ClassicTypography: Equatable {
    public var title: NSFont
    public var body: NSFont
    public var small: NSFont

    public init(
        title: NSFont = ClassicTypography.chicago(ofSize: 12),
        body: NSFont = ClassicTypography.chicago(ofSize: 12),
        small: NSFont = ClassicTypography.chicago(ofSize: 10)
    ) {
        self.title = title
        self.body = body
        self.small = small
    }

    public static let standard = ClassicTypography()

    public static func chicago(ofSize size: CGFloat) -> NSFont {
        ClassicFontRegistry.chicago(ofSize: size)
    }

    public static func font(size: CGFloat, weight: NSFont.Weight) -> NSFont {
        _ = weight
        return chicago(ofSize: size)
    }
}

enum ClassicFontRegistry {
    private static let registration: Void = {
        registerBundledChicago()
    }()

    static func chicago(ofSize size: CGFloat) -> NSFont {
        _ = registration
        return NSFont(name: "ChicagoFLF", size: size)
            ?? NSFont(name: "Chicago", size: size)
            ?? NSFont.systemFont(ofSize: size, weight: .bold)
    }

    private static func registerBundledChicago() {
        guard let url = Bundle.module.url(forResource: "ChicagoFLF", withExtension: "ttf") else {
            return
        }
        CTFontManagerRegisterFontsForURL(url as CFURL, .process, nil)
    }
}

enum ClassicDrawing {
    static func withCrispText(_ draw: () -> Void) {
        guard let context = NSGraphicsContext.current?.cgContext else {
            draw()
            return
        }
        context.saveGState()
        context.setShouldSmoothFonts(false)
        context.setAllowsFontSmoothing(false)
        context.setShouldAntialias(false)
        draw()
        context.restoreGState()
    }

    /// Top-left origin for `NSString.draw(at:)` so caps sit in the middle of `rect`.
    static func originForCapCenteredText(
        _ text: String,
        font: NSFont,
        in rect: NSRect
    ) -> NSPoint {
        let width = ceil(text.size(withAttributes: [.font: font]).width)
        let x = (rect.midX - width / 2).rounded(.down)
        let y = (rect.midY - font.ascender + font.capHeight / 2).rounded(.down)
        return NSPoint(x: x, y: y)
    }
}
