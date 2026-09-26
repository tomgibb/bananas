import Foundation

/// WMO weather code grouped into a GIF the host can drop in `Resources`.
public enum SkyCondition: String, CaseIterable, Equatable, Codable, Sendable {
    case clear
    case partlyCloudy
    case cloudy
    case fog
    case rain
    case snow
    case storm
    case unknown

    /// File name without extension. Drop `clear.gif`, `partly-cloudy.gif`, and so on into Resources.
    public var gifName: String {
        switch self {
        case .clear: return "clear"
        case .partlyCloudy: return "partly-cloudy"
        case .cloudy: return "cloudy"
        case .fog: return "fog"
        case .rain: return "rain"
        case .snow: return "snow"
        case .storm: return "storm"
        case .unknown: return "unknown"
        }
    }

    public var title: String {
        switch self {
        case .clear: return "Clear"
        case .partlyCloudy: return "Partly cloudy"
        case .cloudy: return "Cloudy"
        case .fog: return "Fog"
        case .rain: return "Rain"
        case .snow: return "Snow"
        case .storm: return "Storm"
        case .unknown: return "Weather"
        }
    }

    public static func from(wmo code: Int) -> SkyCondition {
        switch code {
        case 0, 1: return .clear
        case 2: return .partlyCloudy
        case 3: return .cloudy
        case 45, 48: return .fog
        case 51...67, 80...82: return .rain
        case 71...77, 85...86: return .snow
        case 95...99: return .storm
        default: return .unknown
        }
    }
}
