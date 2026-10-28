import AppKit
import AppPlugins
import ChatCore

/// Hosts plugin panels (Friends stack) and plugin-requested windows.
final class PluginHostBridge: PluginHost {
    struct MainPanel {
        let pluginID: String
        let title: String
        let content: NSViewController
    }

    struct PluginWindow {
        let pluginID: String
        let autosaveName: String
        let content: NSViewController
        let window: AppWindowController
        let onDidClose: (() -> Void)?
    }

    var appearanceProvider: () -> Appearance = { .classic }
    /// Bring Friends forward (and create it if needed).
    var onRequestShowMainWindow: (() -> Void)?
    var onPanelsChanged: (() -> Void)?
    var onMainPanelLayoutInvalidated: (() -> Void)?
    /// First BananaApps-menu item for each plugin (used by BananaPeel).
    var otherPluginLaunchesProvider: (String) -> [PluginLaunch] = { _ in [] }

    var signedInUsernameProvider: () -> Username? = { nil }
    var rosterProvider: () -> [Buddy] = { [] }
    var avatarProvider: (Username) -> Data? = { _ in nil }
    var displayNameProvider: (Username) -> DisplayName? = { _ in nil }
    var onSetAvatar: ((Data) async throws -> Void)?
    var onChooseAvatar: (() async throws -> Data?)?
    var onSetDisplayName: ((DisplayName) async throws -> Void)?
    var onFetchProfile: ((Username) async throws -> UserProfile)?
    var onPublishProfile: ((UserProfile) async throws -> Void)?

    private(set) var panels: [MainPanel] = []
    private var pluginWindows: [String: PluginWindow] = [:]

    var appearance: Appearance { appearanceProvider() }

    var signedInUsername: Username? { signedInUsernameProvider() }

    func defaults(forPluginID id: String) -> PluginDefaults {
        PluginDefaults(pluginID: id)
    }

    func presentMainPanel(
        pluginID: String,
        title: String,
        content: NSViewController,
        reveal: Bool
    ) {
        if let controlling = content as? PluginContentControlling {
            controlling.applyAppearance(appearance)
        }
        if let index = panels.firstIndex(where: { $0.pluginID == pluginID }) {
            panels[index] = MainPanel(pluginID: pluginID, title: title, content: content)
        } else {
            panels.append(MainPanel(pluginID: pluginID, title: title, content: content))
        }
        onPanelsChanged?()
        if reveal {
            onRequestShowMainWindow?()
        }
    }

    func dismissMainPanel(pluginID: String) {
        let before = panels.count
        panels.removeAll { $0.pluginID == pluginID }
        if panels.count != before {
            onPanelsChanged?()
        }
    }

    func isMainPanelVisible(pluginID: String) -> Bool {
        panels.contains { $0.pluginID == pluginID }
    }

