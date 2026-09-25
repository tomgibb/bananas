import AppKit
import AppPlugins
import ChatCore
import ClassicUI
import Foundation

/// BananaTime — Braun-inspired analog / 90s LED digital desk clock.
public final class BananaTimePlugin: AppPlugin {
    public static let pluginID = "bananatime"
    private static let autosaveName = "BananaTime"
    private static let windowVisibleKey = "windowVisible"
    private static let bodySideKey = "bodySide"
    private static let defaultBodySide: CGFloat = 577
    private static let minBodySide: CGFloat = 200

    public let metadata = PluginMetadata(
        id: pluginID,
        name: "BananaTime",
        version: "1.0",
        summary: "A slick 1990s desk clock — analog Braun face or charcoal LED digits."
    )

    private weak var host: (any PluginHost)?
    private weak var clock: BananaTimeController?

    public init() {}

    public func activate(host: any PluginHost) {
        self.host = host
        _ = BananaTimeFonts.digital7(ofSize: 24)
        restoreClockIfNeeded()
    }

    public func deactivate() {
        // Leave `windowVisible` alone so the window can restore next sign-in.
        host?.dismissWindow(pluginID: metadata.id, autosaveName: Self.autosaveName)
        clock = nil
        host = nil
    }

    public func sessionDidChange(signedIn: Bool) {
        if signedIn {
            restoreClockIfNeeded()
        } else {
            host?.dismissWindow(pluginID: metadata.id, autosaveName: Self.autosaveName)
            clock = nil
        }
    }

    public func menuItems(host: any PluginHost) -> [PluginMenuItem] {
        [
            PluginMenuItem(
                title: "BananaTime",
                keyEquivalent: "t",
                keyEquivalentModifierMask: [.command, .shift]
            ) { [weak self] in
                self?.toggleClock()
            },
        ]
    }

    public func appearanceDidChange(_ appearance: Appearance) {
        clock?.applyAppearance(appearance)
    }

    private func restoreClockIfNeeded() {
        guard let host,
              host.defaults(forPluginID: metadata.id).bool(forKey: Self.windowVisibleKey),
              host.signedInUsername != nil
        else { return }
        openClock()
    }

    private func toggleClock() {
        guard let host else { return }
        if host.isWindowVisible(pluginID: metadata.id, autosaveName: Self.autosaveName) {
            setWindowVisible(false)
            host.dismissWindow(pluginID: metadata.id, autosaveName: Self.autosaveName)
            clock = nil
        } else {
            openClock()
        }
    }

    private func openClock() {
        guard let host, host.signedInUsername != nil else { return }
        if host.isWindowVisible(pluginID: metadata.id, autosaveName: Self.autosaveName) {
            host.orderFrontWindow(pluginID: metadata.id, autosaveName: Self.autosaveName)
            return
        }

        let defaults = host.defaults(forPluginID: metadata.id)
        let side = savedBodySide(from: defaults)
        let controller = BananaTimeController(
            appearance: host.appearance,
            defaults: defaults
        )
        controller.onBodySideChanged = { [weak host] newSide in
            guard let host else { return }
            let clamped = max(Self.minBodySide, newSide.rounded())
            host.defaults(forPluginID: Self.pluginID)
                .set(String(format: "%.0f", clamped), forKey: Self.bodySideKey)
        }
        clock = controller
        setWindowVisible(true)
        host.presentWindow(
            pluginID: metadata.id,
            title: "BananaTime",
            content: controller,
            contentSize: NSSize(width: side, height: side),
            minSize: NSSize(width: Self.minBodySide, height: Self.minBodySide),
            autosaveName: Self.autosaveName,
            contentAspectRatio: NSSize(width: 1, height: 1),
            onDidClose: { [weak self] in
                self?.setWindowVisible(false)
                self?.clock = nil
            }
        )
    }

    private func savedBodySide(from defaults: PluginDefaults) -> CGFloat {
        guard let raw = defaults.string(forKey: Self.bodySideKey),
              let value = Double(raw)
        else {
            return Self.defaultBodySide
        }
        return max(Self.minBodySide, CGFloat(value))
    }

    private func setWindowVisible(_ visible: Bool) {
        host?.defaults(forPluginID: metadata.id).set(visible, forKey: Self.windowVisibleKey)
    }
}
