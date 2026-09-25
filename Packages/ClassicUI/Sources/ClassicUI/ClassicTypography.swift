import AppKit
import CoreText

public struct ClassicTypography: Equatable {
    public var title: NSFont
    public var body: NSFont
    /// HTML `.action` / `--ui-font-size: 14px`.
    public var button: NSFont
    public var small: NSFont
    /// Playlist / Menu list: FontStruct Geneva locked to its pixel grid.
    public var menu: NSFont

    public init(
        title: NSFont = ClassicTypography.charcoal(ofSize: 12),
        body: NSFont = ClassicTypography.charcoal(ofSize: 12),
        button: NSFont = ClassicTypography.charcoal(ofSize: 14),
        small: NSFont = ClassicTypography.charcoal(ofSize: 10),
        menu: NSFont = ClassicTypography.geneva(ofSize: 23)
    ) {
        self.title = title
        self.body = body
        self.button = button
        self.small = small
        self.menu = menu
    }

    public static let standard = ClassicTypography()

    public static func charcoal(ofSize size: CGFloat) -> NSFont {
        ClassicFontRegistry.charcoal(ofSize: size)
    }

    /// Alias kept for call sites; resolves to Charcoal.
    public static func chicago(ofSize size: CGFloat) -> NSFont {
        charcoal(ofSize: size)
    }

    /// Bundled Geneva 9.1. Prefer sizes that are multiples of 16 (16, 32, …)
    /// so design pixels land on whole points — other sizes are snapped.
    public static func geneva(ofSize size: CGFloat) -> NSFont {
        ClassicFontRegistry.geneva(ofSize: size)
    }

    /// Geneva at an exact point size (no 16pt grid snap). Use when Figma specifies
    /// non-grid sizes (e.g. Bio field 21–22, hints at 17).
    public static func genevaExact(ofSize size: CGFloat) -> NSFont {
        ClassicFontRegistry.genevaExact(ofSize: size)
    }

    public static func pixelta(ofSize size: CGFloat) -> NSFont {
        ClassicFontRegistry.pixelta(ofSize: size)
    }

    public static func antilag(ofSize size: CGFloat) -> NSFont {
        ClassicFontRegistry.antilag(ofSize: size)
    }

    public static func bananaNeue(ofSize size: CGFloat) -> NSFont {
        ClassicFontRegistry.bananaNeue(ofSize: size)
    }

    public static func bananaNeueBold(ofSize size: CGFloat) -> NSFont {
        ClassicFontRegistry.bananaNeueBold(ofSize: size)
    }

    public static func digiGroteskBoldCondensed(ofSize size: CGFloat) -> NSFont {
        ClassicFontRegistry.digiGroteskBoldCondensed(ofSize: size)
    }

    public static func terminus(ofSize size: CGFloat) -> NSFont {
        ClassicFontRegistry.terminus(ofSize: size)
    }

    public static func terminusBold(ofSize size: CGFloat) -> NSFont {
        ClassicFontRegistry.terminusBold(ofSize: size)
    }

    public static func terminusItalic(ofSize size: CGFloat) -> NSFont {
        ClassicFontRegistry.terminusItalic(ofSize: size)
    }

    public static func terminusBoldItalic(ofSize size: CGFloat) -> NSFont {
        ClassicFontRegistry.terminusBoldItalic(ofSize: size)
    }

    public static func font(size: CGFloat, weight: NSFont.Weight) -> NSFont {
        _ = weight
        return charcoal(ofSize: size)
    }
}

