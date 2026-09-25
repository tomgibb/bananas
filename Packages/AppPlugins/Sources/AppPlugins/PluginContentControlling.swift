import ChatCore
import Foundation

/// Optional hook for plugin content that rebuilds when the host appearance changes.
public protocol PluginContentControlling: AnyObject {
    func applyAppearance(_ appearance: Appearance)
}
