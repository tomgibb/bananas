import AppKit
import AppPlugins
import ChatCore
import ClassicUI
import Foundation

/// BananaSplit — 1990s demoscene visualizer.
public final class BananaSplitPlugin: AppPlugin {
    public static let pluginID = "bananasplit"
    private static let autosaveName = "BananaSplit"
    private static let windowVisibleKey = "windowVisible"

    public let metadata = PluginMetadata(
        id: pluginID,
        name: "BananaSplit",
        version: "1.0",
        summary: "A freaky 1990s fractal / demo visualizer, optionally synced to BananaPlayer."
    )

    private weak var host: (any PluginHost)?
    private weak var controller: BananaSplitController?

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
                title: "BananaSplit",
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
        let content = BananaSplitController(
            appearance: host.appearance,
            defaults: defaults
        )
        controller = content
        setWindowVisible(true)
        host.presentWindow(
            pluginID: metadata.id,
            title: "BananaSplit",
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
}
