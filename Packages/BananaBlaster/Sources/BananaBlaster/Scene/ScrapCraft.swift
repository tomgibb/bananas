import Foundation
import simd

/// Scrap-yard buildables ordered at the Banana Palace (B menu).
/// Layout is 2×3: top row craft, bottom row fruit — matches `ScrapYardLayout`.
enum ScrapCraftKind: Int, CaseIterable {
    case bagBros = 0
    case theBomb = 1
    case mothership = 2
    case strawberry = 3
    case raspberry = 4
    case lemon = 5

    var displayName: String {
        switch self {
        case .bagBros: "BAG BROS (DEFEND HQ)"
        case .theBomb: "THE BOMB"
        case .mothership: "MOTHERSHIP"
        case .strawberry: "STRAWBERRY X \(MissionConfig.fruitPackSize)"
        case .raspberry: "RASPBERRY X \(MissionConfig.fruitPackSize)"
        case .lemon: "CITRUS CRUISER X \(MissionConfig.fruitPackSize)"
        }
    }

    /// Name stamped on each spawned hull (no pack count).
    var unitDisplayName: String {
        switch self {
        case .bagBros: "BAG BROS"
        case .theBomb, .mothership: displayName
        case .strawberry: "STRAWBERRY"
        case .raspberry: "RASPBERRY"
        case .lemon: "CITRUS CRUISER"
        }
    }

    /// How many hulls one factory job drops.
    var packSize: Int {
        switch self {
        case .strawberry, .raspberry, .lemon: MissionConfig.fruitPackSize
        default: 1
        }
    }

    /// EnemyModels resource basename (no extension).
    var resourceName: String {
        switch self {
        case .bagBros: "bagBros"
        case .theBomb: "theBomb"
        case .mothership: "base"
        case .strawberry: "strawberry"
        case .raspberry: "raspberry"
        case .lemon: "citrusSkyCruiser"
        }
    }

    /// Meshy / FruitTank kind for spawn + showroom.
    var fruitKind: FruitKind {
        switch self {
        case .bagBros: .bagBros
        case .theBomb: .theBomb
        case .mothership: .mothership
        case .strawberry: .strawberry
        case .raspberry: .raspberry
        case .lemon: .lemon
        }
    }

    var scrapCost: Int {
        switch self {
        case .bagBros: MissionConfig.bagBrosScrapCost
        case .theBomb: MissionConfig.theBombScrapCost
        case .mothership: MissionConfig.mothershipScrapCost
        case .strawberry: MissionConfig.strawberryScrapCost
        case .raspberry: MissionConfig.raspberryScrapCost
        case .lemon: MissionConfig.lemonScrapCost
        }
    }

    var buildSeconds: Float {
        switch self {
        case .bagBros: MissionConfig.bagBrosBuildSeconds
        case .theBomb: MissionConfig.theBombBuildSeconds
        case .mothership: MissionConfig.mothershipBuildSeconds
        case .strawberry: MissionConfig.strawberryBuildSeconds
        case .raspberry: MissionConfig.raspberryBuildSeconds
        case .lemon: MissionConfig.lemonBuildSeconds
        }
    }

    var spawnScale: Float {
        switch self {
        case .bagBros: MissionConfig.bagBrosSpawnScale
        case .theBomb: MissionConfig.theBombSpawnScale
        case .mothership: MissionConfig.mothershipSpawnScale
        case .strawberry: MissionConfig.strawberrySpawnScale
        case .raspberry: MissionConfig.raspberrySpawnScale
        case .lemon: MissionConfig.lemonSpawnScale
        }
    }

    var previewTarget: Float {
        switch self {
        case .bagBros: MissionConfig.bagBrosPreviewTarget
        case .theBomb: MissionConfig.theBombPreviewTarget
        case .mothership: MissionConfig.mothershipPreviewTarget
        case .strawberry: MissionConfig.strawberryPreviewTarget
        case .raspberry: MissionConfig.raspberryPreviewTarget
        case .lemon: MissionConfig.lemonPreviewTarget
        }
    }

    var liveCap: Int {
        switch self {
        case .bagBros: MissionConfig.bagBrosLiveCap
        case .theBomb: MissionConfig.theBombLiveCap
        case .mothership: MissionConfig.mothershipLiveCap
        case .strawberry: MissionConfig.strawberryLiveCap
        case .raspberry: MissionConfig.raspberryLiveCap
        case .lemon: MissionConfig.lemonLiveCap
        }
    }

    var readyMessage: String {
        switch self {
        case .bagBros: "BAG BROS DEFENDING HQ"
        case .theBomb: "THE BOMB ARMED"
        case .mothership: "MOTHERSHIP CONNECTED"
        case .strawberry, .raspberry, .lemon: "\(displayName) READY"
        }
    }

    /// True for fruit tanks that load via `EnemyModelLoader.loadFruit`.
    var isFruitCraft: Bool {
        switch self {
        case .strawberry, .raspberry, .lemon: true
        default: false
        }
    }

    /// Camera-local Y nudge inside the showroom hole.
    var previewYOffset: Float {
        switch self {
        case .mothership: MissionConfig.mothershipPreviewYOffset
        default: 0
        }
    }
}

/// Shared 2×3 hole frame for scrap-yard HUD punch-outs and 3D pedestals.
enum ScrapYardLayout {
    static let columns = 3
    static let rows = 2
    /// Camera-local depth of showroom models (matches GameSession pedestals).
    static let previewDepth: Float = 3.15

    struct Hole {
        var x: Float
        var y: Float
        var w: Float
        var h: Float

        var centerX: Float { x + w * 0.5 }
        var centerY: Float { y + h * 0.5 }
    }

    /// Six holes in `ScrapCraftKind.allCases` order — top row then bottom, left→right.
    /// Cards stay large; unused space becomes edge inset toward the corners.
    static func holes(viewW: Float, viewH: Float) -> [Hole] {
        let w = max(320, viewW)
        let h = max(240, viewH)
        let cardW = min(260, max(200, w * 0.22))
        let cardH = min(210, max(150, h * 0.24))
        let edgeX = max(20, w * 0.035)
        let edgeTop = max(36, h * 0.07)
        let edgeBottom = max(44, h * 0.09)
        /// Lift the fruit row toward the center (HUD pixels from the bottom edge).
        let bottomRowLift: Float = 30

        let topY = h - edgeTop - cardH
        let bottomY = edgeBottom + bottomRowLift
        let leftX = edgeX
        let rightX = w - edgeX - cardW
        let midX = (w - cardW) * 0.5

        let xs = [leftX, midX, rightX]
        let ys = [topY, bottomY]
        var result: [Hole] = []
        result.reserveCapacity(columns * rows)
        for row in 0..<rows {
            for col in 0..<columns {
                result.append(Hole(x: xs[col], y: ys[row], w: cardW, h: cardH))
            }
        }
        return result
    }

    /// Camera-local XZ/Y for a hole center at `previewDepth`.
    static func cameraLocal(
        hole: Hole,
        viewW: Float,
        viewH: Float,
        fovYDegrees: Float
    ) -> SIMD3<Float> {
        let dist = previewDepth
        let fovY = fovYDegrees * (.pi / 180)
        let worldH = 2 * dist * tan(fovY * 0.5)
        let worldW = worldH * (max(1, viewW) / max(1, viewH))
        let camX = (hole.centerX / max(1, viewW) - 0.5) * worldW
        let camY = (hole.centerY / max(1, viewH) - 0.5) * worldH
        return SIMD3(camX, camY, -dist)
    }
}
