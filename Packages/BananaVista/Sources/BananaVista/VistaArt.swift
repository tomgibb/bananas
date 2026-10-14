import AppKit

/// Loads optional Bryce chrome PNGs from the package Resources/BryceArt folder.
enum VistaArt {
    static func image(_ name: String) -> NSImage? {
        if let url = Bundle.module.url(forResource: name, withExtension: "png", subdirectory: "BryceArt"),
           let image = NSImage(contentsOf: url)
        {
            return image
        }
        if let url = Bundle.module.url(forResource: name, withExtension: "png"),
           let image = NSImage(contentsOf: url)
        {
            return image
        }
        return nil
    }

    static func image(preferred: String, fallback: String) -> NSImage? {
        image(preferred) ?? image(fallback)
    }
}
