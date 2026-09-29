import AppKit
import ChatCore
import ChatPersistence
import ClassicUI

enum AvatarStore {
    static func save(_ jpeg: Data, for username: Username) {
        guard let url = url(for: username) else { return }
        try? jpeg.write(to: url, options: .atomic)
    }

    static func load(for username: Username) -> Data? {
        guard let url = url(for: username) else { return nil }
        return try? Data(contentsOf: url)
    }

    static func image(for username: Username) -> NSImage? {
        guard let data = load(for: username) else { return nil }
        return NSImage(data: data)
    }

    static func jpeg(from image: NSImage, dimension: CGFloat = 96) -> Data? {
        let size = NSSize(width: dimension, height: dimension)
        let bitmap = NSBitmapImageRep(
            bitmapDataPlanes: nil,
            pixelsWide: Int(dimension),
            pixelsHigh: Int(dimension),
            bitsPerSample: 8,
            samplesPerPixel: 4,
            hasAlpha: true,
            isPlanar: false,
            colorSpaceName: .deviceRGB,
            bytesPerRow: 0,
            bitsPerPixel: 0
        )
        guard let bitmap else { return nil }
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: bitmap)
        NSColor.white.setFill()
        NSRect(origin: .zero, size: size).fill()
        let imageSize = image.size
        if imageSize.width > 0, imageSize.height > 0 {
            let scale = max(dimension / imageSize.width, dimension / imageSize.height)
            let scaled = NSSize(width: imageSize.width * scale, height: imageSize.height * scale)
            let origin = NSPoint(x: (dimension - scaled.width) / 2, y: (dimension - scaled.height) / 2)
            image.draw(in: NSRect(origin: origin, size: scaled), from: .zero, operation: .copy, fraction: 1)
        }
        NSGraphicsContext.restoreGraphicsState()
        return bitmap.representation(using: .jpeg, properties: [.compressionFactor: 0.7])
    }

    private static func url(for username: Username) -> URL? {
        let root = ApplicationSupportRoot.url.appendingPathComponent("avatars", isDirectory: true)
        try? FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        return root.appendingPathComponent("\(username.rawValue).jpg")
    }
}

final class AvatarView: NSView {
    var image: NSImage? {
        didSet { needsDisplay = true }
    }

    var initials: String = "" {
        didSet { needsDisplay = true }
    }

    var classic: Bool = false {
        didSet { needsDisplay = true }
    }

    override var isFlipped: Bool { true }

    override func draw(_ dirtyRect: NSRect) {
        let bounds = self.bounds.insetBy(dx: 0.5, dy: 0.5)
        let radius = min(bounds.width, bounds.height) / 2
        let path = NSBezierPath(roundedRect: bounds, xRadius: radius, yRadius: radius)
        path.addClip()
        if let image {
            image.draw(
                in: bounds,
                from: .zero,
                operation: .sourceOver,
                fraction: 1,
                respectFlipped: true,
                hints: nil
            )
        } else {
            (classic ? NSColor(calibratedWhite: 0.75, alpha: 1) : NSColor.tertiaryLabelColor).setFill()
            bounds.fill()
            let letter = String(initials.prefix(1)).uppercased()
            let pointSize = max(8, (bounds.height * 0.5).rounded(.down))
            let font = classic
                ? ClassicTypography.charcoal(ofSize: pointSize)
                : NSFont.systemFont(ofSize: pointSize, weight: .medium)
            let color = classic ? ClassicColors.standard.bodyText : NSColor.labelColor
            let size = letter.size(withAttributes: [.font: font])
            let origin = NSPoint(x: bounds.midX - size.width / 2, y: bounds.midY - size.height / 2)
            if classic {
                ClassicDrawing.drawPixelString(
                    letter,
                    at: origin,
                    attributes: [.font: font, .foregroundColor: color],
                    in: self
                )
            } else {
                letter.draw(
                    at: origin,
                    withAttributes: [.font: font, .foregroundColor: color]
                )
            }
        }
        if classic {
            NSColor.black.setStroke()
            path.lineWidth = 1
            path.stroke()
        }
    }
}
