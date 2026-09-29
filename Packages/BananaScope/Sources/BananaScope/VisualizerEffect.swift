import Foundation

enum PassKind {
    case fullscreen
    case scalarPingPong
    case colorPingPong
    case ifs
    case scope
}

enum VisualizerEffect: String, CaseIterable {
    case plasma
    case fire
    case tunnel
    case julia
    case mandel
    case rotozoom
    case metaballs
    case starfield
    case water
    case voxel
    case ifs
    case copper
    case moire
    case twister
    case kaleido
    case glenz
    case scope
    case feedback

    /// Effects omitted from the popup. Add cases here to hide them without deleting shaders.
    static let excluded: Set<VisualizerEffect> = [
        // .fire,
        .tunnel,
        .julia,
        .rotozoom,
        .voxel,
        .twister
    ]

    /// Cases shown in the effect menu (allCases minus `excluded`).
    static var availableCases: [VisualizerEffect] {
        allCases.filter { !excluded.contains($0) }
    }

    var title: String {
        switch self {
        case .plasma: return "Plasma"
        case .fire: return "Fire"
        case .tunnel: return "Tunnel"
        case .julia: return "Julia"
        case .mandel: return "Mandelbrot"
        case .rotozoom: return "Rotozoomer"
        case .metaballs: return "Metaballs"
        case .starfield: return "Starfield"
        case .water: return "Water"
        case .voxel: return "Voxel Land"
        case .ifs: return "IFS Flame"
        case .copper: return "Copper Bars"
        case .moire: return "Moire"
        case .twister: return "Twister"
        case .kaleido: return "Kaleidoscope"
        case .glenz: return "Glenz Vector"
        case .scope: return "Oscilloscope"
        case .feedback: return "Feedback"
        }
    }

    var passKind: PassKind {
        switch self {
        case .fire, .water: return .scalarPingPong
        case .kaleido, .feedback: return .colorPingPong
        case .ifs: return .ifs
        case .scope: return .scope
        default: return .fullscreen
        }
    }

    var fragmentName: String {
        switch self {
        case .plasma: return "fs_plasma"
        case .fire, .water: return "fs_presentScalar"
        case .tunnel: return "fs_tunnel"
        case .julia: return "fs_julia"
        case .mandel: return "fs_mandel"
        case .rotozoom: return "fs_rotozoom"
        case .metaballs: return "fs_metaballs"
        case .starfield: return "fs_starfield"
        case .voxel: return "fs_voxel"
        case .copper: return "fs_copper"
        case .moire: return "fs_moire"
        case .twister: return "fs_twister"
        case .kaleido: return "fs_kaleido"
        case .glenz: return "fs_glenz"
        case .scope: return "fs_scopeBackground"
        case .feedback: return "fs_feedback"
        case .ifs: return "fs_ifsPresent"
        }
    }

    var computeName: String? {
        switch self {
        case .fire: return "cs_fire"
        case .water: return "cs_water"
        default: return nil
        }
    }

    static func from(id: String?) -> VisualizerEffect {
        let resolved = id.flatMap(VisualizerEffect.init(rawValue:)) ?? .plasma
        if excluded.contains(resolved) {
            return availableCases.first ?? .plasma
        }
        return resolved
    }
}
