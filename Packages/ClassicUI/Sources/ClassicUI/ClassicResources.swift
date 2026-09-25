import Foundation

/// Public access to ClassicUI bundled assets (fonts for profile HTML, etc.).
public enum ClassicResources {
    public static var bundle: Bundle { Bundle.module }

    /// Directory containing bundled Classic fonts (`Charcoal`, `Geneva`, `Pixelta`, `Antilag`, `BananaNeue`, …).
    public static var resourceDirectoryURL: URL? {
        bundle.resourceURL
    }
}
