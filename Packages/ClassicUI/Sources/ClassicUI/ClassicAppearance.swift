import AppKit

/// The Mac OS 9 Platinum theme. One kit — not a pile of optional tokens.
public struct ClassicAppearance: Equatable {
    public var colors: ClassicColors
    public var metrics: ClassicMetrics
    public var typography: ClassicTypography

    public init(
        colors: ClassicColors = .standard,
        metrics: ClassicMetrics = .standard,
        typography: ClassicTypography = .standard
    ) {
        self.colors = colors
        self.metrics = metrics
        self.typography = typography
    }

    public static let standard = ClassicAppearance()
}
