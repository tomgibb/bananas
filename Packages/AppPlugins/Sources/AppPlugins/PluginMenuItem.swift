import AppKit
import Foundation

/// A single entry under the host BananaApps menu.
public struct PluginMenuItem {
    public let title: String
    public let keyEquivalent: String
    public let keyEquivalentModifierMask: NSEvent.ModifierFlags
    public let action: () -> Void

    public init(
        title: String,
        keyEquivalent: String = "",
        keyEquivalentModifierMask: NSEvent.ModifierFlags = [.command],
        action: @escaping () -> Void
    ) {
        self.title = title
        self.keyEquivalent = keyEquivalent
        self.keyEquivalentModifierMask = keyEquivalentModifierMask
        self.action = action
    }
}
