import ChatCore
import Foundation

/// Feature extension for the host app. Keep plugins self-contained: UI, prefs, and behavior.
/// Call from the main thread (AppKit).
public protocol AppPlugin: AnyObject {
    var metadata: PluginMetadata { get }

    func activate(host: any PluginHost)
    func deactivate()

    /// Items listed under Plugins. Called after `activate`.
    func menuItems(host: any PluginHost) -> [PluginMenuItem]

    /// Host appearance changed. Update any open content that does not go through `PluginContentControlling`.
    func appearanceDidChange(_ appearance: Appearance)

    /// Signed-in session became available or ended. Default: no-op.
    func sessionDidChange(signedIn: Bool)
}

public extension AppPlugin {
    func appearanceDidChange(_ appearance: Appearance) {}
    func sessionDidChange(signedIn: Bool) {}
}
