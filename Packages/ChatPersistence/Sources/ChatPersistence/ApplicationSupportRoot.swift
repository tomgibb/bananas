import Foundation

/// Application Support folder for Banana app data (`chat.sqlite`, avatars, sign-in art).
/// One-shot migrates from the legacy `Split` folder when present.
public enum ApplicationSupportRoot {
    public static let folderName = "Banana"
    private static let legacyFolderName = "Split"

    /// Resolved once: migrate legacy Split → Banana if needed, then ensure the directory exists.
    public static let url: URL = {
        let fm = FileManager.default
        let appSupport = fm.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        let banana = appSupport.appendingPathComponent(folderName, isDirectory: true)
        let legacy = appSupport.appendingPathComponent(legacyFolderName, isDirectory: true)

        if !fm.fileExists(atPath: banana.path), fm.fileExists(atPath: legacy.path) {
            try? fm.moveItem(at: legacy, to: banana)
        }
        try? fm.createDirectory(at: banana, withIntermediateDirectories: true)
        return banana
    }()
}
