import AppPlugins
import Foundation

enum BananaDarkScene: String, CaseIterable {
    case flyingToasters = "flying-toasters"
    case fish = "fish"
    case rainstorm = "rainstorm"
    case hardRain = "hard-rain"
    case warp = "warp"
    case globe = "globe"
    case spotlight = "spotlight"
    case logo = "logo"
    case messages = "messages"
    case messages2 = "messages2"
    case fadeOut = "fade-out"
    case bouncingBall = "bouncing-ball"

    static let enabledKey = "enabledScenes"

    /// Modules that show up in BananaDark. Comment out any line to drop that saver
    /// from the Modules list and from ← / → rotation.
    static let available: [BananaDarkScene] = [
        .flyingToasters,
        // .fish,
        .rainstorm,
        // .hardRain,
        // .warp,
        .globe,
        // .spotlight,
        // .logo,
        // .messages,
        // .messages2,
        .fadeOut,
        .bouncingBall,
    ]

    var title: String {
        switch self {
        case .flyingToasters: return "Flying Toasters"
        case .fish: return "Fish"
        case .rainstorm: return "Rainstorm"
        case .hardRain: return "Hard Rain"
        case .warp: return "Warp"
        case .globe: return "Globe"
        case .spotlight: return "Spotlight"
        case .logo: return "Logo"
        case .messages: return "Messages"
        case .messages2: return "Messages 2"
        case .fadeOut: return "Fade Out"
        case .bouncingBall: return "Bouncing Ball"
        }
    }

    var htmlFileName: String { "\(rawValue).html" }

    static func from(id: String?) -> BananaDarkScene {
        guard let id, let scene = BananaDarkScene(rawValue: id) else {
            return available.first ?? .flyingToasters
        }
        return scene
    }

    /// Active modules for rotation, intersected with `available`.
    /// Missing / empty / invalid prefs → all available scenes.
    static func enabledScenes(from defaults: PluginDefaults) -> [BananaDarkScene] {
        let catalog = available
        guard !catalog.isEmpty else { return [.flyingToasters] }
        guard let raw = defaults.string(forKey: enabledKey), !raw.isEmpty else {
            return catalog
        }
        let ids = Set(raw.split(separator: ",").map { String($0) })
        let enabled = catalog.filter { ids.contains($0.rawValue) }
        return enabled.isEmpty ? catalog : enabled
    }

    static func isEnabled(_ scene: BananaDarkScene, defaults: PluginDefaults) -> Bool {
        enabledScenes(from: defaults).contains(scene)
    }

    /// Persists the active set (within `available`). Always keeps at least one module.
    @discardableResult
    static func setEnabled(_ scenes: [BananaDarkScene], defaults: PluginDefaults) -> [BananaDarkScene] {
        let catalog = available
        let kept: [BananaDarkScene]
        if scenes.isEmpty {
            kept = [catalog.first ?? .flyingToasters]
        } else {
            let wanted = Set(scenes)
            kept = catalog.filter { wanted.contains($0) }
            if kept.isEmpty {
                return setEnabled([], defaults: defaults)
            }
        }
        defaults.set(kept.map(\.rawValue).joined(separator: ","), forKey: enabledKey)
        return kept
    }
}
