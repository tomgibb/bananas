import AppKit
import ChatCore
import Foundation

/// Services the app exposes to plugins. Plugins never create chrome themselves.
/// Call from the main thread (AppKit).
///
/// Panels stack in Friends. Plugins may also request **host-presented windows**.
public protocol PluginHost: AnyObject {
    var appearance: Appearance { get }

    /// UserDefaults scoped with `plugin.<id>.` so plugins do not collide.
    func defaults(forPluginID id: String) -> PluginDefaults

    /// Show or focus a panel stacked in the main Friends window.
    /// - Parameter reveal: When true, bring Friends forward (create if needed).
    func presentMainPanel(
        pluginID: String,
        title: String,
        content: NSViewController,
        reveal: Bool
    )

    func dismissMainPanel(pluginID: String)

    func isMainPanelVisible(pluginID: String) -> Bool

    /// Ask Friends to re-measure and shrink/grow around stacked panel content
    /// (e.g. after a playlist or FX panel toggles height).
    func invalidateMainPanelLayout()

    /// Present a separate window owned by the host (Classic / Current chrome).
    /// If a window with the same `autosaveName` is already open, it is ordered front and this is a no-op.
    /// - Parameter contentAspectRatio: When set (e.g. `1×1`), keep the body at that aspect while resizing.
    /// - Parameter isResizable: When false, the window is pinned to `contentSize` and loses its
    ///   grow box / zoom box. Only the position is restored from the autosaved frame.
    /// - Parameter onCollapse: When set, the Classic collapse widget calls this instead of
    ///   windowshade if it returns `true`.
    func presentWindow(
        pluginID: String,
        title: String,
        content: NSViewController,
        contentSize: NSSize,
        minSize: NSSize,
        autosaveName: String,
        contentAspectRatio: NSSize?,
        isResizable: Bool,
        onDidClose: (() -> Void)?,
        onCollapse: (() -> Bool)?
    )

    func dismissWindow(pluginID: String, autosaveName: String)

    func isWindowVisible(pluginID: String, autosaveName: String) -> Bool

    /// Resize an open plugin window's body. No-op if that window is not visible.
    /// `size` is the content area; Classic title chrome is added by the host.
    /// When `locksHeight` is true, the grow box can change width only.
    func setWindowBodySize(
        pluginID: String,
        autosaveName: String,
        size: NSSize,
        minimumSize: NSSize,
        locksHeight: Bool
    )

    /// Bring an already-open plugin window forward. No-op if it is not visible.
    func orderFrontWindow(pluginID: String, autosaveName: String)

    /// Bring the Friends window forward (create if needed).
    func showFriends()

    /// Primary BananaApps-menu launch for every other plugin (first menu item each).
    func otherPluginLaunches(excluding pluginID: String) -> [PluginLaunch]

    // MARK: Session / profile bridge (editor plugins)

    var signedInUsername: Username? { get }

    func rosterBuddies() -> [Buddy]

    func avatarJPEG(for username: Username) -> Data?

    func displayName(for username: Username) -> DisplayName?

    func setMyAvatarJPEG(_ data: Data) async throws

    /// Open-panel helper that stores and publishes a JPEG avatar. Returns the JPEG bytes.
    func chooseMyAvatar() async throws -> Data?

    func setMyDisplayName(_ name: DisplayName) async throws

    func fetchProfile(for username: Username) async throws -> UserProfile

    func publishProfile(_ profile: UserProfile) async throws
}

public extension PluginHost {
    func presentMainPanel(pluginID: String, title: String, content: NSViewController) {
        presentMainPanel(pluginID: pluginID, title: title, content: content, reveal: true)
    }

    func presentWindow(
        pluginID: String,
        title: String,
        content: NSViewController,
        contentSize: NSSize,
        minSize: NSSize,
        autosaveName: String,
        isResizable: Bool = true
    ) {
        presentWindow(
            pluginID: pluginID,
            title: title,
            content: content,
            contentSize: contentSize,
            minSize: minSize,
            autosaveName: autosaveName,
            contentAspectRatio: nil,
            isResizable: isResizable,
            onDidClose: nil,
            onCollapse: nil
        )
    }

    func presentWindow(
        pluginID: String,
        title: String,
        content: NSViewController,
        contentSize: NSSize,
        minSize: NSSize,
        autosaveName: String,
        isResizable: Bool = true,
        onDidClose: (() -> Void)?,
        onCollapse: (() -> Bool)? = nil
    ) {
        presentWindow(
            pluginID: pluginID,
            title: title,
            content: content,
            contentSize: contentSize,
            minSize: minSize,
            autosaveName: autosaveName,
            contentAspectRatio: nil,
            isResizable: isResizable,
            onDidClose: onDidClose,
            onCollapse: onCollapse
        )
    }

    func presentWindow(
        pluginID: String,
        title: String,
        content: NSViewController,
        contentSize: NSSize,
        minSize: NSSize,
        autosaveName: String,
        contentAspectRatio: NSSize?,
        onDidClose: (() -> Void)?
    ) {
        presentWindow(
            pluginID: pluginID,
            title: title,
            content: content,
            contentSize: contentSize,
            minSize: minSize,
            autosaveName: autosaveName,
            contentAspectRatio: contentAspectRatio,
            isResizable: true,
            onDidClose: onDidClose,
            onCollapse: nil
        )
    }
}

/// Thin namespaced defaults wrapper.
public struct PluginDefaults {
    private let defaults: UserDefaults
    private let prefix: String

    public init(defaults: UserDefaults = .standard, pluginID: String) {
        self.defaults = defaults
        self.prefix = "plugin.\(pluginID)."
    }

    public func string(forKey key: String) -> String? {
        defaults.string(forKey: prefix + key)
    }

    public func set(_ value: String?, forKey key: String) {
        defaults.set(value, forKey: prefix + key)
    }

    public func object(forKey key: String) -> Any? {
        defaults.object(forKey: prefix + key)
    }

    public func bool(forKey key: String) -> Bool {
        defaults.bool(forKey: prefix + key)
    }

    public func set(_ value: Bool, forKey key: String) {
        defaults.set(value, forKey: prefix + key)
    }

    public func url(forKey key: String) -> URL? {
        string(forKey: key).map { URL(fileURLWithPath: $0) }
    }

    public func set(_ url: URL?, forKey key: String) {
        set(url?.path, forKey: key)
    }
}
