import AppKit
import AppPlugins
import ChatCore
import ClassicUI
import Foundation

/// BananaScope — 1990s demoscene visualizer.
public final class BananaScopePlugin: AppPlugin {
    public static let pluginID = "bananascope"
    private static let legacyPluginID = "bananasplit"
    private static let autosaveName = "BananaScope"
    private static let windowVisibleKey = "windowVisible"

    public let metadata = PluginMetadata(
        id: pluginID,
        name: "BananaScope",
        version: "1.0",
        summary: "Metal demoscene effects plus MilkDrop (projectM), optionally synced to BananaPlayer."
    )

    private weak var host: (any PluginHost)?
    private weak var controller: BananaScopeController?

    public init() {}

    public func activate(host: any PluginHost) {
        self.host = host
        migrateLegacyDefaults()
        restoreIfNeeded()
    }

    public func deactivate() {
        host?.dismissWindow(pluginID: metadata.id, autosaveName: Self.autosaveName)
        controller?.tearDown()
        controller = nil
        host = nil
    }

    public func sessionDidChange(signedIn: Bool) {
        if signedIn {
            restoreIfNeeded()
        } else {
            host?.dismissWindow(pluginID: metadata.id, autosaveName: Self.autosaveName)
            controller?.tearDown()
            controller = nil
        }
    }

    public func menuItems(host: any PluginHost) -> [PluginMenuItem] {
        [
            PluginMenuItem(
                title: "BananaScope",
                keyEquivalent: "s",
                keyEquivalentModifierMask: [.command, .shift]
            ) { [weak self] in
                self?.toggle()
            },
        ]
    }

    public func appearanceDidChange(_ appearance: Appearance) {
        controller?.applyAppearance(appearance)
    }

    private func restoreIfNeeded() {
        guard let host,
              host.defaults(forPluginID: metadata.id).bool(forKey: Self.windowVisibleKey),
              host.signedInUsername != nil
        else { return }
        open()
    }

    private func toggle() {
        guard let host else { return }
        if host.isWindowVisible(pluginID: metadata.id, autosaveName: Self.autosaveName) {
            setWindowVisible(false)
            host.dismissWindow(pluginID: metadata.id, autosaveName: Self.autosaveName)
            controller?.tearDown()
            controller = nil
        } else {
            open()
        }
    }

    private func open() {
        guard let host, host.signedInUsername != nil else { return }
        if host.isWindowVisible(pluginID: metadata.id, autosaveName: Self.autosaveName) {
            host.orderFrontWindow(pluginID: metadata.id, autosaveName: Self.autosaveName)
            return
        }

        let defaults = host.defaults(forPluginID: metadata.id)
        let content = BananaScopeController(
            appearance: host.appearance,
            defaults: defaults
        )
        controller = content
        setWindowVisible(true)
        host.presentWindow(
            pluginID: metadata.id,
            title: "BananaScope",
            content: content,
            contentSize: NSSize(width: 720, height: 480),
            minSize: NSSize(width: 400, height: 280),
            autosaveName: Self.autosaveName,
            contentAspectRatio: nil,
            onDidClose: { [weak self] in
                self?.controller?.tearDown()
                self?.setWindowVisible(false)
                self?.controller = nil
            }
        )
    }

    private func setWindowVisible(_ visible: Bool) {
        host?.defaults(forPluginID: metadata.id).set(visible, forKey: Self.windowVisibleKey)
    }

    /// Keep effect, palette, and window state from the BananaSplit prefs namespace.
    private func migrateLegacyDefaults() {
        let defaults = UserDefaults.standard
        let oldPrefix = "plugin.\(Self.legacyPluginID)."
        let newPrefix = "plugin.\(Self.pluginID)."
        for (key, value) in defaults.dictionaryRepresentation() where key.hasPrefix(oldPrefix) {
            let newKey = newPrefix + key.dropFirst(oldPrefix.count)
            if defaults.object(forKey: newKey) == nil {
                defaults.set(value, forKey: newKey)
            }
        }
    }
}
