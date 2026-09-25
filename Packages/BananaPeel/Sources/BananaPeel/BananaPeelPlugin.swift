import AppKit
import AppPlugins
import ChatCore
import Foundation

/// BananaPeel — Mac OS 9 Control Strip launcher for Friends and other plugins.
public final class BananaPeelPlugin: AppPlugin {
    public static let pluginID = "bananapeel"
    private static let stripVisibleKey = "stripVisible"

    public let metadata = PluginMetadata(
        id: pluginID,
        name: "BananaPeel",
        version: "1.0",
        summary: "A Mac OS 9 Control Strip for Friends and every Banana plugin."
    )

    private weak var host: (any PluginHost)?
    private var strip: ControlStripController?

    public init() {}

    public func activate(host: any PluginHost) {
        self.host = host
        if host.defaults(forPluginID: metadata.id).bool(forKey: Self.stripVisibleKey) {
            showStrip()
        }
    }

    public func deactivate() {
        hideStrip(persist: false)
        host = nil
    }

    public func menuItems(host: any PluginHost) -> [PluginMenuItem] {
        var items = [
            PluginMenuItem(
                title: "BananaPeel",
                keyEquivalent: "e",
                keyEquivalentModifierMask: [.command, .shift]
            ) { [weak self] in
                self?.toggleStrip()
            },
        ]
        if host.signedInUsername?.rawValue == "tom" {
            items.append(
                PluginMenuItem(
                    title: "Calibrate BananaPeel",
                    keyEquivalent: "",
                    keyEquivalentModifierMask: []
                ) { [weak self] in
                    self?.openCalibrator()
                }
            )
        }
        return items
    }

    private func toggleStrip() {
        if strip != nil {
            hideStrip(persist: true)
        } else {
            showStrip()
        }
    }

    private func showStrip() {
        guard let host else { return }
        if !ControlStripArt.hasStripPlate {
            NSLog("[BananaPeel] Add Resources/strip.png before enabling the strip.")
            setStripVisible(false)
            return
        }
        if strip != nil {
            _ = strip?.orderFront()
            return
        }
        let controller = ControlStripController(
            defaults: host.defaults(forPluginID: metadata.id),
            onShowFriends: { [weak host] in
                host?.showFriends()
            },
            launchesProvider: { [weak host] in
                host?.otherPluginLaunches(excluding: Self.pluginID) ?? []
            }
        )
        strip = controller
        if controller.orderFront() {
            setStripVisible(true)
        } else {
            strip = nil
            setStripVisible(false)
        }
    }

    private func openCalibrator() {
        if strip == nil {
            // Ensure a controller exists so calibrator can run even if strip was off.
            guard let host, ControlStripArt.hasStripPlate else {
                NSLog("[BananaPeel] Add Resources/strip.png before calibrating.")
                return
            }
            let controller = ControlStripController(
                defaults: host.defaults(forPluginID: metadata.id),
                onShowFriends: { [weak host] in
                    host?.showFriends()
                },
                launchesProvider: { [weak host] in
                    host?.otherPluginLaunches(excluding: Self.pluginID) ?? []
                }
            )
            strip = controller
        }
        strip?.openCalibrator()
    }

    private func hideStrip(persist: Bool) {
        strip?.orderOut()
        strip = nil
        if persist {
            setStripVisible(false)
        }
    }

    private func setStripVisible(_ visible: Bool) {
        host?.defaults(forPluginID: metadata.id).set(visible, forKey: Self.stripVisibleKey)
    }
}
