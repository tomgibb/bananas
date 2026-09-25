import AppKit

/// Dopewars terminal palette. Swap these to retheme.
struct BananaWarsPalette {
    /// Grey desk behind the stats window (`#AAAAAA`).
    var field: NSColor
    /// Main stats window fill (dark charcoal `#1E1E1E`).
    var window: NSColor
    /// Double-line borders (`#FFFFFF`).
    var border: NSColor
    /// Day / Space on the grey field (`#000000`).
    var topBarText: NSColor
    /// Stats labels, values, headers inside the window (`#F6FF00`).
    var windowText: NSColor
    /// "Hey dude…" and A>–J> prices on the grey field (`#000000`).
    var marketText: NSColor
    /// Debt row text (`#FF5555`).
    var debtText: NSColor
    /// Mugging / theft / other losses on the grey market field (`#B00000`).
    var badText: NSColor
    /// "Will you B>uy…" prompt — darker magenta (`#AA00AA`).
    var promptText: NSColor

    static let dopewars = BananaWarsPalette(
        field: NSColor(srgbRed: 0xAA / 255, green: 0xAA / 255, blue: 0xAA / 255, alpha: 1),
        window: NSColor(srgbRed: 0x1E / 255, green: 0x1E / 255, blue: 0x1E / 255, alpha: 1),
        border: NSColor(srgbRed: 1, green: 1, blue: 1, alpha: 1),
        topBarText: NSColor(srgbRed: 0, green: 0, blue: 0, alpha: 1),
        windowText: NSColor(srgbRed: 0xF6 / 255, green: 0xFF / 255, blue: 0x00 / 255, alpha: 1),
        marketText: NSColor(srgbRed: 0, green: 0, blue: 0, alpha: 1),
        debtText: NSColor(srgbRed: 0xFF / 255, green: 0x55 / 255, blue: 0x55 / 255, alpha: 1),
        badText: NSColor(srgbRed: 0xB0 / 255, green: 0, blue: 0, alpha: 1),
        promptText: NSColor(srgbRed: 0xAA / 255, green: 0x00 / 255, blue: 0xAA / 255, alpha: 1)
    )
}
