import ChatCore
import Foundation

/// Owns registered plugins and fans out lifecycle / menu / appearance.
public final class PluginRegistry {
    private var plugins: [any AppPlugin] = []
    private weak var host: (any PluginHost)?

    public init() {}

    public var all: [any AppPlugin] { plugins }

    public func register(_ plugin: any AppPlugin) {
        precondition(
            !plugins.contains(where: { $0.metadata.id == plugin.metadata.id }),
            "Duplicate plugin id: \(plugin.metadata.id)"
        )
        plugins.append(plugin)
    }

    public func activateAll(host: any PluginHost) {
        self.host = host
        for plugin in plugins {
            plugin.activate(host: host)
        }
    }

    public func deactivateAll() {
        for plugin in plugins.reversed() {
            plugin.deactivate()
        }
        host = nil
    }

    public func appearanceDidChange(_ appearance: Appearance) {
        for plugin in plugins {
            plugin.appearanceDidChange(appearance)
        }
    }

    public func sessionDidChange(signedIn: Bool) {
        for plugin in plugins {
            plugin.sessionDidChange(signedIn: signedIn)
        }
    }

    public func menuSections() -> [(metadata: PluginMetadata, items: [PluginMenuItem])] {
        guard let host else { return [] }
        return plugins.compactMap { plugin in
            let items = plugin.menuItems(host: host)
            guard !items.isEmpty else { return nil }
            return (plugin.metadata, items)
        }
    }
}
