import Foundation

/// Identity and marketing copy for a plugin. Stable `id` values are prefs namespaces.
public struct PluginMetadata: Sendable, Hashable {
    public let id: String
    public let name: String
    public let version: String
    public let summary: String

    public init(id: String, name: String, version: String, summary: String) {
        self.id = id
        self.name = name
        self.version = version
        self.summary = summary
    }
}