enum ClassicFontRegistry {
    private static let registration: Void = {
        registerBundledFont(resource: "Charcoal", extension: "ttf")
        registerBundledFont(resource: "Geneva", extension: "otf")
        registerBundledFont(resource: "Pixelta", extension: "ttf")
        registerBundledFont(resource: "Antilag", extension: "ttf")
        registerBundledFont(resource: "BananaNeue-Regular", extension: "otf")
        registerBundledFont(resource: "BananaNeue-Bold", extension: "otf")
        registerBundledFont(resource: "DigiGroteskBoldCondensed", extension: "ttf")
        registerBundledFont(resource: "Terminus", extension: "ttf")
        registerBundledFont(resource: "Terminus-Bold", extension: "ttf")
        registerBundledFont(resource: "Terminus-Italic", extension: "ttf")
        registerBundledFont(resource: "Terminus-BoldItalic", extension: "ttf")
    }()

    static func charcoal(ofSize size: CGFloat) -> NSFont {
        _ = registration
        return NSFont(name: "Charcoal", size: size)
            ?? NSFont.systemFont(ofSize: size, weight: .bold)
    }

    /// Profile page display type from BananaPublic Figma (“Times Pixel”).
    static func pixelta(ofSize size: CGFloat) -> NSFont {
        _ = registration
        return NSFont(name: "Pixelta-Regular", size: size)
            ?? NSFont(name: "Pixelta", size: size)
            ?? charcoal(ofSize: size)
    }

    static func antilag(ofSize size: CGFloat) -> NSFont {
        _ = registration
        return NSFont(name: "Antilag", size: size)
            ?? charcoal(ofSize: size)
    }

    static func bananaNeue(ofSize size: CGFloat) -> NSFont {
        _ = registration
        return NSFont(name: "BananaNeue-Regular", size: size)
            ?? NSFont(name: "BananaNeue", size: size)
            ?? charcoal(ofSize: size)
    }

    static func bananaNeueBold(ofSize size: CGFloat) -> NSFont {
        _ = registration
        return NSFont(name: "BananaNeue-Bold", size: size)
            ?? bananaNeue(ofSize: size)
    }

    static func digiGroteskBoldCondensed(ofSize size: CGFloat) -> NSFont {
        _ = registration
        return NSFont(name: "DigiGrotesk-BoldCondensed", size: size)
            ?? NSFont(name: "Digi Grotesk Bold Condensed", size: size)
            ?? charcoal(ofSize: size)
    }

    static func terminus(ofSize size: CGFloat) -> NSFont {
        _ = registration
        return NSFont(name: "TerminusTTF", size: size)
            ?? NSFont(name: "Terminus (TTF)", size: size)
            ?? charcoal(ofSize: size)
    }

    static func terminusBold(ofSize size: CGFloat) -> NSFont {
        _ = registration
        return NSFont(name: "TerminusTTF-Bold", size: size)
            ?? terminus(ofSize: size)
    }

    static func terminusItalic(ofSize size: CGFloat) -> NSFont {
        _ = registration
        return NSFont(name: "TerminusTTF-Italic", size: size)
            ?? terminus(ofSize: size)
    }

    static func terminusBoldItalic(ofSize size: CGFloat) -> NSFont {
        _ = registration
        return NSFont(name: "TerminusTTF-Bold-Italic", size: size)
            ?? terminusBold(ofSize: size)
    }

    static func geneva(ofSize size: CGFloat) -> NSFont {
        _ = registration
        // FontStruct Geneva 9.1 is drawn on a 16-unit design pixel inside a
        // 2000 UPM em (advances are multiples of 125). Point size must be a
        // multiple of 16 or stems land on fractional points and look “wack”
        // even with smoothing off. Do NOT scale by cap/em — that was the bug.
        let requestSize = genevaGridSize(for: size)
        return genevaNamed(ofSize: requestSize)
    }

    /// Exact size for Figma-matched UI that uses Geneva at non-grid sizes.
    static func genevaExact(ofSize size: CGFloat) -> NSFont {
        _ = registration
        return genevaNamed(ofSize: size)
    }

    private static func genevaNamed(ofSize size: CGFloat) -> NSFont {
        if let bundled = NSFont(name: "Geneva9.1", size: size)
            ?? NSFont(name: "Geneva 9.1", size: size) {
            return bundled
        }
        registerBundledFont(resource: "Geneva", extension: "otf")
        return NSFont(name: "Geneva9.1", size: size)
            ?? NSFont.monospacedSystemFont(ofSize: size, weight: .regular)
    }

