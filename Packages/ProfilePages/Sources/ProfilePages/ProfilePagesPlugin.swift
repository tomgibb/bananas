import AppKit
import AppPlugins
import ChatCore
import ClassicUI
import Foundation

/// BananaPublic — authoring tool for your own profile page. Viewing is core app behavior.
public final class ProfilePagesPlugin: AppPlugin {
    public static let pluginID = "bananapublic"
    private static let editorAutosaveName = "BananaPublic"
    private static let sourceAutosaveName = "BananaPublicSource"
    private static let editorVisibleKey = "editorVisible"

    public let metadata = PluginMetadata(
        id: pluginID,
        name: "BananaPublic",
        version: "1.0",
        summary: "Edit and save your Banana profile page."
    )

    private weak var host: (any PluginHost)?
    private weak var editor: ProfileEditorController?

    public init() {}

    public func activate(host: any PluginHost) {
        self.host = host
        _ = ClassicTypography.pixelta(ofSize: 20)
        restoreEditorIfNeeded()
    }

    public func deactivate() {
        // Leave `editorVisible` alone so the window can restore next launch.
        host?.dismissWindow(pluginID: metadata.id, autosaveName: Self.sourceAutosaveName)
        host?.dismissWindow(pluginID: metadata.id, autosaveName: Self.editorAutosaveName)
        editor = nil
        host = nil
    }

    public func sessionDidChange(signedIn: Bool) {
        if signedIn {
            restoreEditorIfNeeded()
        } else {
            host?.dismissWindow(pluginID: metadata.id, autosaveName: Self.sourceAutosaveName)
            host?.dismissWindow(pluginID: metadata.id, autosaveName: Self.editorAutosaveName)
            editor = nil
        }
    }

    public func menuItems(host: any PluginHost) -> [PluginMenuItem] {
        [
            PluginMenuItem(
                title: "BananaPublic",
                keyEquivalent: "p",
                keyEquivalentModifierMask: [.command, .shift]
            ) { [weak self] in
                self?.openEditor()
            },
        ]
    }

    private func restoreEditorIfNeeded() {
        guard let host,
              host.defaults(forPluginID: metadata.id).bool(forKey: Self.editorVisibleKey),
              host.signedInUsername != nil
        else { return }
        openEditor()
    }

    private func setEditorVisible(_ visible: Bool) {
        host?.defaults(forPluginID: metadata.id).set(visible, forKey: Self.editorVisibleKey)
    }

    private func openEditor() {
        guard let host, let username = host.signedInUsername else { return }
        if host.isWindowVisible(pluginID: Self.pluginID, autosaveName: Self.editorAutosaveName) {
            host.orderFrontWindow(pluginID: Self.pluginID, autosaveName: Self.editorAutosaveName)
            return
        }
        Task { @MainActor in
            let profile: UserProfile
            do {
                profile = try await host.fetchProfile(for: username)
            } catch {
                profile = UserProfile()
            }
            let display = host.displayName(for: username)
                ?? DisplayName(username.rawValue)
                ?? .fallback
            let editor = ProfileEditorController(
                appearance: .classic,
                username: username,
                displayName: display,
                profile: profile,
                roster: host.rosterBuddies(),
                avatarJPEG: host.avatarJPEG(for: username)
            )
            self.editor = editor
            editor.avatarProvider = { [weak host] user in
                host?.avatarJPEG(for: user)
            }
            editor.onChoosePicture = { [weak editor, weak host] in
                guard let host else { return }
                Task { @MainActor in
                    do {
                        if let jpeg = try await host.chooseMyAvatar() {
                            editor?.setAvatarJPEG(jpeg)
                        }
                    } catch {
                        editor?.setBusy(false, message: "Could not set picture.")
                    }
                }
            }
            editor.onOpenSource = { [weak self] in
                self?.openSourceEditor()
            }
            editor.onCancel = { [weak host, weak self] in
                self?.setEditorVisible(false)
                host?.dismissWindow(pluginID: Self.pluginID, autosaveName: Self.sourceAutosaveName)
                host?.dismissWindow(pluginID: Self.pluginID, autosaveName: Self.editorAutosaveName)
                self?.editor = nil
            }
            editor.onSave = { [weak host, weak editor] profile, name, _ in
                guard let host else { return }
                editor?.setBusy(true)
                Task { @MainActor in
                    do {
                        try await host.setMyDisplayName(name)
                        try await host.publishProfile(profile)
                        editor?.setBusy(false)
                    } catch {
                        editor?.setBusy(false, message: "Could not save profile.")
                    }
                }
            }
            self.setEditorVisible(true)
            host.presentWindow(
                pluginID: Self.pluginID,
                title: "BananaPublic",
                content: editor,
                contentSize: NSSize(width: 696, height: 620),
                minSize: NSSize(width: 696, height: 620),
                autosaveName: Self.editorAutosaveName,
                onDidClose: { [weak self] in
                    self?.setEditorVisible(false)
                    self?.editor = nil
                }
            )
        }
    }

    private func openSourceEditor() {
        guard let host, let editor else { return }
        let source = ProfileSourceEditorController(
            appearance: .classic,
            css: editor.pageSourceCSS
        )
        source.onSaveStyles = { [weak host, weak source, weak editor] overrides in
            guard let host, let username = host.signedInUsername else { return }
            editor?.applyStyleOverrides(overrides)
            source?.setBusy(true)
            Task { @MainActor in
                do {
                    var profile = try await host.fetchProfile(for: username)
                    profile.css = ProfilePageCSS.forPublish(overrides: overrides)
                    try await host.publishProfile(profile)
                    source?.setBusy(false)
                } catch {
                    source?.setBusy(false, message: "Could not save styles.")
                }
            }
        }
        source.onClose = { [weak host] in
            host?.dismissWindow(pluginID: Self.pluginID, autosaveName: Self.sourceAutosaveName)
        }
        // Fixed size: measure the form so every row fits without a grow box.
        let size = source.preferredContentSize()
        host.presentWindow(
            pluginID: Self.pluginID,
            title: "Style Overrides",
            content: source,
            contentSize: size,
            minSize: size,
            autosaveName: Self.sourceAutosaveName,
            isResizable: false
        )
    }
}
