import AppKit

/// Shared token set consumed by Classic controls. Not a theme engine.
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
