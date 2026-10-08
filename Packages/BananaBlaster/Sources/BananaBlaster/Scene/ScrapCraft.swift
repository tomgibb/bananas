import Foundation

/// Scrap-yard buildables ordered at the Banana Palace (B menu).
enum ScrapCraftKind: Int, CaseIterable {
    case bagBros = 0
    case mothership = 1

    var displayName: String {
        switch self {
        case .bagBros: "THE BAG BROS"
        case .mothership: "MOTHERSHIP"
        }
    }

    /// EnemyModels resource basename (no extension).
    var resourceName: String {
        switch self {
        case .bagBros: "bagBros"
        case .mothership: "base"
        }
    }

    var scrapCost: Int {
        switch self {
        case .bagBros: MissionConfig.bagBrosScrapCost
        case .mothership: MissionConfig.mothershipScrapCost
        }
    }

    var buildSeconds: Float {
        switch self {
        case .bagBros: MissionConfig.bagBrosBuildSeconds
        case .mothership: MissionConfig.mothershipBuildSeconds
        }
    }

    var spawnScale: Float {
        switch self {
        case .bagBros: MissionConfig.bagBrosSpawnScale
        case .mothership: MissionConfig.mothershipSpawnScale
        }
    }

    var previewTarget: Float {
        switch self {
        case .bagBros: MissionConfig.bagBrosPreviewTarget
        case .mothership: MissionConfig.mothershipPreviewTarget
        }
    }

    var liveCap: Int {
        switch self {
        case .bagBros: MissionConfig.bagBrosLiveCap
        case .mothership: MissionConfig.mothershipLiveCap
        }
    }

    var readyMessage: String { "\(displayName) READY" }
}
