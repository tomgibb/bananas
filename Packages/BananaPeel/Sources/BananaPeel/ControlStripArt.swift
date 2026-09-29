import AppKit
import Foundation
import ImageIO

/// Loads the strip faceplate PNGs at their exact pixel size (1 point per pixel).
/// Nothing is shown unless `strip.png` is present in Resources.
enum ControlStripArt {
    /// On-screen width of the expanded strip. The calibrator sizes itself separately.
    static let displayWidth: CGFloat = 500

    private static let stripName = "strip"
    private static let collapsedName = "strip-collapsed"

    /// Display size for a plate, width locked to `displayWidth`, height from the PNG aspect.
    static func displaySize(forPixelSize pixelSize: NSSize) -> NSSize {
        guard pixelSize.width > 0 else { return pixelSize }
        let scale = displayWidth / pixelSize.width
        return NSSize(width: displayWidth, height: (pixelSize.height * scale).rounded())
    }

    static var hasStripPlate: Bool {
        plateURL(named: stripName) != nil
    }

    static func stripPlate() -> NSImage? {
        plate(named: stripName)
    }

    static func collapsedPlate() -> NSImage? {
        plate(named: collapsedName)
    }

    static var stripPixelSize: NSSize? {
        pixelSize(named: stripName)
    }

    static var collapsedPixelSize: NSSize? {
        pixelSize(named: collapsedName)
    }

    /// Design size for calibration dumps — prefers live PNG pixels, else layout constant.
    static var designSize: CGSize {
        if let pixel = stripPixelSize { return pixel }
        return ControlStripLayout.designSize
    }

    private static func plate(named name: String) -> NSImage? {
        guard let url = plateURL(named: name),
              let image = NSImage(contentsOf: url),
              let pixel = pixelSize(named: name)
        else { return nil }
        image.size = pixel
        image.isTemplate = false
        return image
    }

    private static func plateURL(named name: String) -> URL? {
        Bundle.module.url(forResource: name, withExtension: "png")
    }

    private static func pixelSize(named name: String) -> NSSize? {
        guard let url = plateURL(named: name),
              let source = CGImageSourceCreateWithURL(url as CFURL, nil),
              let properties = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any],
              let width = properties[kCGImagePropertyPixelWidth] as? CGFloat,
              let height = properties[kCGImagePropertyPixelHeight] as? CGFloat,
              width > 0, height > 0
        else { return nil }
        return NSSize(width: width, height: height)
    }
}
