import AppKit
import AppPlugins
import ChatCore
import ClassicUI
import Foundation

/// BananaWars — Dopewars, but the product is produce.
public final class BananaWarsPlugin: AppPlugin {
    public static let pluginID = "bananawars"
    private static let autosaveName = "BananaWars"
    private static let windowVisibleKey = "windowVisible"

    public let metadata = PluginMetadata(
        id: pluginID,
        name: "BananaWars",
        version: "1.0",
        summary: "Buy low, sell high, dodge vegans. Frozen bananas are the serious money."
    )

    private weak var host: (any PluginHost)?
    private weak var controller: BananaWarsController?

    public init() {}

    public func activate(host: any PluginHost) {
        self.host = host
        restoreIfNeeded()
    }

    public func deactivate() {
        host?.dismissWindow(pluginID: metadata.id, autosaveName: Self.autosaveName)
        controller = nil
        host = nil
    }

    public func sessionDidChange(signedIn: Bool) {
        if signedIn {
            restoreIfNeeded()
        } else {
            host?.dismissWindow(pluginID: metadata.id, autosaveName: Self.autosaveName)
            controller = nil
        }
    }

    public func menuItems(host: any PluginHost) -> [PluginMenuItem] {
        [
            PluginMenuItem(
                title: "BananaWars",
                keyEquivalent: "r",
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
        let content = BananaWarsController(
            appearance: host.appearance,
            defaults: defaults
        )
        controller = content
        setWindowVisible(true)
        host.presentWindow(
            pluginID: metadata.id,
            title: "BananaWars",
            content: content,
            contentSize: NSSize(width: 760, height: 560),
            minSize: NSSize(width: 680, height: 500),
            autosaveName: Self.autosaveName,
            onDidClose: { [weak self] in
                self?.setWindowVisible(false)
                self?.controller = nil
            }
        )
    }

    private func setWindowVisible(_ visible: Bool) {
        host?.defaults(forPluginID: metadata.id).set(visible, forKey: Self.windowVisibleKey)
    }
}
