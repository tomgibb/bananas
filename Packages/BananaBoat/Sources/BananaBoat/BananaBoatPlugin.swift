import AppKit
import AppPlugins
import ChatCore
import ClassicUI
import Foundation

/// BananaBrowse 2.2 — vintage fragile layout engine in Classic platinum chrome.
public final class BananaBoatPlugin: AppPlugin {
    public static let pluginID = "bananaboat"
    private static let autosaveName = "BananaBrowse"
    private static let windowVisibleKey = "windowVisible"

    public let metadata = PluginMetadata(
        id: pluginID,
        name: "BananaBrowse 2.2",
        version: "2.2",
        summary: "A deliberately fragile 1996 HTML engine in Mac OS 9 platinum chrome."
    )

    private weak var host: (any PluginHost)?
    private weak var controller: BananaBoatController?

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
                title: "BananaBrowse 2.2",
                keyEquivalent: "n",
                keyEquivalentModifierMask: [.command, .shift]
            ) { [weak self] in
                self?.toggleWindow()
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
        openWindow()
    }

    private func toggleWindow() {
        guard let host else { return }
        if host.isWindowVisible(pluginID: metadata.id, autosaveName: Self.autosaveName) {
            setWindowVisible(false)
            host.dismissWindow(pluginID: metadata.id, autosaveName: Self.autosaveName)
            controller = nil
        } else {
            openWindow()
        }
    }

    private func openWindow() {
        guard let host, host.signedInUsername != nil else { return }
        if host.isWindowVisible(pluginID: metadata.id, autosaveName: Self.autosaveName) {
            host.orderFrontWindow(pluginID: metadata.id, autosaveName: Self.autosaveName)
            return
        }

        let browser = BananaBoatController(
            appearance: host.appearance,
            defaults: host.defaults(forPluginID: metadata.id)
        )
        controller = browser
        setWindowVisible(true)
        host.presentWindow(
            pluginID: metadata.id,
            title: "BananaBrowse 2.2",
            content: browser,
            contentSize: NSSize(width: 640, height: 420),
            minSize: NSSize(width: 480, height: 280),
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
