import AppKit
import AppPlugins
import ChatCore
import ClassicUI
import Foundation

/// Banana Blaster — 1998 Battlezone-style banana tank combat.
public final class BananaBlasterPlugin: AppPlugin {
    public static let pluginID = "bananablaster"
    private static let autosaveName = "BananaBlaster"
    private static let windowVisibleKey = "windowVisible"

    public let metadata = PluginMetadata(
        id: pluginID,
        name: "Banana Blaster",
        version: "1.1",
        summary: "1998 Battlezone-style tank combat. Drive the banana. Shoot stuff."
    )

    private weak var host: (any PluginHost)?
    private weak var controller: BananaBlasterController?

    public init() {}

    public func activate(host: any PluginHost) {
        self.host = host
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
                title: "BananaBlaster",
                keyEquivalent: "b",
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
        let content = BananaBlasterController(
            appearance: host.appearance,
            defaults: defaults
        )
        controller = content
        setWindowVisible(true)
        host.presentWindow(
            pluginID: metadata.id,
            title: "Banana Blaster",
            content: content,
            contentSize: NSSize(width: 800, height: 600),
            minSize: NSSize(width: 640, height: 480),
            autosaveName: Self.autosaveName,
            contentAspectRatio: NSSize(width: 4, height: 3),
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
}
