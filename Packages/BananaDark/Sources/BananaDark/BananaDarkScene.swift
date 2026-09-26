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
            return .flyingToasters
        }
        return scene
    }
}
