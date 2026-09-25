import AppKit
import AppPlugins
import ChatCore
import Foundation

/// BananaJam — 1990s groovebox/synth desk toy.
public final class BananaJamPlugin: AppPlugin {
    public static let pluginID = "bananajam"
    private static let autosaveName = "BananaJam"
    private static let windowVisibleKey = "windowVisible"

    /// Design faceplate size; host window keeps this aspect ratio.
    private static let designSize = CGSize(width: 1518, height: 1036)
    private static let defaultContentSize = NSSize(width: 927, height: 633)
    private static let minContentSize = NSSize(width: 456, height: 311)

    public let metadata = PluginMetadata(
        id: pluginID,
        name: "BananaJam",
        version: "1.0",
        summary: "A compact 1990s groovebox and monophonic synth."
    )

    private weak var host: (any PluginHost)?
    private weak var controller: BananaJamController?

    public init() {}

    public func activate(host: any PluginHost) {
        self.host = host
        restoreIfNeeded()
    }

    public func deactivate() {
        // Leave `windowVisible` alone so the window can restore next sign-in.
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
                title: "BananaJam",
                keyEquivalent: "j",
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
        let content = BananaJamController(
            appearance: host.appearance,
            defaults: defaults
        )
        controller = content
        setWindowVisible(true)
        host.presentWindow(
            pluginID: metadata.id,
            title: "BananaJam",
            content: content,
            contentSize: Self.defaultContentSize,
            minSize: Self.minContentSize,
            autosaveName: Self.autosaveName,
            contentAspectRatio: NSSize(width: Self.designSize.width, height: Self.designSize.height),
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
