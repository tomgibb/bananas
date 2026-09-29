import CoreGraphics
import Foundation

/// Stable hotspot ids — button ids match plugin ids (plus `friends` / `handle`).
enum ControlStripHotspotID: String, CaseIterable, Codable, Sendable {
    case friends
    case foldermusic
    case bananapublic
    case bananatime
    case bananascope
    case bananablaster
    case bananawars
    case bananajam
    case bananaboat
    case bananasky
    case handle

    var displayName: String {
        switch self {
        case .friends: return "BananaChat"
        case .foldermusic: return "BananaPlayer"
        case .bananapublic: return "BananaPublic"
        case .bananatime: return "BananaTime"
        case .bananascope: return "BananaScope"
        case .bananablaster: return "BananaBlaster"
        case .bananawars: return "BananaWars"
        case .bananajam: return "BananaJam"
        case .bananaboat: return "BananaBrowse"
        case .bananasky: return "BananaSky"
        case .handle: return "Close"
        }
    }

    /// Launch buttons in strip order (excludes handle).
    static var buttons: [ControlStripHotspotID] {
        allCases.filter { $0 != .handle }
    }
}

struct ControlStripHotspot: Equatable, Codable, Sendable {
    var rect: CGRect
}

/// Design-space layout for `strip.png` hotspots (1 PNG pixel = 1 design unit).
/// Paste calibrated values from the full-page calibrator (**P**) here.
enum ControlStripLayout {
    /// Must match `Resources/strip.png` pixel size after you drop the plate in.
    static let designSize = CGSize(width: 3985, height: 300)

    /// Calibrated against the 3985×300 plate.
    static let hotspots: [ControlStripHotspotID: ControlStripHotspot] = [
        .friends: ControlStripHotspot(rect: CGRect(x: 163.1, y: -2.8, width: 374.8, height: 300)),
        .foldermusic: ControlStripHotspot(rect: CGRect(x: 530, y: -4.6, width: 384.8, height: 300)),
        .bananapublic: ControlStripHotspot(rect: CGRect(x: 908.5, y: -3.1, width: 384.8, height: 300)),
        .bananatime: ControlStripHotspot(rect: CGRect(x: 1295.7, y: -4.1, width: 404.8, height: 300)),
        .bananascope: ControlStripHotspot(rect: CGRect(x: 1699.2, y: -8.2, width: 394.8, height: 300)),
        .bananablaster: ControlStripHotspot(rect: CGRect(x: 2086.6, y: -6.9, width: 394.8, height: 300)),
        .bananawars: ControlStripHotspot(rect: CGRect(x: 2463.6, y: -6.9, width: 394.8, height: 300)),
        .bananajam: ControlStripHotspot(rect: CGRect(x: 2847.1, y: -7.5, width: 394.8, height: 300)),
        .bananaboat: ControlStripHotspot(rect: CGRect(x: 3220.4, y: -6.4, width: 394.8, height: 300)),
        .bananasky: ControlStripHotspot(rect: CGRect(x: 3615.2, y: -5.1, width: 369, height: 300)),
        .handle: ControlStripHotspot(rect: CGRect(x: 18.0, y: 2.7, width: 118, height: 300)),
    ]

    static var orderedIDs: [ControlStripHotspotID] { ControlStripHotspotID.allCases }

    static func hotspot(_ id: ControlStripHotspotID) -> ControlStripHotspot {
        hotspots[id] ?? ControlStripHotspot(rect: .zero)
    }
}