    /// Snap to 16, 32, 48… (native Geneva 9 cell = 16pt).
    private static func genevaGridSize(for size: CGFloat) -> CGFloat {
        let cell: CGFloat = 16
        let steps = max(1, (size / cell).rounded())
        return steps * cell
    }

    private static func registerBundledFont(resource: String, extension ext: String) {
        guard let url = Bundle.module.url(forResource: resource, withExtension: ext) else {
            return
        }
        CTFontManagerRegisterFontsForURL(url as CFURL, .process, nil)
    }
}

public enum ClassicDrawing {
    /// Draw with font smoothing / antialiasing off. Only for true pixel fonts
    /// (e.g. FontStruct Geneva) — outline faces like Charcoal look worse aliased.
    public static func withCrispText(_ draw: () -> Void) {
        guard let nsContext = NSGraphicsContext.current else {
            draw()
            return
        }
        let context = nsContext.cgContext
        nsContext.saveGraphicsState()
        defer { nsContext.restoreGraphicsState() }

        nsContext.shouldAntialias = false
        context.setShouldAntialias(false)
        context.setAllowsAntialiasing(false)
        context.setShouldSmoothFonts(false)
        context.setAllowsFontSmoothing(false)
        context.setShouldSubpixelPositionFonts(false)
        context.setShouldSubpixelQuantizeFonts(false)
        context.setAllowsFontSubpixelPositioning(false)
        context.setAllowsFontSubpixelQuantization(false)
        context.interpolationQuality = .none
        draw()
    }

    /// Draw a string at a pixel-aligned origin with normal outline-font smoothing.
    public static func drawPixelString(
        _ string: String,
        at point: NSPoint,
        attributes: [NSAttributedString.Key: Any],
        in view: NSView
    ) {
        guard !string.isEmpty else { return }
        let origin = NSPoint(
            x: pixelAligned(point.x, in: view),
            y: pixelAligned(point.y, in: view)
        )
        (string as NSString).draw(at: origin, withAttributes: attributes)
    }

    /// Draw a string into a pixel-aligned rect with normal outline-font smoothing.
    public static func drawPixelString(
        _ string: String,
        in rect: NSRect,
        options: NSString.DrawingOptions,
        attributes: [NSAttributedString.Key: Any],
        in view: NSView
    ) {
        guard !string.isEmpty else { return }
        var drawRect = rect
        drawRect.origin.x = pixelAligned(rect.origin.x, in: view)
        drawRect.origin.y = pixelAligned(rect.origin.y, in: view)
        (string as NSString).draw(with: drawRect, options: options, attributes: attributes)
    }

    /// Snap a point into the view’s backing-pixel grid (avoids half-pixel blur on Retina).
    public static func pixelAligned(_ value: CGFloat, in view: NSView) -> CGFloat {
        let scale = view.window?.backingScaleFactor
            ?? view.superview?.window?.backingScaleFactor
            ?? NSScreen.main?.backingScaleFactor
            ?? 2
        return (value * scale).rounded(.toNearestOrAwayFromZero) / scale
    }

    /// Origin for `NSString.draw(at:)` so caps sit in the middle of `rect`.
    public static func originForCapCenteredText(
        _ text: String,
        font: NSFont,
        in rect: NSRect
    ) -> NSPoint {
        let width = ceil(text.size(withAttributes: [.font: font]).width)
        let x = (rect.midX - width / 2).rounded(.down)
        return NSPoint(x: x, y: capCenteredDrawY(font: font, in: rect))
    }

    /// Flipped and unflipped `draw(at:)` both treat this as the top of the em box.
    public static func capCenteredDrawY(font: NSFont, in rect: NSRect) -> CGFloat {
        (rect.midY - font.ascender + font.capHeight / 2).rounded(.down)
    }
}
