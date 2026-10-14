import Foundation
import AppPlugins

/// One BananaBoat bookmark entry.
public struct BananaBoatBookmark: Codable, Identifiable, Equatable, Sendable {
    public let id: UUID
    public var title: String
    public var urlString: String

    public init(id: UUID = UUID(), title: String, urlString: String) {
        self.id = id
        self.title = title
        self.urlString = urlString
    }
}

/// Persists bookmarks as a JSON array in plugin-scoped UserDefaults.
public final class BananaBoatBookmarkManager {
    private static let storageKey = "bookmarksJSON"

    private let defaults: PluginDefaults

    public init(defaults: PluginDefaults) {
        self.defaults = defaults
    }

    public func load() -> [BananaBoatBookmark] {
        guard let raw = defaults.string(forKey: Self.storageKey),
              let data = raw.data(using: .utf8)
        else {
            return []
        }
        return (try? JSONDecoder().decode([BananaBoatBookmark].self, from: data)) ?? []
    }

    public func save(_ bookmarks: [BananaBoatBookmark]) {
        guard let data = try? JSONEncoder().encode(bookmarks),
              let raw = String(data: data, encoding: .utf8)
        else {
            return
        }
        defaults.set(raw, forKey: Self.storageKey)
    }

    @discardableResult
    public func add(title: String, urlString: String) -> BananaBoatBookmark {
        var bookmarks = load()
        let bookmark = BananaBoatBookmark(title: title, urlString: urlString)
        bookmarks.append(bookmark)
        save(bookmarks)
        return bookmark
    }

    public func remove(id: UUID) {
        var bookmarks = load()
        bookmarks.removeAll { $0.id == id }
        save(bookmarks)
    }
}

/// The page BananaBoat opens on launch. Unset values use clone.fyi.
public enum BananaBoatHomePage {
    public static let defaultURLString = "https://clone.fyi"
    private static let storageKey = "homeURL"

    public static func urlString(in defaults: PluginDefaults) -> String {
        let raw = defaults.string(forKey: storageKey)?
            .trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        return raw.isEmpty ? defaultURLString : raw
    }

    public static func save(_ urlString: String, defaults: PluginDefaults) {
        let trimmed = urlString.trimmingCharacters(in: .whitespacesAndNewlines)
        defaults.set(trimmed.isEmpty ? nil : trimmed, forKey: storageKey)
    }
}