    func invalidateMainPanelLayout() {
        onMainPanelLayoutInvalidated?()
    }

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
    ) {
        let key = windowKey(pluginID: pluginID, autosaveName: autosaveName)
        if let existing = pluginWindows[key] {
            existing.window.window?.makeKeyAndOrderFront(nil)
            return
        }
        if let controlling = content as? PluginContentControlling {
            controlling.applyAppearance(appearance)
        }
        let window = AppWindowController(
            title: title,
            content: content.view,
            appearance: appearance,
            contentSize: contentSize,
            minSize: minSize,
            contentAspectRatio: contentAspectRatio,
            isResizable: isResizable
        )
        window.onCollapse = onCollapse
        // Restore before enabling autosave (same order as conversation windows).
        // Classic borderless windows do not always autosave on their own — we
        // explicitly save on frame changes and on close.
        let restored = window.window?.setFrameUsingName(autosaveName) == true
        window.setFrameAutosaveName(autosaveName)
        if restored {
            if isResizable {
                window.snapBodyToAspectRatioIfNeeded()
            } else {
                // Keep the restored position, drop the restored size — a stale
                // autosaved frame would otherwise clip content that can't be resized.
                window.setBodySize(contentSize)
            }
        } else {
            window.window?.center()
        }
        window.onFrameChanged = { [weak window] in
            guard let nsWindow = window?.window else { return }
            let name = nsWindow.frameAutosaveName
            guard !name.isEmpty else { return }
            nsWindow.saveFrame(usingName: name)
        }
        window.onDidClose = { [weak self, weak window] in
            if let nsWindow = window?.window {
                let name = nsWindow.frameAutosaveName
                if !name.isEmpty {
                    nsWindow.saveFrame(usingName: name)
                }
            }
            let closed = self?.pluginWindows.removeValue(forKey: key)
            closed?.onDidClose?()
        }
        window.window?.makeKeyAndOrderFront(nil)
        pluginWindows[key] = PluginWindow(
            pluginID: pluginID,
            autosaveName: autosaveName,
            content: content,
            window: window,
            onDidClose: onDidClose
        )
    }

    func dismissWindow(pluginID: String, autosaveName: String) {
        let key = windowKey(pluginID: pluginID, autosaveName: autosaveName)
        guard let entry = pluginWindows.removeValue(forKey: key) else { return }
        // Programmatic dismiss — do not run the open-state callback (restore can keep the flag).
        entry.window.onDidClose = nil
        entry.window.window?.close()
    }

    func isWindowVisible(pluginID: String, autosaveName: String) -> Bool {
        let key = windowKey(pluginID: pluginID, autosaveName: autosaveName)
        return pluginWindows[key]?.window.window?.isVisible == true
    }

    func setWindowBodySize(
        pluginID: String,
        autosaveName: String,
        size: NSSize,
        minimumSize: NSSize,
        locksHeight: Bool
    ) {
        let key = windowKey(pluginID: pluginID, autosaveName: autosaveName)
        pluginWindows[key]?.window.setBodySize(size, minimumSize: minimumSize, locksHeight: locksHeight)
    }

    func orderFrontWindow(pluginID: String, autosaveName: String) {
        let key = windowKey(pluginID: pluginID, autosaveName: autosaveName)
        pluginWindows[key]?.window.window?.makeKeyAndOrderFront(nil)
    }

    func showFriends() {
        onRequestShowMainWindow?()
    }

    func otherPluginLaunches(excluding pluginID: String) -> [PluginLaunch] {
        otherPluginLaunchesProvider(pluginID)
    }

    func rosterBuddies() -> [Buddy] {
        rosterProvider()
    }

    func avatarJPEG(for username: Username) -> Data? {
        avatarProvider(username)
    }

    func displayName(for username: Username) -> DisplayName? {
        displayNameProvider(username)
    }

    func setMyAvatarJPEG(_ data: Data) async throws {
        guard let onSetAvatar else {
            throw MessagingBridgeError("Not signed in.")
        }
        try await onSetAvatar(data)
    }

    func chooseMyAvatar() async throws -> Data? {
        guard let onChooseAvatar else {
            throw MessagingBridgeError("Not signed in.")
        }
        return try await onChooseAvatar()
    }

    func setMyDisplayName(_ name: DisplayName) async throws {
        guard let onSetDisplayName else {
            throw MessagingBridgeError("Not signed in.")
        }
        try await onSetDisplayName(name)
    }

    func fetchProfile(for username: Username) async throws -> UserProfile {
        guard let onFetchProfile else {
            throw MessagingBridgeError("Not signed in.")
        }
        return try await onFetchProfile(username)
    }

    func publishProfile(_ profile: UserProfile) async throws {
        guard let onPublishProfile else {
            throw MessagingBridgeError("Not signed in.")
        }
        try await onPublishProfile(profile)
    }

    func applyAppearance(_ appearance: Appearance) {
        for panel in panels {
            if let controlling = panel.content as? PluginContentControlling {
                controlling.applyAppearance(appearance)
            }
        }
        for entry in pluginWindows.values {
            if let controlling = entry.content as? PluginContentControlling {
                controlling.applyAppearance(appearance)
            }
            entry.window.applyAppearance(appearance)
        }
    }

    private func windowKey(pluginID: String, autosaveName: String) -> String {
        "\(pluginID)::\(autosaveName)"
    }
}

private struct MessagingBridgeError: Error, LocalizedError {
    var message: String
    init(_ message: String) { self.message = message }
    var errorDescription: String? { message }
}
