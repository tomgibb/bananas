import AppKit

/// BananaTime visual knobs — edit here.
enum BananaTimeTypeTuning {
    /// Digital face font size as a fraction of the shorter face side.
    static let ledFontScale: CGFloat = 0.42
    /// Nudge the digital time block off center, as a fraction of the shorter face side.
    /// Negative raises it.
    static let ledVerticalOffsetScale: CGFloat = -0.06
    /// Soft red bloom around LED digits. `0` disables glow.
    static let ledGlowRadius: CGFloat = 10
    /// Glow alpha (0…1). Multiplied onto the LED color for the bloom pass.
    static let ledGlowOpacity: CGFloat = 0.65
    /// Timezone popup alpha in digital mode. A latched ClassicButton is `#DDD`
    /// with a 60% black wash (`221 * 0.40 ≈ #58`). Over the black digital field
    /// the same luminance is `#DDD` at this alpha — not `pressedFill` `#BBB`.
    static let dimmedControlAlpha: CGFloat = 0.40
}
