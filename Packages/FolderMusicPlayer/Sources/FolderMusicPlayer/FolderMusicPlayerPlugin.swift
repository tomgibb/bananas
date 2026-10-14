import AppKit
import AppPlugins
import ChatCore
import Foundation

/// Janky folder shuffle player — first built-in plugin.
public final class FolderMusicPlayerPlugin: AppPlugin {
    public static let pluginID = "foldermusic"
    private static let autosaveName = "BananaPlayerWindow"
    private static let windowVisibleKey = "windowVisible"
    /// Previous builds stacked the player in Friends under this key.
    private static let legacyPanelVisibleKey = "panelVisible"

    public let metadata = PluginMetadata(
        id: pluginID,
        name: "BananaPlayer",
        version: "1.0",
        summary: "Shuffle MP3s (and friends) from a folder."
    )

    private weak var host: (any PluginHost)?
    private var player: MusicPlayerController?

    public init() {}

    public func activate(host: any PluginHost) {
        self.host = host
        AudioSpectrumBus.shared.setProviderAvailable(true)
        if storedWindowVisible() {
            showPlayer()
        }
    }

    public func deactivate() {
        // Leave the open flag alone so the window can restore next launch.
        AudioSpectrumBus.shared.setProviderAvailable(false)
        host?.dismissWindow(pluginID: metadata.id, autosaveName: Self.autosaveName)
        player = nil
        host = nil
    }

    public func menuItems(host: any PluginHost) -> [PluginMenuItem] {
        [
            PluginMenuItem(
                title: "BananaPlayer",
                keyEquivalent: "m",
                keyEquivalentModifierMask: [.command, .shift]
            ) { [weak self] in
                self?.togglePlayer()
            },
        ]
    }

    public func appearanceDidChange(_ appearance: Appearance) {
        player?.applyAppearance(appearance)
        fitPlayerWindow()
    }

    private func storedWindowVisible() -> Bool {
        guard let host else { return false }
        let defaults = host.defaults(forPluginID: metadata.id)
        return defaults.bool(forKey: Self.windowVisibleKey)
            || defaults.bool(forKey: Self.legacyPanelVisibleKey)
    }

    private func togglePlayer() {
        guard let host else { return }
        if host.isWindowVisible(pluginID: metadata.id, autosaveName: Self.autosaveName) {
            hidePlayer()
        } else {
            showPlayer()
        }
    }

    private func showPlayer() {
        guard let host else { return }
        if host.isWindowVisible(pluginID: metadata.id, autosaveName: Self.autosaveName) {
            host.orderFrontWindow(pluginID: metadata.id, autosaveName: Self.autosaveName)
            return
        }
        if player == nil {
            let controller = MusicPlayerController(
                appearance: host.appearance,
                defaults: host.defaults(forPluginID: metadata.id)
            )
            controller.onLayoutInvalidated = { [weak self] in
                self?.fitPlayerWindow()
            }
            controller.onLaunchVisualizer = { [weak self] in
                guard let self,
                      let launch = self.host?
                        .otherPluginLaunches(excluding: Self.pluginID)
                        .first(where: { $0.id == "bananascope" })
                else { return }
                launch.action()
            }
            player = controller
        }
        guard let player else { return }
        let size = playerContentSize(keepingWidth: player.preferredContentWidth())
        setWindowVisible(true)
        host.presentWindow(
            pluginID: metadata.id,
            title: "BananaPlayer",
            content: player,
            contentSize: size,
            minSize: size,
            autosaveName: Self.autosaveName,
            isResizable: true,
            onDidClose: { [weak self] in
                self?.setWindowVisible(false)
            }
        )
        fitPlayerWindow()
    }

    private func hidePlayer() {
        setWindowVisible(false)
        host?.dismissWindow(pluginID: metadata.id, autosaveName: Self.autosaveName)
    }

    /// Grow or shrink the height when the playlist or FX panel opens. Width stays
    /// where the user dragged it, and cannot go narrower than the buttons.
    private func fitPlayerWindow() {
        guard let host, let player,
              host.isWindowVisible(pluginID: metadata.id, autosaveName: Self.autosaveName)
        else { return }
        let minWidth = player.preferredContentWidth()
        let currentWidth = player.view.window?.frame.width ?? minWidth
        let size = playerContentSize(keepingWidth: max(minWidth, currentWidth))
        host.setWindowBodySize(
            pluginID: metadata.id,
            autosaveName: Self.autosaveName,
            size: size,
            minimumSize: NSSize(width: minWidth, height: size.height),
            locksHeight: true
        )
    }

    private func playerContentSize(keepingWidth width: CGFloat) -> NSSize {
        guard let player else { return NSSize(width: width, height: 120) }
        return NSSize(width: width, height: player.preferredContentHeight())
    }

    private func setWindowVisible(_ visible: Bool) {
        guard let host else { return }
        let defaults = host.defaults(forPluginID: metadata.id)
        defaults.set(visible, forKey: Self.windowVisibleKey)
        defaults.set(false, forKey: Self.legacyPanelVisibleKey)
    }
}
