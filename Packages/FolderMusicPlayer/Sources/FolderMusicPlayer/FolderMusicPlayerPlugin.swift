import AppKit
import AppPlugins
import ChatCore
import Foundation

/// Janky folder shuffle player — first built-in plugin.
public final class FolderMusicPlayerPlugin: AppPlugin {
    public static let pluginID = "foldermusic"
    private static let panelVisibleKey = "panelVisible"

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
        if host.defaults(forPluginID: metadata.id).bool(forKey: Self.panelVisibleKey) {
            showPlayer(reveal: false)
        }
    }

    public func deactivate() {
        // Leave `panelVisible` alone so the panel can restore next launch.
        AudioSpectrumBus.shared.setProviderAvailable(false)
        host?.dismissMainPanel(pluginID: metadata.id)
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
    }

    private func togglePlayer() {
        guard let host else { return }
        if host.isMainPanelVisible(pluginID: metadata.id) {
            hidePlayer()
        } else {
            showPlayer(reveal: true)
        }
    }

    private func showPlayer(reveal: Bool) {
        guard let host else { return }
        if player == nil {
            let controller = MusicPlayerController(
                appearance: host.appearance,
                defaults: host.defaults(forPluginID: metadata.id)
            )
            controller.onLayoutInvalidated = { [weak self] in
                self?.host?.invalidateMainPanelLayout()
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
        host.presentMainPanel(
            pluginID: metadata.id,
            title: "",
            content: player,
            reveal: reveal
        )
        host.defaults(forPluginID: metadata.id).set(true, forKey: Self.panelVisibleKey)
    }

    private func hidePlayer() {
        guard let host else { return }
        host.dismissMainPanel(pluginID: metadata.id)
        host.defaults(forPluginID: metadata.id).set(false, forKey: Self.panelVisibleKey)
    }
}
