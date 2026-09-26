import AppKit
import AppPlugins
import ChatCore
import ClassicUI
import Foundation

/// Banana Dark — After Dark-style CSS screensavers with banana placeholders.
public final class BananaDarkPlugin: AppPlugin {
    public static let pluginID = "bananadark"
    private static let autosaveName = "BananaDark"
    private static let windowVisibleKey = "windowVisible"

    public let metadata = PluginMetadata(
        id: pluginID,
        name: "Banana Dark",
        version: "1.0",
        summary: "Bryan Braun’s after-dark-css gallery in WKWebView (After Dark © Berkeley Systems)."
    )

    private weak var host: (any PluginHost)?
    private weak var controller: BananaDarkController?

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
                title: "Banana Dark",
                keyEquivalent: "d",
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
            controller?.launchFromMenu()
            return
        }

        let defaults = host.defaults(forPluginID: metadata.id)
        let content = BananaDarkController(
            appearance: host.appearance,
            defaults: defaults
        )
        controller = content
        setWindowVisible(true)
        host.presentWindow(
            pluginID: metadata.id,
            title: "BananaDark",
            content: content,
            contentSize: BananaDarkController.launcherSize,
            minSize: BananaDarkController.launcherSize,
            autosaveName: Self.autosaveName,
            isResizable: false,
            onDidClose: { [weak self] in
                self?.setWindowVisible(false)
                self?.controller?.tearDown()
                self?.controller = nil
            }
        )
    }

    private func setWindowVisible(_ visible: Bool) {
        host?.defaults(forPluginID: metadata.id).set(visible, forKey: Self.windowVisibleKey)
    }
}
