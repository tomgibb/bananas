import CProjectM
import Foundation

/// Thin Swift wrapper around libprojectM 4 (MilkDrop-compatible).
public final class ProjectMEngine {
    private var handle: projectm_handle?
    private var playlist: projectm_playlist_handle?
    private var lastWidth = 0
    private var lastHeight = 0

    public init?() {
        guard let created = projectm_create() else { return nil }
        handle = created
        // Create unconnected. An empty playlist attached to projectM registers as the
        // preset-switch handler; when projectM asks for the next preset, libprojectM
        // throws PlaylistEmptyException — an uncaught C++ exception aborts the process
        // (Xcode: "Task N: signal SIGABRT" inside NSApplication.run).
        playlist = projectm_playlist_create(nil)
        projectm_set_beat_sensitivity(created, 1.0)
        projectm_set_preset_duration(created, 20)
        projectm_set_soft_cut_duration(created, 3)
        projectm_set_hard_cut_enabled(created, true)
        projectm_set_hard_cut_duration(created, 15)
        projectm_set_aspect_correction(created, true)
        if let playlist {
            projectm_playlist_set_shuffle(playlist, true)
        }
    }

    /// Attach or detach the playlist based on whether it has items.
    private func syncPlaylistConnection() {
        guard let handle, let playlist else { return }
        if projectm_playlist_size(playlist) > 0 {
            projectm_playlist_connect(playlist, handle)
        } else {
            projectm_playlist_connect(playlist, nil)
        }
    }

    deinit {
        if let playlist {
            projectm_playlist_destroy(playlist)
        }
        if let handle {
            projectm_destroy(handle)
        }
    }

    public func setTextureSearchPaths(_ paths: [String]) {
        guard let handle else { return }
        paths.withCStrings { pointers in
            var mutable = pointers
            projectm_set_texture_search_paths(handle, &mutable, paths.count)
        }
    }

    @discardableResult
    public func loadPlaylist(from directory: String, preferredPresetName: String? = nil) -> Int {
        guard let playlist else { return 0 }
        let added = projectm_playlist_add_path(playlist, directory, true, false)
        syncPlaylistConnection()
        if added > 0 {
            if let preferredPresetName, playPreset(named: preferredPresetName) {
                return Int(added)
            }
            _ = projectm_playlist_play_next(playlist, true)
        }
        return Int(added)
    }

    /// Jump to a playlist item whose path ends with `name` (with or without `.milk`).
    @discardableResult
    public func playPreset(named name: String) -> Bool {
        guard let playlist else { return false }
        let needle = name.hasSuffix(".milk") ? name : name + ".milk"
        let count = projectm_playlist_size(playlist)
        guard count > 0 else { return false }
        for index in 0..<count {
            guard let cName = projectm_playlist_item(playlist, index) else { continue }
            defer { projectm_free_string(cName) }
            let path = String(cString: cName)
            if path.hasSuffix(needle) || (path as NSString).lastPathComponent == needle
                || (path as NSString).lastPathComponent == name
            {
                _ = projectm_playlist_set_position(playlist, index, true)
                return true
            }
        }
        return false
    }

    /// Load an arbitrary `.milk` file and keep the playlist in sync so auto-advance works.
    public func loadPresetFile(at path: String, smoothTransition: Bool = false) {
        guard let handle else { return }
        if let playlist {
            path.withCString { cPath in
                _ = projectm_playlist_add_preset(playlist, cPath, true)
            }
            syncPlaylistConnection()
        }
        path.withCString { cPath in
            projectm_load_preset_file(handle, cPath, smoothTransition)
        }
        lastLoadedPresetPath = path
    }

    /// Display name for the last `loadPresetFile` call when the playlist is empty/unused.
    public private(set) var lastLoadedPresetPath: String?

    public func resize(width: Int, height: Int) {
        guard let handle, width > 0, height > 0 else { return }
        guard width != lastWidth || height != lastHeight else { return }
        lastWidth = width
        lastHeight = height
        projectm_set_window_size(handle, width, height)
    }

    public func addPCM(_ samples: [Float]) {
        guard let handle, !samples.isEmpty else { return }
        samples.withUnsafeBufferPointer { buffer in
            guard let base = buffer.baseAddress else { return }
            projectm_pcm_add_float(handle, base, UInt32(buffer.count), projectm_channels(PROJECTM_MONO.rawValue))
        }
    }

    public func render() {
        guard let handle else { return }
        projectm_opengl_render_frame(handle)
    }

    public func playNext(hardCut: Bool = false) {
        guard let playlist, projectm_playlist_size(playlist) > 0 else { return }
        _ = projectm_playlist_play_next(playlist, hardCut)
    }

    public func playPrevious(hardCut: Bool = false) {
        guard let playlist, projectm_playlist_size(playlist) > 0 else { return }
        _ = projectm_playlist_play_previous(playlist, hardCut)
    }

    public var currentPresetName: String {
        if let playlist, projectm_playlist_size(playlist) > 0 {
            let index = projectm_playlist_get_position(playlist)
            if let cName = projectm_playlist_item(playlist, index) {
                defer { projectm_free_string(cName) }
                return Self.displayName(forPath: String(cString: cName))
            }
        }
        if let lastLoadedPresetPath {
            return Self.displayName(forPath: lastLoadedPresetPath)
        }
        return "—"
    }

    public var playlistCount: Int {
        guard let playlist else { return 0 }
        return Int(projectm_playlist_size(playlist))
    }

    /// Display names (no `.milk`) in playlist order.
    public var playlistPresetNames: [String] {
        guard let playlist else { return [] }
        let count = projectm_playlist_size(playlist)
        var names: [String] = []
        names.reserveCapacity(Int(count))
        for index in 0..<count {
            guard let cName = projectm_playlist_item(playlist, index) else { continue }
            defer { projectm_free_string(cName) }
            names.append(Self.displayName(forPath: String(cString: cName)))
        }
        return names
    }

    @discardableResult
    public func playPreset(at index: Int, hardCut: Bool = true) -> Bool {
        guard let playlist else { return false }
        let count = Int(projectm_playlist_size(playlist))
        guard index >= 0, index < count else { return false }
        _ = projectm_playlist_set_position(playlist, UInt32(index), hardCut)
        return true
    }

    public static func displayName(forPath path: String) -> String {
        var name = (path as NSString).lastPathComponent
        if name.lowercased().hasSuffix(".milk") {
            name = String(name.dropLast(5))
        }
        return name
    }
}

private extension Array where Element == String {
    func withCStrings<R>(_ body: ([UnsafePointer<CChar>?]) -> R) -> R {
        var storage: [UnsafeMutablePointer<CChar>] = []
        storage.reserveCapacity(count)
        defer { storage.forEach { free($0) } }
        for string in self {
            storage.append(strdup(string))
        }
        return body(storage.map { UnsafePointer($0) })
    }
}
