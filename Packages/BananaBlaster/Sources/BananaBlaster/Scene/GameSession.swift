import AppKit
import Foundation
import QuartzCore
import SceneKit
import simd

final class GameSession: NSObject, SCNSceneRendererDelegate {
    enum CameraMode {
        case chase
        case cockpit
    }

    enum ControlMode {
        case tank
        case onFoot
        case cave
    }

    enum MissionState {
        case title
        case loading
        case playing
        case won
        case lost
    }

    /// Standing order for peon allies (number keys in the V menu).
    enum WingOrder: Int, CaseIterable {
        case towers = 1
        case units = 2
        case base = 3
        case scavenge = 4
        case regroup = 5

        var hudTag: String {
            switch self {
            case .towers: "TOWERS"
            case .units: "UNITS"
            case .base: "BASE"
            case .scavenge: "SCAVENGE"
            case .regroup: "REGROUP"
            }
        }

        var menuLine: String {
            switch self {
            case .towers: "1  ATTACK TOWERS"
            case .units: "2  ATTACK UNITS"
            case .base: "3  ATTACK THE BASE"
            case .scavenge: "4  SCAVENGE SCRAP"
            case .regroup: "5  REGROUP"
            }
        }
    }

    enum BlipKind {
        case tank
        case recycler
        case tower
        case cave
    }

    struct RadarBlip {
        var x: Float
        var z: Float
        var friendly: Bool
        var kind: BlipKind
    }

    /// Enemy base mark on radar — colored circle; digit when close.
    struct BaseRadarMark {
        var x: Float
        var z: Float
        var campaignIndex: Int
        var color: NSColor
        var onRim: Bool
        var showDigit: Bool
    }

    /// Live sit-rep while near an unlocked pad.
    struct SitRep {
        var shortName: String
        var campaignIndex: Int
        var color: NSColor
        var powerTowers: [(label: String, frac: Float)]
        /// Mothership hull 0…1.
        var baseFrac: Float
        /// True while Power Towers still armor the base / buff the garrison.
        var protected: Bool
        var enemies: Int
    }

    struct TargetReadout {
        var name: String
        var healthFrac: Float
    }

    let scene = SCNScene()
    let input = GameInput()

    private(set) var cameraMode: CameraMode = .chase
    private(set) var controlMode: ControlMode = .tank
    private(set) var health: Float = 100
    private(set) var jumpCooldown: Float = 0
    private(set) var jetFuel: Float = 1
    private(set) var nextGunLeft = true
    private(set) var fireCooldown: Float = 0
    /// Twin-gun heat 0…1. Locks out when overheated.
    private(set) var gunHeat: Float = 0
    private(set) var gunOverheated = false
    private(set) var speed: Float = 0
    private(set) var paused = false
    /// Full-screen command reference (H). Forces pause while open.
    private(set) var showHelp = false
    /// Comic briefing over the live moon. Forces pause while open.
    private(set) var showIntro = false
    /// 0…4 while `showIntro` is on.
    private(set) var introStep = 0
    /// Wing order menu (V). Non-blocking overlay — game keeps running.
    private(set) var wingMenuOpen = false
    /// Highlighted row in the wing menu (not applied until Return / 1–5).
    private(set) var wingMenuCursor: WingOrder = .units
    /// Standing order for peon allies (garrison / converted / berry / raspberry).
    private(set) var wingOrder: WingOrder = .units
    /// True after the current towers/base order has seen a target near the player.
    /// Distant pads no longer keep a finished fight stuck on that order.
    private var wingOrderEngaged = false
    /// A wing peon took enemy fire while scavenging — drop to Attack Units next frame.
    private var wingPeonHit = false
    private(set) var heading: Float = 0
    private(set) var radarBlips: [RadarBlip] = []
    /// Alive enemy bases — always on radar (rim-clamped when far).
    private(set) var baseRadarMarks: [BaseRadarMark] = []
    /// Banana Palace — yellow home dot (rim-clamped when far).
    private(set) var homeRadarMark: (x: Float, z: Float)?
    /// Sit-rep panel while inside defense range of an unlocked pad.
    private(set) var sitRep: SitRep?
    private(set) var score: Int = 0
    private(set) var grenadeCharge: Float = 0
    /// Tail-bomb volleys left this Instant Action.
    private(set) var grenadeAmmo: Int = MissionConfig.grenadeAmmoStart
    /// Zombie convert charges left this Instant Action.
    private(set) var zombieCharges: Int = MissionConfig.zombieChargesStart
    /// Seconds until the next zombie round can fire.
    private(set) var zombieCool: Float = 0
    /// Remaining forcefield time in seconds (0 = none). Max 30.
    private(set) var shieldTime: Float = 0
    private(set) var missionState: MissionState = .title
    private(set) var enemyBaseHealth: Float = AssaultPad.bananaPatch.recyclerHP
    private(set) var enemyBaseMaxHealth: Float = AssaultPad.bananaPatch.recyclerHP
    private(set) var recyclersAlive: Int = AssaultPad.startingPads.count
    private(set) var recyclersTotal: Int = AssaultPad.startingPads.count
    private(set) var recyclerPips: [Bool] = Array(repeating: false, count: AssaultPad.allCases.count)
    private(set) var recyclerPipColors: [NSColor] = AssaultPad.allCases.map(\.mothershipTheme.pipColor)
    /// Pads that already flashed POWER TOWER ONLINE this life.
    private var powerAuraBannerPads: Set<Int> = []
    /// Pads that have shown sit-rep (distance or first hit) this Instant Action.
    private var sitRepUnlockedPads: Set<Int> = []
    /// Brutalist Compound unlocked after the seven war pads fall.
    private var skySentinelUnlocked = false
    private(set) var hostilesAlive: Int = 0
    private(set) var hostilesTotal: Int = MissionConfig.enemyGarrison
    /// Living friendly tanks and hovers — garrison, escorts, scrap craft, converts.
    /// Cached on the sim thread — HUD timer must not walk `units`.
    private(set) var allyUnitCount: Int = 0
    private(set) var livesRemaining: Int = MissionConfig.maxLives
    /// Halftone caption when missionState == .lost (OUT OF LIVES / RECYCLER LOST).
    private(set) var loseMessage: String = MissionConfig.playerDeathMessage
    private(set) var targetReadout: TargetReadout?
    private(set) var navToEnemyBase: (x: Float, z: Float)?
    private(set) var isWrecked = false
    private(set) var vehicleName: String = "TANK"
    private(set) var bannerOverlay: String?
    private(set) var bannerTimer: Float = 0
    /// 0…1 while holding X to paint an airstrike.
    private(set) var airstrikeCharge: Float = 0
    private(set) var airstrikeCool: Float = 0
    private(set) var airstrikeCallsign: String?
    /// Extra nuclear strikes from caves — paint skips the 60s cooldown.
    /// Instant Action starts with one Banana Nuke (BIG BANANA / X).
    private(set) var airstrikeTokens: Int = 1
    /// Red under-reticle abort when a nuke paint fails against the Brutalist force field.
    private(set) var forceFieldAbortLine: String?
    private var forceFieldAbortTimer: Float = 0
    /// On-foot sniper targeting (T toggle). Tank Flip Enemy uses X.
    private(set) var sniperZoomed = false
    /// Laser rounds left in the sniper magazine.
    private(set) var sniperAmmo: Int = MissionConfig.sniperAmmoMax
    /// True when the scope crosshair is on a live disco orb.
    private(set) var sniperReticleHot = false
    /// Scope caption: lock, range, or no target.
    private(set) var sniperScopeReadout = ""
    /// Prompt near cave pedestal / mouth / board range.
    private(set) var interactionPrompt: String?
    /// Flat Zelda shop overlay — set while `controlMode == .cave`.
    private(set) var cavePrizeKind: CaveLootKind?
    private(set) var cavePrizeLooted = false
    /// Scrap-yard build menu (B) — freezes the fight; scrap factory keeps baking.
    private(set) var buildMenuOpen = false
    /// Craft highlighted in the build menu.
    private(set) var buildMenuCraft: ScrapCraftKind = .bagBros
    /// Flash line inside the build menu (not enough scrap, busy, etc.).
    private(set) var buildMenuFlash: String?
    /// 0…1 while a scrap craft is building; nil when idle.
    private(set) var scrapBuildProgress: Float?
    /// Craft name shown beside the scrap build progress bar.
    private(set) var scrapBuildLabel: String?
    /// Banana Palace hull fraction for the left status stack.
    /// Cached on the sim thread — HUD timer must not walk `units`.
    private(set) var bananaHQHealthFrac: Float = 1
    /// Under-reticle READY line (nil when idle).
    private(set) var scrapReadyLine: String?
    /// True on the visible half of the READY blink.
    private(set) var scrapReadyVisible = false
    /// Bases 1…6 down. Updated on the sim thread — the HUD timer must not walk `units`.
    private(set) var mothershipYardUnlocked = false
    /// Blocky 3D prize hung on the camera while shopping (zombie / big banana).
    private var caveShopPrize: SCNNode?
    /// Overworld nodes hidden while the floating shop prize is up (restored on clear).
    private var caveShopHiddenWorld: [SCNNode] = []
    /// Camera exposure knobs restored when leaving the floating shop (HDR was washing the prize).
    private var caveShopSavedExposure: (
        adapt: Bool, minE: CGFloat, maxE: CGFloat, offset: CGFloat, hdr: Bool
    )?
    /// 3D craft showroom while the scrap build menu is open.
    private var buildMenuPreview: SCNNode?
    /// Pedestal spin roots (Bag Bros left, Mothership right).
    private var buildMenuPreviewSpins: [SCNNode] = []
    /// Active scrap factory job.
    private var scrapBuildJob: (craft: ScrapCraftKind, remaining: Float, duration: Float)?
    /// Edge-detect for Banana HQ proximity: full wing heal on arrive.
    private var wasNearBananaHQ = false
    /// Cooldown between marauder loner drips.
    private var raidCheckCool: Float = 0
    private var marauderAlertCool: Float = 0
    /// How long marauders have been leaning on HQ this bout (jazz cue gate).
    private var marauderSiegeDwell: Float = 0
    /// Soft HUD jazz pulse on the BASE bar while HQ is under pressure.
    private(set) var bananaHQUnderAttack: Bool = false
    /// How many marauders have been spawned toward `marauderLevelQuota`.
    private var maraudersSpawnedThisLevel: Int = 0
    /// True while at least one marauder from the current drip is still alive.
    private var marauderWaveHadLife: Bool = false
    /// Refreshed once per sim tick — marauder AI reads this instead of rescanning mid-loop.
    private var maraudersSiegingHQCached = false
    /// Cycles mothership beam colors so each shot is a different laser.
    private var mothershipLaserColor = 0
    private var buildMenuFlashTimer: Float = 0
    /// READY blink: remaining half-cycles (on+off = 2 per blink).
    private var scrapReadyHalfCyclesLeft: Int = 0
    private var scrapReadyBlinkTimer: Float = 0
    /// Instant Action loader caption (empty when not loading).
    private(set) var loadingLine: String = ""
    private(set) var loadingFrac: Float = 0
    /// Completed step labels shown as OK ticks on the loader.
    private(set) var loadingDoneSteps: [String] = []

    /// Legacy alias used by older HUD wiring — scrap collected.
    var targetBlips: [(x: Float, z: Float)] {
        radarBlips.filter { !$0.friendly && $0.kind == .tank }.map { ($0.x, $0.z) }
    }

    private var tank = SCNNode()
    private var tankVisual: SCNNode?
    private var cameraNode = SCNNode()
    private var grenadeMarker = SCNNode()
    private var shieldNode: SCNNode?
    private var sampler = TerrainSampler(resolution: 2, worldSize: 1, heights: [0, 0, 0, 0])
    private var lastTime: TimeInterval?
    /// Last dusk written into the lights. Nil forces the next write.
    private var lastHorizonDusk: Float?
    /// Cave-shop blackout is independent of dusk.
    private var lastHorizonShop = false
    /// Accumulator for radar / target readouts, which run at the HUD rate.
    private var hudReadoutWait: Float = 0
    private var yaw: Float = 0
    private var gunPitch: Float = 0
    private var verticalVelocity: Float = 0
    private var hoverTimer: Float = 0
    private var onGround = true
    private var boostTimer: Float = 0
    /// Double-tap W. Held until throttle is released.
    private var sprinting = false
    private var forwardWasHeld = false
    private var lastForwardTap: TimeInterval = -10
    private var ambientLight: SCNLight?
    private var sunNode: SCNNode?
    private var fillNode: SCNNode?
    private var topFillLight: SCNLight?
    private var skyMaterial: SCNMaterial?
    private var skyFarNode: SCNNode?
    private var skyNearNode: SCNNode?
    private var moonNode: SCNNode?
    private var moonSpinNode: SCNNode?
    private var moonBaseLocal = SIMD3<Float>(
        MissionConfig.moonLocalX,
        MissionConfig.moonLocalY,
        MissionConfig.moonLocalZ
    )
    private var shake: Float = 0
    private var camPos = SIMD3<Float>(0, 8, 20)
    private var velocityXZ = SIMD3<Float>.zero
    private var bodyPitch: Float = 0
    private var bodyRoll: Float = 0
    private var units: [UnitState] = []
    private var projectiles: [ProjectileState] = []
    private var debris: [DebrisState] = []
    private var scrapPickups: [ScrapPickup] = []
    private var pillPickups: [PillPickup] = []
    private var pillRespawns: [PillRespawn] = []
    private var anglerFish: [AnglerFish] = []
    private var croissants: [CroissantPickup] = []
    private var coffeeMakers: [CoffeeMakerPickup] = []
    private var hotDogs: [HotDogPickup] = []
    /// Media-time deadline for coffee super-speed (0 = inactive).
    private var coffeeSpeedEndsAt: TimeInterval = 0
    /// Media-time deadline for hot-dog / mustard mode (0 = inactive).
    private var hotDogEndsAt: TimeInterval = 0
    /// Temporary hot-dog hull swapped in while mustard mode is active.
    private var hotDogVisual: SCNNode?
    private var mustardStreamRoot: SCNNode?
    private var mustardSegNodes: [SCNNode] = []
    private var mustardNozzleMarker: SCNNode?
    private var mustardWavePhase: Float = 0
    /// Lagged aim point so the stream whips when you yaw.
    private var mustardAimSmoothed: SIMD3<Float> = .zero
    private var mustardHasAim = false
    private var mustardPrevYaw: Float = 0
    private var mustardRopePoints: [SIMD3<Float>] = []
    /// Single mutual-exclusive pill effect + remaining time (seconds).
    private var activePillKind: PillKind?
    /// Media-time deadline (`CACurrentMediaTime`) so countdown is real-time.
    private var pillEndsAt: TimeInterval = 0
    private var pillStatusNode: SCNNode?
    private var pillStatusText: SCNText?
    private var lastPillStatusLine: String = ""

    /// Live remaining seconds (wall / media clock — not SceneKit dt).
    var pillTimeRemaining: Float {
        guard activePillKind != nil, pillEndsAt > 0 else { return 0 }
        if MissionConfig.clobber_test, activePillKind == .clobber {
            return 9_999
        }
        return Float(max(0, pillEndsAt - CACurrentMediaTime()))
    }

    /// HUD / world label: `"GIANT BANANA  27"` while a pill is active in the tank.
    var pillStatusLine: String? {
        guard !isWrecked, controlMode == .tank else { return nil }
        if let kind = activePillKind, pillTimeRemaining > 0 {
            let secs = max(0, Int(ceil(Double(pillTimeRemaining) - 1e-6)))
            let label = (kind == .fly && croissantFlightActive) ? "LIGHT AND FLAKEY" : kind.banner
            return "\(label)  \(secs)"
        }
        if isHotDogMode {
            let left = Float(max(0, hotDogEndsAt - CACurrentMediaTime()))
            let secs = max(0, Int(ceil(Double(left) - 1e-6)))
            return "HOT DOGGIN'  \(secs)"
        }
        if isCoffeeRushed {
            let left = Float(max(0, coffeeSpeedEndsAt - CACurrentMediaTime()))
            let secs = max(0, Int(ceil(Double(left) - 1e-6)))
            return "BONUS CUP  \(secs)"
        }
        return nil
    }

    /// World point above the tank for projecting the pill countdown onto the HUD.
    var pillStatusWorldPosition: SIMD3<Float>? {
        guard pillStatusLine != nil else { return nil }
        return tank.simdPosition + SIMD3(0, 2.6 * giantScale + 1.1, 0)
    }
    private var fishHitCool: Float = 0
    /// Hard tank/camera rattle after an angler shock.
    private var fishShockVibrate: Float = 0
    /// Soft parachute descent after FLIGHT pill expires mid-air.
    private var flySoftLanding = false
    /// Croissant glide uses fly FX but labels as LIGHT AND FLAKEY (not FLIGHT).
    private var croissantFlightActive = false
    /// Per-unit cool so clobber rams don't melt everything in one frame.
    private var clobberRamCool: [ObjectIdentifier: Float] = [:]
    /// Per-enemy cool so THE BOMB spends one charge per drive-through.
    private var theBombRamCool: [ObjectIdentifier: Float] = [:]
    /// Per-unit successful clobber contacts this pill (escalates bounce distance).
    private var clobberRamHits: [ObjectIdentifier: Int] = [:]
    /// Successful clobber contacts this pill (drives comic cards every N).
    private var clobberHitCount: Int = 0
    /// Media-time when "IT'S CLOBBERIN' TIME" title started (0 = inactive).
    private var clobberTitleBornAt: TimeInterval = 0
    /// Media-time when Brutalist City unlock slam title started (0 = inactive).
    private var finalBattleTitleBornAt: TimeInterval = 0
    /// On-screen Batman comic bursts (HUD draws / fades).
    private(set) var clobberComicBursts: [ClobberComicBurst] = []
    /// Media-time of last comic spawn burst (rate limit).
    private var clobberComicLastSpawn: TimeInterval = 0
    /// At most one comic spawn attempt per clobber update tick.
    private var clobberComicSpawnedThisTick = false
    /// Latest HUD/view size (points) — used to keep comics inside the edge inset.
    var hudViewSize: SIMD2<Float> = SIMD2(1280, 800)
    /// Fire patches left by Brutalist City mothership fireballs.
    private var groundFires: [GroundFirePatch] = []

    struct ClobberComicBurst {
        var resourceName: String
        /// Normalized HUD position (0…1) — scattered across the whole viewport.
        var nx: Float
        var ny: Float
        var bornMedia: TimeInterval
    }

    private struct GroundFirePatch {
        var node: SCNNode
        var xz: SIMD2<Float>
        var life: Float
        var radius: Float
        var flicker: Float
    }

    /// Age in seconds of the clobber pickup title, or nil when done.
    var clobberTitleAge: Float? {
        guard clobberTitleBornAt > 0 else { return nil }
        let age = Float(CACurrentMediaTime() - clobberTitleBornAt)
        let total = MissionConfig.clobberTitleHold + MissionConfig.clobberTitleFade
        guard age < total else { return nil }
        return age
    }

    /// Age in seconds of the Brutalist City unlock slam, or nil when done.
    var finalBattleTitleAge: Float? {
        guard finalBattleTitleBornAt > 0 else { return nil }
        let age = Float(CACurrentMediaTime() - finalBattleTitleBornAt)
        let total = MissionConfig.finalBattleTitleHold + MissionConfig.finalBattleTitleFade
        guard age < total else { return nil }
        return age
    }

    private var solids: [TerrainSolid] = []
    /// World-space hull radii, refreshed once per sim tick. Index matches `units`.
    private var driveFootprints: [Float] = []
    private var debrisRng = SeededRNG(seed: 77)
    private var worldPickupRng = SeededRNG(seed: 404)
    private let worldSize: Float = MissionConfig.worldSize
    private var respawnTimer: Float = 0
    private var damageFX = TankDamageFX()
    private var homeRecyclerIndex: Int = -1
    private var enemyRecyclerIndices: [Int] = []
    private var lastJumpTapTime: TimeInterval = -10
    private var jetBoostCool: Float = 0
    private var pilotedUnitIndex: Int? = nil
    private var parkedTankPos = SIMD3<Float>.zero
    private var parkedTankYaw: Float = 0
    private var bananaHull: SCNNode?
    private var spaceman: SCNNode?
    private var sniperCool: Float = 0
    private var caves: [CaveRuntime] = []
    private var activeCaveIndex: Int?
    /// Exact overworld pose when entering a cave — exit restores this (Zelda-style).
    private var caveEnterPos = SIMD3<Float>.zero
    private var caveEnterYaw: Float = 0
    /// Camera frozen here while the black shop overlay is up.
    private var caveCamPos = SIMD3<Float>.zero
    /// Mission elapsed time (port pulse phase).
    private var missionClock: Float = 0
    private var airstrikeFlare: SCNNode?
    private var airstrikeDropCool: Float = 0
    private var airstrikeDropsLeft: Int = 0
    private var airstrikeDropIndex: Int = 0
    private var airstrikeTarget = SIMD3<Float>.zero
    private var airstrikeBannerLife: Float = 0
    private var titleYaw: Float = 0
    /// Next Instant Action load step; nil when not loading.
    private var loadStep: InstantActionLoadStep?
    /// First loading frame is UI-only so the overlay paints before any parse.
    private var loadAnnounceOnly = false

    private enum InstantActionLoadStep: Int, CaseIterable {
        case terrain
        case hull
        case gun
        case apple
        case orange
        case grape
        case watermelon
        case mothership
        case cannon
        case deploy

        var line: String {
            switch self {
            case .terrain: "SCANNING TERRAIN…"
            case .hull: "LOADING HULL…"
            case .gun: "CACHING BANANA GUN…"
            case .apple: "APPLE SCOUT…"
            case .orange: "ORANGE TANK…"
            case .grape: "GRAPE LOBBER…"
            case .watermelon: "WATERMELON TANK…"
            case .mothership: "DISCO MOTHERSHIP…"
            case .cannon: "NEON SIGNAL CANNON…"
            case .deploy: "DEPLOYING GARRISON…"
            }
        }

        var doneLabel: String {
            switch self {
            case .terrain: "TERRAIN"
            case .hull: "HULL"
            case .gun: "BANANA GUN"
            case .apple: "APPLE SCOUT"
            case .orange: "ORANGE TANK"
            case .grape: "GRAPE LOBBER"
            case .watermelon: "WATERMELON TANK"
            case .mothership: "MOTHERSHIP"
            case .cannon: "SIGNAL CANNON"
            case .deploy: "GARRISON"
            }
        }

        var progressAfter: Float {
            Float(rawValue + 1) / Float(Self.allCases.count)
        }

        var next: InstantActionLoadStep? {
            InstantActionLoadStep(rawValue: rawValue + 1)
        }
    }

    private static var assetsWarmed: Bool {
        TankLoader.isCached
            && BananaShotLoader.isCached
            && EnemyModelLoader.hasCommonTemplates
    }

    private let wheelRests: [(name: String, x: Float, z: Float)] = [
        ("wheelFL", -1.12, 1.28),
        ("wheelFR", 1.12, 1.28),
        ("wheelRL", -1.12, -1.18),
        ("wheelRR", 1.12, -1.18),
    ]

    private enum UnitRole {
        case tank
        case hover
        case tower
        case recycler
    }

    private enum TowerWeapon {
        case pinkGlob
        case discoBall
    }

    private struct UnitState {
        var node: SCNNode
        var fruit: FruitKind?
        var role: UnitRole
        var faction: UnitFaction
        var health: Float
        var maxHealth: Float
        var alive: Bool
        var heading: Float
        var fireCool: Float
        var isSuper: Bool
        var baseScale: Float
        var isWalker: Bool
        var hoverPhase: Float
        var homeXZ: SIMD2<Float>
        var displayName: String
        var alerted: Bool
        var assaultPad: AssaultPad?
        var enterable: Bool
        var spawnCool: Float
        /// Finite reinforcements left (enemy recyclers only).
        var spawnReserve: Int
        /// Smoothed XZ cruise velocity (units/sec).
        var moveVel: SIMD2<Float>
        /// Gun-tower / recycler-turret heat 0…1.
        var heat: Float = 0
        /// Locked out until heat bleeds off.
        var overheated: Bool = false
        /// Pad recycler jam-lob cadence (separate from turret fireCool).
        var lobCool: Float = 0
        /// Converted by zombie round — bodyguards the player tank.
        var isZombie: Bool = false
        /// Pill strawberry escort — hunts with the player; despawns when the pill ends.
        var isStrawberryEscort: Bool = false
        /// Pill-only strawberries — cleared by `clearTimedStrawberryEscorts`.
        var isTimedStrawberryEscort: Bool = false
        /// Cave RASPBERRY BRIGADE — permanent warships shooting purple jam-balls.
        var isRaspberryBrigade: Bool = false
        /// Scrap-yard Bag Bros — palace home defenders (patrol HQ, do not follow the banana).
        var isBagBros: Bool = false
        /// Scrap-yard Funky Parliament mothership — fast hover escort firing colored lasers.
        var isScrapMothership: Bool = false
        /// Scrap-yard THE BOMB — hovering ram. No gun. Each hit spends 1/32 charge.
        var isTheBomb: Bool = false
        /// Scrap-yard citrus cruiser — pack follower (palace / cave lemons do not use this).
        var isScrapLemon: Bool = false
        /// Roving marauder (or legacy raid flag) assaulting the Banana Palace.
        var isRaiding: Bool = false
        /// Optional roam stop before committing on the palace (marauders).
        var marauderWaypoint: SIMD2<Float>? = nil
        /// Hull life fraction (health / maxHealth). Drives tire-jet intensity.
        var bombPower: Float = 1
        /// Pad gun weapon — pink rosechrome vs tall disco beacon.
        var towerWeapon: TowerWeapon = .pinkGlob
        /// Brutalist Compound Power Tower quadrant 0…3 (nil on other pads).
        var powerTowerQuadrant: Int? = nil
        /// Turret lookups, resolved once.
        var rigReady = false
        var turretNode: SCNNode?
        var towerHead: SCNNode?
        var towerGun: SCNNode?

        mutating func resolveRig() {
            guard !rigReady else { return }
            rigReady = true
            turretNode = node.childNode(withName: "recyclerTurret", recursively: true)
            towerHead = node.childNode(withName: "towerHead", recursively: true)
            towerGun = node.childNode(withName: "towerGun", recursively: true)
        }
    }

    private struct DebrisState {
        var node: SCNNode
        var velocity: SIMD3<Float>
        var life: Float
        var spin: SIMD3<Float>
    }

    private struct ScrapPickup {
        var node: SCNNode
        var value: Int
    }

    private enum PillKind: CaseIterable {
        case giant, fly, escort, clobber

        var banner: String {
            switch self {
            case .giant: "GIANT BANANA"
            case .fly: "FLIGHT"
            case .escort: "STRAWBERRY ESCORT"
            case .clobber: "CLOBBERIN' TIME"
            }
        }

        var spawnCount: Int {
            switch self {
            case .giant: MissionConfig.giantPillCount
            default: MissionConfig.pillCountPerKind
            }
        }
    }

    private struct PillPickup {
        var node: SCNNode
        var kind: PillKind
        var bobPhase: Float
        /// Cached once so the throb does not walk the hierarchy every frame.
        var materials: [SCNMaterial]
    }

    private struct PillRespawn {
        var kind: PillKind
        var cool: Float
    }

    private struct AnglerFish {
        var node: SCNNode
        var heading: Float
        var turnTimer: Float
        var speed: Float
        var phase: Float
        /// Wander position. The node is only moved while the player is close.
        var xz: SIMD2<Float>
    }

    private struct CroissantPickup {
        var node: SCNNode
        var heading: Float
        var turnTimer: Float
        var speed: Float
        var phase: Float
        var hover: Float
        /// Wander position. The node is only moved while the player is close.
        var xz: SIMD2<Float>
    }

    private struct CoffeeMakerPickup {
        var node: SCNNode
        var phase: Float
        var hover: Float
    }

    private struct HotDogPickup {
        var node: SCNNode
        var phase: Float
        var hover: Float
    }

    private var isCoffeeRushed: Bool {
        coffeeSpeedEndsAt > 0 && CACurrentMediaTime() < coffeeSpeedEndsAt
    }

    private var isHotDogMode: Bool {
        hotDogEndsAt > 0 && CACurrentMediaTime() < hotDogEndsAt
    }

    private struct CaveRuntime {
        var site: CaveSite
        var mouth: SCNNode
        var looted: Bool
    }

    private enum ShotKind {
        case banana
        case bolt
        case grenade
        case grapeLob
        case discoBall
        case pinkGlob
        case jamBall
        case metalCube
        case zombie
        case fireball
        /// Watermelon Tank — black seed with red glow.
        case melonSeed
        /// Durian protector shell (peel-bomb class, grape-lob arc).
        case durianShell
        /// Scrap mothership — thick colored rope, straight flight.
        case laser
    }

    private struct ProjectileState {
        var node: SCNNode
        var velocity: SIMD3<Float>
        var life: Float
        var fromPlayer: Bool
        var kind: ShotKind
        var gravity: Float
        var blast: Float
        var damage: Float
        /// Spawn clearance — skip rock/unit hits until this bleeds off.
        var ignoreHitsFor: Float = 0
        /// Scrap-mothership rope length along velocity. 0 for every other shot.
        var beamLength: Float = 0
    }

    override init() {
        super.init()
        buildTitleScaffold()
    }

    func attach(to view: SCNView) {
        view.scene = scene
        view.delegate = self
        view.pointOfView = cameraNode
        view.backgroundColor = NSColor.black
        view.allowsCameraControl = false
        view.autoenablesDefaultLighting = false
        view.isPlaying = false
        view.loops = true
        // Uncapped SceneKit follows the panel refresh (120 Hz on ProMotion) and
        // 4× MSAA multiplies that fill cost. `powerSaverFPS` is the test cap.
        view.preferredFramesPerSecond = max(1, MissionConfig.powerSaverFPS)
        view.antialiasingMode = .none
    }

    func tearDown() {
        input.tearDown()
        lastTime = nil
        loadStep = nil
        loadAnnounceOnly = false
    }

    func reset() {
        input.clearHeld()
        for child in scene.rootNode.childNodes {
            child.removeFromParentNode()
        }
        units.removeAll()
        projectiles.removeAll()
        debris.removeAll()
        scrapPickups.removeAll()
        clearWorldPickups()
        clearGroundFires()
        solids.removeAll()
        lastTime = nil
        health = 100
        jumpCooldown = 0
        jetFuel = 1
        nextGunLeft = true
        fireCooldown = 0
        gunHeat = 0
        gunOverheated = false
        speed = 0
        paused = false
        showHelp = false
        showIntro = false
        introStep = 0
        wingMenuOpen = false
        wingMenuCursor = .units
        wingOrder = .units
        wingOrderEngaged = false
        wingPeonHit = false
        buildMenuOpen = false
        buildMenuPreview = nil
        buildMenuPreviewSpins = []
        caveShopHiddenWorld.removeAll()
        caveShopSavedExposure = nil
        caveShopPrize = nil
        scrapBuildJob = nil
        scrapBuildProgress = nil
        scrapBuildLabel = nil
        scrapReadyLine = nil
        scrapReadyVisible = false
        scrapReadyHalfCyclesLeft = 0
        scrapReadyBlinkTimer = 0
        wasNearBananaHQ = false
        raidCheckCool = MissionConfig.marauderFirstWaveDelay
        marauderAlertCool = 0
        marauderSiegeDwell = 0
        bananaHQUnderAttack = false
        bananaHQHealthFrac = 1
        allyUnitCount = 0
        maraudersSiegingHQCached = false
        maraudersSpawnedThisLevel = 0
        marauderWaveHadLife = false
        buildMenuFlash = nil
        buildMenuFlashTimer = 0
        heading = 0
        radarBlips = []
        baseRadarMarks = []
        homeRadarMark = nil
        sitRep = nil
        score = 0
        grenadeCharge = 0
        grenadeAmmo = MissionConfig.grenadeAmmoStart
        zombieCharges = MissionConfig.zombieChargesStart
        zombieCool = 0
        shieldTime = 0
        missionState = .playing
        enemyBaseHealth = AssaultPad.bananaPatch.recyclerHP
        enemyBaseMaxHealth = AssaultPad.bananaPatch.recyclerHP
        recyclersAlive = AssaultPad.startingPads.count
            + (MissionConfig.sentinel_testing ? 1 : 0)
        recyclersTotal = AssaultPad.startingPads.count
            + (MissionConfig.sentinel_testing ? 1 : 0)
        recyclerPips = Array(repeating: false, count: AssaultPad.allCases.count)
        recyclerPipColors = AssaultPad.allCases.map(\.mothershipTheme.pipColor)
        powerAuraBannerPads.removeAll()
        sitRepUnlockedPads.removeAll()
        skySentinelUnlocked = false
        mothershipYardUnlocked = false
        hostilesAlive = 0
        hostilesTotal = MissionConfig.enemyGarrison
        livesRemaining = MissionConfig.maxLives
        loseMessage = MissionConfig.playerDeathMessage
        targetReadout = nil
        navToEnemyBase = nil
        isWrecked = false
        vehicleName = "TANK"
        bannerOverlay = nil
        bannerTimer = 0
        airstrikeCharge = 0
        airstrikeCool = 0
        airstrikeCallsign = nil
        forceFieldAbortLine = nil
        forceFieldAbortTimer = 0
        airstrikeDropCool = 0
        airstrikeDropsLeft = 0
        airstrikeDropIndex = 0
        airstrikeBannerLife = 0
        airstrikeFlare?.removeFromParentNode()
        airstrikeFlare = nil
        yaw = 0
        gunPitch = 0
        verticalVelocity = 0
        hoverTimer = 0
        onGround = true
        boostTimer = 0
        coffeeSpeedEndsAt = 0
        clearHotDogMode()
        sprinting = false
        forwardWasHeld = false
        lastForwardTap = -10
        shake = 0
        velocityXZ = .zero
        bodyPitch = 0
        bodyRoll = 0
        respawnTimer = 0
        damageFX = TankDamageFX()
        cameraMode = .chase
        homeRecyclerIndex = -1
        enemyRecyclerIndices = []
        lastJumpTapTime = -10
        jetBoostCool = 0
        pilotedUnitIndex = nil
        clearPillEffects()
        clobberTitleBornAt = 0
        finalBattleTitleBornAt = 0
        clobberComicBursts.removeAll()
        bananaHull = nil
        spaceman?.removeFromParentNode()
        spaceman = nil
        sniperCool = 0
        sniperZoomed = false
        sniperAmmo = MissionConfig.sniperAmmoMax
        sniperReticleHot = false
        missionClock = 0
        controlMode = .tank
        airstrikeTokens = 1
        interactionPrompt = nil
        caves.removeAll()
        activeCaveIndex = nil
        cavePrizeKind = nil
        cavePrizeLooted = false
        clearCaveShopPrize()
        loadingLine = ""
        loadingFrac = 0
        loadingDoneSteps = []
        loadStep = nil
        loadAnnounceOnly = false
        // Caches make a synchronous rebuild cheap after the first Instant Action.
        buildScene()
        maybeBeginIntro()
    }

    func renderer(_ renderer: SCNSceneRenderer, updateAtTime time: TimeInterval) {
        let dt: Float
        if let lastTime {
            dt = Float(min(0.05, max(1.0 / 120.0, time - lastTime)))
        } else {
            dt = 1.0 / 60.0
        }
        lastTime = time

        let frame = input.beginFrame(arrowsForWingMenu: wingMenuOpen && !showHelp)

        var releasedIntroPause = false
        if showIntro {
            handleIntroInput(frame, releasedPause: &releasedIntroPause)
        } else if missionState == .playing, frame.helpPressed {
            if showHelp {
                showHelp = false
                input.setPaused(false)
            } else {
                if buildMenuOpen { closeBuildMenu() }
                wingMenuOpen = false
                showHelp = true
                input.setPaused(true)
                input.clearHeld()
                velocityXZ = .zero
                speed = 0
                grenadeCharge = 0
                grenadeMarker.isHidden = true
            }
        } else if showHelp, !frame.paused {
            // Esc toggles pause off while help is up — dismiss help.
            showHelp = false
        }

        // Wing menu is non-blocking — game keeps running underneath.
        var escClosedWingMenu = false
        if missionState == .playing, frame.wingMenuPressed, !isWrecked, controlMode != .cave, !showHelp, !showIntro {
            if wingMenuOpen {
                wingMenuOpen = false
            } else if !buildMenuOpen, !paused {
                wingMenuCursor = wingOrder
                wingMenuOpen = true
            }
        } else if wingMenuOpen, frame.paused {
            // Esc toggles pause on — close the menu instead of pausing.
            wingMenuOpen = false
            input.setPaused(false)
            escClosedWingMenu = true
        }

        if wingMenuOpen, !paused, !showHelp {
            if frame.wingMenuUpPressed {
                cycleWingMenuCursor(-1)
            }
            if frame.wingMenuDownPressed {
                cycleWingMenuCursor(1)
            }
            if frame.wingMenuConfirmPressed {
                confirmWingMenuSelection()
            } else if frame.wingOrder1Pressed {
                wingMenuCursor = .towers
                confirmWingMenuSelection()
            } else if frame.wingOrder2Pressed {
                wingMenuCursor = .units
                confirmWingMenuSelection()
            } else if frame.wingOrder3Pressed {
                wingMenuCursor = .base
                confirmWingMenuSelection()
            } else if frame.wingOrder4Pressed {
                wingMenuCursor = .scavenge
                confirmWingMenuSelection()
            } else if frame.wingOrder5Pressed {
                wingMenuCursor = .regroup
                confirmWingMenuSelection()
            }
        }

        let wantPause = (frame.paused && !escClosedWingMenu && !releasedIntroPause) || showHelp || showIntro
        if wantPause && !paused {
            input.clearHeld()
            velocityXZ = .zero
            speed = 0
            grenadeCharge = 0
            grenadeMarker.isHidden = true
            wingMenuOpen = false
        }
        paused = wantPause
        updateHorizonLight()
        updateSkyParallax(dt: dt)

        if missionState == .title {
            updateTitleCamera(dt: dt)
            if frame.startPressed {
                beginInstantActionLoad()
            }
            return
        }

        if missionState == .loading {
            updateTitleCamera(dt: dt)
            advanceInstantActionLoad()
            return
        }

        if missionState != .playing {
            if frame.recover {
                reset()
            }
            return
        }

        if frame.buildMenuPressed, !isWrecked, controlMode != .cave, !showHelp, !showIntro {
            if buildMenuOpen {
                closeBuildMenu()
            } else if !paused {
                openBuildMenu()
            }
        }

        if buildMenuOpen {
            if frame.paused {
                closeBuildMenu()
                input.setPaused(false)
                paused = false
            } else {
                if frame.menuLeftPressed { cycleBuildMenuSelection(dx: -1, dy: 0) }
                if frame.menuRightPressed { cycleBuildMenuSelection(dx: 1, dy: 0) }
                if frame.menuUpPressed { cycleBuildMenuSelection(dx: 0, dy: -1) }
                if frame.menuDownPressed { cycleBuildMenuSelection(dx: 0, dy: 1) }
                if frame.startPressed || frame.spacePressed {
                    tryConfirmScrapBuild()
                }
            }
            if buildMenuFlashTimer > 0 {
                buildMenuFlashTimer -= dt
                if buildMenuFlashTimer <= 0 { buildMenuFlash = nil }
            }
            updateBuildMenuPreview(dt: dt)
            // Fight paused in the store — scrap bake still ticks.
            updateScrapBuild(dt: dt)
            updateScrapReadyBlink(dt: dt)
            updateHorizonLight()
            updateSkyParallax(dt: dt)
            setWalkerGait(0)
            return
        }

        guard !paused else {
            setWalkerGait(0)
            return
        }

        // Towers / base / scrap gone — peons fall back to Attack Units.
        refreshWingOrderFallback()

        if frame.toggleCamera, !isWrecked, controlMode == .tank {
            cameraMode = cameraMode == .chase ? .cockpit : .chase
            tankVisual?.isHidden = cameraMode == .cockpit
        }

        if isWrecked {
            respawnTimer -= dt
            updateCamera(dt: dt)
            updateDebris(dt: dt)
            updateScrap(dt: dt)
            updateShield(dt: dt)
            updateAirstrike(dt: dt, input: frame, allowPaint: false)
            updateScrapBuild(dt: dt)
            updateScrapReadyBlink(dt: dt)
            if respawnTimer <= 0 {
                respawnPlayer()
            }
            refreshReadoutsIfDue(dt: dt)
            shake = max(0, shake - dt * 4)
            return
        }

        interactionPrompt = nil
        missionClock += dt

        switch controlMode {
        case .cave:
            updateCaveInterior(dt: dt, input: frame)
            // Keep overworld camera frozen — shop is a 2D black HUD, not a 3D room.
            cameraNode.simdPosition = caveCamPos
            cameraNode.camera?.fieldOfView = 58
            updateDebris(dt: dt)
            updateShield(dt: dt)
            updateAirstrike(dt: dt, input: frame, allowPaint: false)
        case .onFoot:
            if frame.enterVehicle {
                toggleEjectOrBoard()
            }
            updateOnFoot(dt: dt, input: frame)
            tryEnterNearbyCave(input: frame)
            updateUnits(dt: dt)
            updateSniper(dt: dt, input: frame)
            updateCamera(dt: dt)
            updateCombat(dt: dt, input: frame)
            updateDebris(dt: dt)
            updateScrap(dt: dt)
            updatePills(dt: dt)
            updateAnglerFish(dt: dt)
            updateCroissants(dt: dt)
            updateCoffeeMakers(dt: dt)
            updateHotDogs(dt: dt)
            updateShield(dt: dt)
            updateAirstrike(dt: dt, input: frame, allowPaint: false)
            clampToMap()
        case .tank:
            updateVehicle(dt: dt, input: frame)
            if frame.enterVehicle {
                toggleEjectOrBoard()
            }
            updateUnits(dt: dt)
            updateCamera(dt: dt)
            updateCombat(dt: dt, input: frame)
            updateAirstrike(dt: dt, input: frame, allowPaint: true)
            updateDebris(dt: dt)
            updateScrap(dt: dt)
            updatePills(dt: dt)
            updateAnglerFish(dt: dt)
            updateCroissants(dt: dt)
            updateCoffeeMakers(dt: dt)
            updateHotDogs(dt: dt)
            updateShield(dt: dt)
            serviceAtHome(dt: dt)
            clampToMap()
        }

        // Always tick pill FX once per playing frame (not tied to pickup updates).
        tickPillTimers(dt: dt)
        tickHotDogMode()
        updatePillStatusLabel()
        pruneClobberComics()
        if clobberTitleBornAt > 0, clobberTitleAge == nil {
            clobberTitleBornAt = 0
        }
        if finalBattleTitleBornAt > 0, finalBattleTitleAge == nil {
            finalBattleTitleBornAt = 0
        }
        updateGroundFires(dt: dt)

        refreshReadoutsIfDue(dt: dt)
        if bannerTimer > 0 {
            bannerTimer -= dt
            if bannerTimer <= 0 { bannerOverlay = nil }
        }
        if airstrikeBannerLife > 0 {
            airstrikeBannerLife -= dt
            if airstrikeBannerLife <= 0 { airstrikeCallsign = nil }
        }
        if forceFieldAbortTimer > 0 {
            forceFieldAbortTimer -= dt
            if forceFieldAbortTimer <= 0 { forceFieldAbortLine = nil }
        }
        updateScrapBuild(dt: dt)
        updateScrapReadyBlink(dt: dt)
        damageFX.update(
            health: health,
            tank: tank,
            visual: isHotDogMode ? (hotDogVisual ?? tankVisual) : tankVisual,
            dt: dt
        )
        shake = max(0, shake - dt * 4)
    }

    // MARK: - Build

    /// Cheap sign-in / restore view: sky, lights, fog — no Meshy/OBJ/terrain.
    private func buildTitleScaffold() {
        // Lunar dust fog (matches darkened regolith terrain).
        let dust = NSColor(calibratedRed: 0.26, green: 0.25, blue: 0.24, alpha: 1)
        scene.background.contents = NSColor.black
        scene.fogStartDistance = 240
        scene.fogEndDistance = 640
        scene.fogColor = dust
        lastHorizonDusk = nil
        lastHorizonShop = false

        let ambient = SCNNode()
        ambient.name = "ambient"
        ambient.light = SCNLight()
        ambient.light?.type = .ambient
        ambient.light?.intensity = 220
        ambient.light?.color = NSColor(calibratedRed: 0.55, green: 0.55, blue: 0.58, alpha: 1)
        scene.rootNode.addChildNode(ambient)
        ambientLight = ambient.light

        let sun = SCNNode()
        sun.name = "sun"
        sun.light = SCNLight()
        sun.light?.type = .directional
        sun.light?.intensity = 1400
        sun.light?.castsShadow = false
        sun.light?.color = NSColor(calibratedRed: 1.0, green: 0.98, blue: 0.94, alpha: 1)
        sun.eulerAngles = SCNVector3(-0.75, 0.55, 0)
        scene.rootNode.addChildNode(sun)
        sunNode = sun

        let fill = SCNNode()
        fill.name = "fill"
        fill.light = SCNLight()
        fill.light?.type = .directional
        fill.light?.intensity = 280
        fill.light?.color = NSColor(calibratedRed: 0.38, green: 0.42, blue: 0.55, alpha: 1)
        fill.eulerAngles = SCNVector3(-0.2, -1.4, 0)
        scene.rootNode.addChildNode(fill)
        fillNode = fill

        // Overhead key — lifts vehicle roofs, turrets, and floating pickups (croissants, etc.).
        let top = SCNNode()
        top.name = "topFill"
        top.light = SCNLight()
        top.light?.type = .directional
        top.light?.intensity = 520
        top.light?.castsShadow = false
        top.light?.color = NSColor(calibratedRed: 0.92, green: 0.93, blue: 0.98, alpha: 1)
        top.eulerAngles = SCNVector3(-1.45, 0.15, 0)
        scene.rootNode.addChildNode(top)
        topFillLight = top.light

        if cameraNode.parent == nil {
            cameraNode.camera = SCNCamera()
            cameraNode.camera?.zNear = 0.2
            cameraNode.camera?.zFar = CGFloat(MissionConfig.viewDistance)
            cameraNode.camera?.fieldOfView = 52
            cameraNode.camera?.wantsHDR = MissionConfig.powerSaverHDR
            cameraNode.camera?.bloomIntensity = 0
            // Blacker sky/dirt would otherwise auto-expose tanks/orbs brighter — lock EV.
            cameraNode.camera?.wantsExposureAdaptation = false
            cameraNode.camera?.minimumExposure = 0
            cameraNode.camera?.maximumExposure = 0
            cameraNode.camera?.exposureOffset = CGFloat(MissionConfig.cameraExposureOffset)
        } else if let cam = cameraNode.camera {
            cam.wantsExposureAdaptation = false
            cam.minimumExposure = 0
            cam.maximumExposure = 0
            cam.exposureOffset = CGFloat(MissionConfig.cameraExposureOffset)
        }
        for child in cameraNode.childNodes {
            child.removeFromParentNode()
        }
        moonNode = nil
        moonSpinNode = nil
        skyFarNode = nil
        skyNearNode = nil
        skyMaterial = nil
        if cameraNode.parent == nil {
            scene.rootNode.addChildNode(cameraNode)
        }
        addSky(to: cameraNode)
        updateTitleCamera(dt: 0)
    }

    /// Full sync rebuild (restart). Hits static caches after the first Instant Action.
    private func buildScene() {
        buildTitleScaffold()
        installTerrain()
        installTank()
        warmBananaGun()
        warmAppleScout()
        warmOrangeTank()
        warmGrapeCannon()
        warmWatermelonTank()
        warmMothership()
        warmSignalCannon()
        deployGarrison()
    }

    private func maybeBeginIntro() {
        showIntro = true
        introStep = 0
        showHelp = false
        wingMenuOpen = false
        paused = true
        input.setPaused(true)
        input.releaseMouse()
        input.clearHeld()
        velocityXZ = .zero
        speed = 0
        grenadeCharge = 0
        grenadeMarker.isHidden = true
    }

    private func handleIntroInput(_ frame: GameInputState, releasedPause: inout Bool) {
        if frame.helpPressed {
            finishIntro()
            showHelp = true
            input.setPaused(true)
            input.clearHeld()
            velocityXZ = .zero
            speed = 0
            grenadeCharge = 0
            grenadeMarker.isHidden = true
        } else if frame.startPressed {
            if introStep + 1 >= IntroBriefing.cardCount {
                finishIntro()
                releasedPause = true
            } else {
                introStep += 1
            }
        } else if frame.escapePressed {
            finishIntro()
            releasedPause = true
        }
    }

    private func finishIntro() {
        showIntro = false
        introStep = 0
        if !showHelp {
            input.setPaused(false)
        }
    }

    private func beginInstantActionLoad() {
        if Self.assetsWarmed {
            // Second Instant Action in-process — skip the briefing.
            missionState = .playing
            loadingLine = ""
            loadingFrac = 0
            loadingDoneSteps = []
            loadStep = nil
            loadAnnounceOnly = false
            installTerrain()
            installTank()
            warmBananaGun()
            warmAppleScout()
            warmOrangeTank()
            warmGrapeCannon()
            warmWatermelonTank()
            warmMothership()
            warmSignalCannon()
            deployGarrison()
            maybeBeginIntro()
            return
        }

        missionState = .loading
        loadStep = .terrain
        loadingLine = InstantActionLoadStep.terrain.line
        loadingFrac = 0
        loadingDoneSteps = []
        loadAnnounceOnly = true
    }

    private func advanceInstantActionLoad() {
        if loadAnnounceOnly {
            loadAnnounceOnly = false
            return
        }
        guard let step = loadStep else { return }

        switch step {
        case .terrain:
            installTerrain()
        case .hull:
            installTank()
        case .gun:
            warmBananaGun()
        case .apple:
            warmAppleScout()
        case .orange:
            warmOrangeTank()
        case .grape:
            warmGrapeCannon()
        case .watermelon:
            warmWatermelonTank()
        case .mothership:
            warmMothership()
        case .cannon:
            warmSignalCannon()
        case .deploy:
            deployGarrison()
            loadingDoneSteps.append(step.doneLabel)
            loadingFrac = 1
            loadingLine = "READY"
            loadStep = nil
            loadAnnounceOnly = false
            missionState = .playing
            loadingLine = ""
            loadingFrac = 0
            loadingDoneSteps = []
            maybeBeginIntro()
            return
        }

        loadingDoneSteps.append(step.doneLabel)
        loadingFrac = step.progressAfter
        if let next = step.next {
            loadStep = next
            loadingLine = next.line
        }
    }

    private func installTerrain() {
        scene.rootNode.childNode(withName: "terrain", recursively: false)?.removeFromParentNode()
        // Fresh lunar layout each Instant Action run.
        let seed = UInt64.random(in: 1 ... .max)
        let built = TerrainBuilder.make(
            worldSize: worldSize,
            resolution: MissionConfig.terrainResolution,
            seed: seed
        )
        sampler = built.sampler
        solids = built.solids
        scene.rootNode.addChildNode(built.node)
        NSLog("BananaBlaster: terrain seed \(seed)")
    }

    private func installTank() {
        do {
            tank = try TankLoader.loadBananaTank()
            NSLog("BananaBlaster: using Meshy banana tank")
        } catch {
            NSLog("BananaBlaster: tank load failed \(error) — using placeholder")
            tank = makePlaceholderTank()
        }
        tankVisual = tank.childNode(withName: "tankVisual", recursively: true)
        tankVisual?.isHidden = false
        TankLoader.attachHardware(to: tank)
    }

    private func warmBananaGun() {
        _ = BananaShotLoader.make(scale: 1)
        WorldPickupLoader.preload()
        _ = EnemyModelLoader.loadFruit(.strawberry)
        _ = EnemyModelLoader.loadFruit(.raspberry)
        _ = EnemyModelLoader.loadFruit(.lemon)
        _ = EnemyModelLoader.loadBagBros()
        _ = EnemyModelLoader.loadFruit(.theBomb)
    }

    private func warmAppleScout() {
        _ = EnemyModelLoader.loadFruit(.apple)
    }

    private func warmOrangeTank() {
        _ = EnemyModelLoader.loadFruit(.orange)
    }

    private func warmGrapeCannon() {
        _ = EnemyModelLoader.loadFruit(.grape)
    }

    private func warmWatermelonTank() {
        _ = EnemyModelLoader.loadFruit(.watermelon)
    }

    private func warmMothership() {
        _ = EnemyModelLoader.loadBananaPalace()
        _ = EnemyModelLoader.loadCitadelOfForbidden()
        _ = EnemyModelLoader.loadBase()
    }

    private func warmSignalCannon() {
        _ = EnemyModelLoader.loadCannon()
    }

    private func deployGarrison() {
        let spawn = playerSpawn()
        tank.position = SCNVector3(spawn.x, spawn.y, spawn.z)
        yaw = 0
        heading = 0
        if tank.parent == nil {
            scene.rootNode.addChildNode(tank)
        }
        addGrenadeMarker()
        spawnMission()
        updateCamera(dt: 1)
        damageFX.captureBaselines(from: tankVisual)
    }

    private func updateTitleCamera(dt: Float) {
        titleYaw += dt * 0.12
        let eye = SIMD3<Float>(
            sin(titleYaw) * 10,
            14,
            30 + cos(titleYaw) * 4
        )
        camPos = eye
        cameraNode.simdPosition = eye
        cameraNode.simdLook(
            at: SIMD3(8, 12, -28),
            up: SIMD3(0, 1, 0),
            localFront: SIMD3(0, 0, -1)
        )
        cameraNode.camera?.fieldOfView = 52
    }

    private func playerSpawn() -> SIMD3<Float> {
        let x: Float = 14
        // Clear of the Banana Palace footprint.
        let z = BaseBuilder.homeXZ.y + 48
        let ground = sampler.height(x: x, z: z)
        return SIMD3(x, TankLoader.rideHeight(groundY: ground, tank: tank), z)
    }

    private func spawnMission() {
        units.removeAll()
        enemyRecyclerIndices = []
        powerAuraBannerPads.removeAll()
        sitRepUnlockedPads.removeAll()
        sitRep = nil
        baseRadarMarks = []
        homeRadarMark = nil
        skySentinelUnlocked = false
        recyclerPips = Array(repeating: false, count: AssaultPad.allCases.count)
        recyclerPipColors = AssaultPad.allCases.map(\.mothershipTheme.pipColor)
        recyclersAlive = AssaultPad.startingPads.count
            + (MissionConfig.sentinel_testing ? 1 : 0)
        recyclersTotal = AssaultPad.startingPads.count
            + (MissionConfig.sentinel_testing ? 1 : 0)
        livesRemaining = MissionConfig.maxLives

        // Friendly mothership (south)
        let homeNode = BaseBuilder.makeRecycler(faction: .friendly, theme: .banana)
        placeBuilding(homeNode, at: BaseBuilder.homeXZ)
        homeRecyclerIndex = units.count
        units.append(UnitState(
            node: homeNode,
            fruit: nil,
            role: .recycler,
            faction: .friendly,
            health: MissionConfig.friendlyRecyclerHP,
            maxHealth: MissionConfig.friendlyRecyclerHP,
            alive: true,
            heading: 0,
            fireCool: 1.5,
            isSuper: true,
            baseScale: 1,
            isWalker: false,
            hoverPhase: 0,
            homeXZ: BaseBuilder.homeXZ,
            displayName: "BANANA PALACE",
            alerted: false,
            assaultPad: nil,
            enterable: false,
            spawnCool: 0,
            spawnReserve: 0,
            moveVel: .zero
        ))

        for pad in AssaultPad.startingPads {
            spawnAssaultPad(pad)
        }

        // Debug only: Sky Sentinel at start (see MissionConfig.sentinel_testing).
        if MissionConfig.sentinel_testing {
            skySentinelUnlocked = true
            spawnAssaultPad(.skySentinel)
            recyclersTotal = AssaultPad.startingPads.count + 1
            recyclersAlive = AssaultPad.startingPads.count + 1
        }

        spawnCaves()
        spawnPills()
        spawnAnglerFish()
        spawnCroissants()
        spawnCoffeeMakers()
        spawnHotDogs()

        // Allied citrus sky cruisers at home (clear of the Banana Palace footprint).
        if !MissionConfig.show_all_models {
            let allySpots: [SIMD2<Float>] = [
                SIMD2(BaseBuilder.homeXZ.x - 52, BaseBuilder.homeXZ.y + 28),
                SIMD2(BaseBuilder.homeXZ.x + 54, BaseBuilder.homeXZ.y - 12),
                SIMD2(BaseBuilder.homeXZ.x - 18, BaseBuilder.homeXZ.y + 48),
            ]
            for spot in allySpots.prefix(MissionConfig.allyGarrison) {
                spawnTank(
                    kind: .lemon,
                    faction: .friendly,
                    at: spot,
                    home: BaseBuilder.homeXZ,
                    scale: 1.65,
                    menace: 0
                )
            }
        } else {
            spawnShowAllModels()
        }

        // Marauders arrive in waves via `updateBaseRaids` — no free roam pack at t=0.

        let liveHostiles = units.filter {
            $0.faction == .enemy && ($0.role == .tank || $0.role == .hover)
        }.count
        let reserveLeft = units
            .filter { $0.faction == .enemy && $0.role == .recycler }
            .reduce(0) { $0 + $1.spawnReserve }
        hostilesAlive = liveHostiles
        hostilesTotal = liveHostiles + reserveLeft
        refreshNearestRecyclerHUD()
        refreshMothershipYardUnlock()
    }

    private func spawnAssaultPad(_ pad: AssaultPad) {
        let enemyNode = BaseBuilder.makeRecycler(faction: .enemy, theme: pad.mothershipTheme)
        placeBuilding(enemyNode, at: pad.xz)
        if pad.powerTowerCount > 0 {
            if pad == .skySentinel {
                attachBrutalistForceField(to: enemyNode)
            } else {
                attachPowerShieldRing(to: enemyNode, theme: pad.mothershipTheme)
            }
        }
        enemyRecyclerIndices.append(units.count)
        units.append(UnitState(
            node: enemyNode,
            fruit: nil,
            role: .recycler,
            faction: .enemy,
            health: pad.recyclerHP,
            maxHealth: pad.recyclerHP,
            alive: true,
            heading: .pi,
            fireCool: 2.0,
            isSuper: true,
            baseScale: 1,
            isWalker: false,
            hoverPhase: 0,
            homeXZ: pad.xz,
            displayName: "\(pad.displayName) MOTHERSHIP",
            alerted: false,
            assaultPad: pad,
            enterable: false,
            spawnCool: pad.spawnInterval * 0.5,
            spawnReserve: pad.reinforceReserve,
            moveVel: .zero
        ))

        let sentinelPad = pad == .skySentinel
        for i in 0..<pad.towerCount {
            let ang = Float(i) / Float(max(1, pad.towerCount)) * (.pi * 2) + 0.3
            let ring = sentinelPad
                ? MissionConfig.sentinelTowerRingRadius
                : MissionConfig.towerRingRadius + Float(pad.menace) * 3
            let spot = SIMD2(pad.xz.x + cos(ang) * ring, pad.xz.y + sin(ang) * ring)
            let tower = BaseBuilder.makeGunTower(faction: .enemy, theme: pad.mothershipTheme)
            placeBuilding(tower, at: spot)
            var towerHP = MissionConfig.towerHP + Float(pad.menace) * 55
            if sentinelPad {
                towerHP += MissionConfig.sentinelTowerHPBonus
            }
            units.append(UnitState(
                node: tower,
                fruit: nil,
                role: .tower,
                faction: .enemy,
                health: towerHP,
                maxHealth: towerHP,
                alive: true,
                heading: .pi,
                fireCool: Float(i) * (sentinelPad ? 0.08 : 0.7),
                isSuper: false,
                baseScale: 1,
                isWalker: pad.mobileTowers,
                hoverPhase: ang,
                homeXZ: pad.xz,
                displayName: sentinelPad ? "SENTINEL TURRET" : "SONIC MUSKET",
                alerted: false,
                assaultPad: pad,
                enterable: false,
                spawnCool: 0,
                spawnReserve: 0,
                moveVel: .zero,
                towerWeapon: .pinkGlob
            ))
        }

        // Power Towers — same disco beacons as every other pad (stationary).
        let powerCount = pad.powerTowerCount
        for i in 0..<powerCount {
            let ang = Float(i) / Float(max(1, powerCount)) * (.pi * 2) + 0.3 + (.pi / Float(max(1, powerCount)))
            let ring = MissionConfig.discoTowerRingRadius + Float(pad.menace) * 3.5
            let spot = SIMD2(pad.xz.x + cos(ang) * ring, pad.xz.y + sin(ang) * (ring * 0.92))
            let tower = BaseBuilder.makeDiscoBeaconTower(theme: pad.mothershipTheme)
            placeBuilding(tower, at: spot)
            let hp = MissionConfig.towerHP * MissionConfig.powerTowerHPBaseMult
                + Float(pad.menace) * MissionConfig.powerTowerHPMenace
            units.append(UnitState(
                node: tower,
                fruit: nil,
                role: .tower,
                faction: .enemy,
                health: hp,
                maxHealth: hp,
                alive: true,
                heading: .pi,
                fireCool: Float(i) * 0.85 + 0.4,
                isSuper: false,
                baseScale: 1,
                isWalker: false,
                hoverPhase: 0,
                homeXZ: pad.xz,
                displayName: "POWER TOWER",
                alerted: false,
                assaultPad: pad,
                enterable: false,
                spawnCool: 0,
                spawnReserve: 0,
                moveVel: .zero,
                towerWeapon: .discoBall,
                powerTowerQuadrant: sentinelPad ? i : nil
            ))
        }
        if sentinelPad {
            refreshBrutalistForceField()
        }

        let count = pad.initialGarrison
        let kinds = pad.garrisonKinds
        for i in 0..<count {
            let ang = Float(i) / Float(count) * (.pi * 2) + 0.4
            let radius: Float = 28 + Float(pad.menace) * 4
            let spot = SIMD2(pad.xz.x + cos(ang) * radius, pad.xz.y + sin(ang) * (radius - 4))
            spawnTank(
                kind: kinds[i % kinds.count],
                faction: .enemy,
                at: spot,
                home: pad.xz,
                scale: pad.unitScale,
                menace: pad.menace
            )
        }

        // Brutalist Compound — exactly two Durian protectors, fueled by Power Towers.
        if sentinelPad {
            let n = max(0, MissionConfig.durianProtectorCount)
            let radius = MissionConfig.durianHoldRadius
            for i in 0..<n {
                let ang = Float(i) / Float(max(1, n)) * (.pi * 2) + 1.1
                let spot = SIMD2(pad.xz.x + cos(ang) * radius, pad.xz.y + sin(ang) * (radius - 2))
                spawnTank(
                    kind: .durian,
                    faction: .enemy,
                    at: spot,
                    home: pad.xz,
                    scale: pad.unitScale,
                    menace: pad.menace
                )
                let ui = units.count - 1
                units[ui].health = MissionConfig.durianProtectorHP
                units[ui].maxHealth = MissionConfig.durianProtectorHP
                units[ui].displayName = "DURIAN TANK"
                units[ui].isSuper = true
            }
        }
    }

    private func placeBuilding(_ node: SCNNode, at xz: SIMD2<Float>) {
        let y = sampler.height(x: xz.x, z: xz.y)
        node.position = SCNVector3(xz.x, y, xz.y)
        scene.rootNode.addChildNode(node)
    }

    /// Debug showroom — every `FruitKind` parked north of the palace for visual QA.
    private func spawnShowAllModels() {
        let kinds = FruitKind.allCases
        let columns = 4
        let spacing: Float = 28
        let origin = SIMD2(
            BaseBuilder.homeXZ.x - Float(columns - 1) * spacing * 0.5,
            BaseBuilder.homeXZ.y + 72
        )
        for (i, kind) in kinds.enumerated() {
            let col = i % columns
            let row = i / columns
            let spot = SIMD2(
                origin.x + Float(col) * spacing,
                origin.y + Float(row) * spacing
            )
            let scale: Float
            switch kind {
            case .lemon: scale = 1.65
            case .mothership: scale = 0.55
            case .durian: scale = 1.0
            case .theBomb: scale = 1.0
            case .marauder: scale = MissionConfig.marauderSpawnScale
            default: scale = 1.35
            }
            spawnTank(
                kind: kind,
                faction: .friendly,
                at: spot,
                home: BaseBuilder.homeXZ,
                scale: scale,
                menace: 0
            )
        }
        bannerOverlay = "SHOW ALL MODELS"
        bannerTimer = 3.2
    }

    private func spawnTank(
        kind: FruitKind,
        faction: UnitFaction,
        at xz: SIMD2<Float>,
        home: SIMD2<Float>,
        scale: Float,
        menace: Int
    ) {
        let node = FruitTankBuilder.make(kind, menace: menace)
        let kindScale: Float
        switch kind {
        case .orange: kindScale = MissionConfig.orangeScaleMult
        case .grape: kindScale = MissionConfig.grapeScaleMult
        case .lemon: kindScale = MissionConfig.lemonScaleMult
        case .watermelon: kindScale = MissionConfig.watermelonScaleMult
        case .durian: kindScale = MissionConfig.durianScaleMult
        default: kindScale = 1
        }
        let spawnScale = scale * kindScale
        node.scale = SCNVector3(spawnScale, spawnScale, spawnScale)
        let hovers = kind == .apple || kind == .lemon || kind == .bagBros || kind == .mothership
            || kind == .theBomb
        let hoverAlt: Float
        switch kind {
        case .lemon: hoverAlt = MissionConfig.citrusCruiserHoverAltitude * spawnScale
        case .bagBros: hoverAlt = MissionConfig.bagBrosHoverAltitude * spawnScale
        case .mothership: hoverAlt = MissionConfig.mothershipHoverAltitude * spawnScale
        case .theBomb: hoverAlt = MissionConfig.theBombHoverAltitude * spawnScale
        default: hoverAlt = MissionConfig.appleHoverAltitude * spawnScale
        }
        let ground = sampler.height(x: xz.x, z: xz.y)
        node.position = SCNVector3(xz.x, ground + (hovers ? hoverAlt : 0), xz.y)
        let toHome = home - xz
        let heading = atan2(toHome.x, toHome.y) + .pi
        scene.rootNode.addChildNode(node)
        let hpMult: Float = 1 + Float(menace) * 0.45
        let baseHP = kind.isHeavy ? MissionConfig.heavyHP : MissionConfig.tankHP
        let hp = kind == .theBomb ? MissionConfig.theBombHP : baseHP * hpMult
        let pad = AssaultPad.allCases.first { length($0.xz - home) < 1 }
        // Deterministic bob phase from spawn position (no RNG jitter).
        let phase = (xz.x * 0.17 + xz.y * 0.13)
        units.append(UnitState(
            node: node,
            fruit: kind,
            role: hovers ? .hover : .tank,
            faction: faction,
            health: hp,
            maxHealth: hp,
            alive: true,
            heading: heading,
            fireCool: 0.6 + abs(sin(phase)) * 0.8,
            isSuper: kind.isHeavy || menace >= 2,
            baseScale: spawnScale,
            isWalker: hovers,
            hoverPhase: phase,
            homeXZ: home,
            displayName: kind.displayName,
            alerted: false,
            assaultPad: pad,
            enterable: false,
            spawnCool: 0,
            spawnReserve: 0,
            moveVel: .zero,
            isBagBros: kind == .bagBros && faction == .friendly,
            isScrapMothership: kind == .mothership && faction == .friendly,
            isTheBomb: kind == .theBomb && faction == .friendly,
            bombPower: 1
        ))
        if kind == .durian, faction == .enemy {
            BaseBuilder.attachDurianFlipSpot(to: node, spawnScale: spawnScale)
        }
    }

    private func addSky(to camera: SCNNode) {
        // Far field — opaque near-black + dim stars (smallest parallax).
        let far = makeStarDome(
            name: "sky",
            texture: TextureFactory.starsFar(size: 2048),
            radius: 60,
            renderingOrder: -20,
            additive: false
        )
        skyMaterial = far.geometry?.firstMaterial
        skyFarNode = far
        camera.addChildNode(far)

        // Near field — additive bright pinpricks (stronger parallax, reads closer).
        let near = makeStarDome(
            name: "skyNear",
            texture: TextureFactory.starsNear(size: 2048),
            radius: 58,
            renderingOrder: -19,
            additive: true
        )
        skyNearNode = near
        camera.addChildNode(near)

        moonBaseLocal = SIMD3(
            MissionConfig.moonLocalX,
            MissionConfig.moonLocalY,
            MissionConfig.moonLocalZ
        )
        if let moon = makePixelMoon() {
            moon.name = "moon"
            moon.simdPosition = moonBaseLocal
            moon.renderingOrder = -18
            moon.castsShadow = false
            camera.addChildNode(moon)
            moonNode = moon
            moonSpinNode = moon.childNode(withName: "moonMesh", recursively: false) ?? moon
        }
        updateSkyParallax(dt: 0)
    }

    private func makeStarDome(
        name: String,
        texture: NSImage,
        radius: CGFloat,
        renderingOrder: Int,
        additive: Bool
    ) -> SCNNode {
        let dome = SCNSphere(radius: radius)
        dome.segmentCount = 24
        let skyMat = SCNMaterial()
        skyMat.lightingModel = .constant
        skyMat.diffuse.contents = texture
        skyMat.diffuse.magnificationFilter = .nearest
        skyMat.diffuse.minificationFilter = .nearest
        skyMat.diffuse.mipFilter = .none
        skyMat.diffuse.wrapS = .clamp
        skyMat.diffuse.wrapT = .clamp
        skyMat.diffuse.maxAnisotropy = 1
        skyMat.isDoubleSided = true
        skyMat.cullMode = .front
        skyMat.writesToDepthBuffer = false
        skyMat.readsFromDepthBuffer = false
        skyMat.emission.contents = NSColor.black
        skyMat.emission.intensity = 0
        if additive {
            skyMat.blendMode = .add
        }
        dome.materials = [skyMat]
        let sky = SCNNode(geometry: dome)
        sky.name = name
        sky.renderingOrder = renderingOrder
        sky.castsShadow = false
        return sky
    }

    /// Drift star layers + moon against world motion so depth reads as parallax.
    private func updateSkyParallax(dt: Float) {
        let p = cameraNode.simdWorldPosition
        let yawFar = p.x * MissionConfig.skyParallaxFar
        let pitchFar = p.z * MissionConfig.skyParallaxFar
        let yawNear = p.x * MissionConfig.skyParallaxNear
        let pitchNear = p.z * MissionConfig.skyParallaxNear
        skyFarNode?.eulerAngles = SCNVector3(pitchFar, yawFar, 0)
        skyNearNode?.eulerAngles = SCNVector3(pitchNear, yawNear, 0)

        if let moon = moonNode {
            let k = MissionConfig.moonParallax
            // Counter-drift in camera space — moon lags world travel vs glued starfields.
            let drift = SIMD3(
                -p.x * k,
                -p.y * k * MissionConfig.moonParallaxY,
                -p.z * k
            )
            moon.simdPosition = moonBaseLocal + drift
            // Bank harder than near stars so it slides across them while spinning.
            let tilt = MissionConfig.moonParallaxTilt
            moon.eulerAngles.x = CGFloat(pitchNear * tilt)
            moon.eulerAngles.z = CGFloat(-yawNear * tilt * 0.55)
        }
        if dt > 0, let spin = moonSpinNode {
            spin.eulerAngles.y += CGFloat(MissionConfig.moonSpinRadPerSec * dt)
        }
    }

    /// Equirect moon map on a height-displaced sphere — camera-local, unlit, spins on Y.
    private func makePixelMoon() -> SCNNode? {
        guard let mapURL =
            Bundle.module.url(forResource: "moonMap", withExtension: "jpg", subdirectory: "Sky")
            ?? Bundle.module.url(forResource: "moonMap", withExtension: "jpg"),
            let mapImage = NSImage(contentsOf: mapURL)
        else {
            NSLog("BananaBlaster: moonMap.jpg missing — falling back to pixelMoon.usdz")
            return makeMeshyPixelMoonFallback()
        }

        let radius = MissionConfig.moonSize * 0.5
        let geometry = makeBumpyMoonGeometry(
            radius: radius,
            segments: MissionConfig.moonSphereSegments,
            heightMap: mapImage,
            bumpAmplitude: MissionConfig.moonBumpAmplitude * radius
        )

        let mat = SCNMaterial()
        mat.lightingModel = .constant
        mat.diffuse.contents = mapImage
        mat.diffuse.wrapS = .repeat
        mat.diffuse.wrapT = .clamp
        mat.diffuse.magnificationFilter = .linear
        mat.diffuse.minificationFilter = .linear
        mat.diffuse.mipFilter = .linear
        mat.emission.contents = mapImage
        mat.emission.intensity = CGFloat(MissionConfig.moonEmission)
        mat.emission.wrapS = .repeat
        mat.emission.wrapT = .clamp
        mat.writesToDepthBuffer = false
        mat.readsFromDepthBuffer = false
        geometry.materials = [mat]

        let mesh = SCNNode(geometry: geometry)
        mesh.name = "moonMesh"
        mesh.castsShadow = false

        let root = SCNNode()
        root.addChildNode(mesh)
        NSLog(
            "BananaBlaster: moon sphere map=%@ size=%.2f bump=%.2f",
            mapURL.lastPathComponent,
            MissionConfig.moonSize,
            MissionConfig.moonBumpAmplitude
        )
        return root
    }

    /// UV sphere with radial displacement from map luminance (bright ridges = humps).
    private func makeBumpyMoonGeometry(
        radius: Float,
        segments: Int,
        heightMap: NSImage,
        bumpAmplitude: Float
    ) -> SCNGeometry {
        let slices = max(16, segments)
        let stacks = max(12, segments * 3 / 4)
        let heights = MoonHeightSampler(image: heightMap)

        var vertices: [SCNVector3] = []
        var normals: [SCNVector3] = []
        var uvs: [SIMD2<Float>] = []
        vertices.reserveCapacity((stacks + 1) * (slices + 1))
        normals.reserveCapacity((stacks + 1) * (slices + 1))
        uvs.reserveCapacity((stacks + 1) * (slices + 1))

        for stack in 0...stacks {
            let v = Float(stack) / Float(stacks)
            let phi = v * .pi
            let sinPhi = sin(phi)
            let cosPhi = cos(phi)
            for slice in 0...slices {
                let u = Float(slice) / Float(slices)
                let theta = u * .pi * 2
                let dir = SIMD3(
                    sinPhi * cos(theta),
                    cosPhi,
                    sinPhi * sin(theta)
                )
                let sampleV = min(0.999, max(0.001, v))
                let h = heights.luminance(u: u, v: sampleV)
                let r = radius + (h - 0.45) * bumpAmplitude
                let p = dir * r
                vertices.append(SCNVector3(p.x, p.y, p.z))
                normals.append(SCNVector3(dir.x, dir.y, dir.z))
                uvs.append(SIMD2(u, v))
            }
        }

        var indices: [Int32] = []
        indices.reserveCapacity(stacks * slices * 6)
        let stride = slices + 1
        for stack in 0..<stacks {
            for slice in 0..<slices {
                let i0 = Int32(stack * stride + slice)
                let i1 = i0 + 1
                let i2 = i0 + Int32(stride)
                let i3 = i2 + 1
                indices.append(contentsOf: [i0, i1, i2, i1, i3, i2])
            }
        }

        var uvPacked = [Float]()
        uvPacked.reserveCapacity(uvs.count * 2)
        for uv in uvs {
            uvPacked.append(uv.x)
            uvPacked.append(uv.y)
        }

        let srcV = SCNGeometrySource(vertices: vertices)
        let srcN = SCNGeometrySource(normals: normals)
        let srcUV = SCNGeometrySource(
            data: Data(bytes: uvPacked, count: uvPacked.count * 4),
            semantic: .texcoord,
            vectorCount: uvs.count,
            usesFloatComponents: true,
            componentsPerVector: 2,
            bytesPerComponent: 4,
            dataOffset: 0,
            dataStride: 8
        )
        let element = SCNGeometryElement(indices: indices, primitiveType: .triangles)
        return SCNGeometry(sources: [srcV, srcN, srcUV], elements: [element])
    }

    /// Legacy Meshy moon if `moonMap.jpg` is absent.
    private func makeMeshyPixelMoonFallback() -> SCNNode? {
        guard let url =
            Bundle.module.url(forResource: "pixelMoon", withExtension: "usdz", subdirectory: "Sky")
            ?? Bundle.module.url(forResource: "pixelMoon", withExtension: "usdz")
        else {
            NSLog("BananaBlaster: pixelMoon.usdz missing")
            return nil
        }
        do {
            let loaded = try SCNScene(
                url: url,
                options: [
                    .convertToYUp: true,
                    .createNormalsIfAbsent: true,
                ]
            )
            let content = SCNNode()
            content.name = "moonMesh"
            for child in loaded.rootNode.childNodes {
                content.addChildNode(child.clone())
            }
            guard !content.childNodes.isEmpty else {
                NSLog("BananaBlaster: pixelMoon.usdz empty")
                return nil
            }

            let emit = MissionConfig.moonEmission
            content.enumerateHierarchy { node, _ in
                node.castsShadow = false
                guard let mats = node.geometry?.materials else { return }
                for mat in mats {
                    mat.lightingModel = .constant
                    mat.writesToDepthBuffer = false
                    mat.readsFromDepthBuffer = false
                    if mat.emission.contents == nil {
                        mat.emission.contents = mat.diffuse.contents
                            ?? NSColor(calibratedWhite: 0.55, alpha: 1)
                    }
                    mat.emission.intensity = CGFloat(emit)
                }
            }

            var (minB, maxB) = content.boundingBox
            let midX = (minB.x + maxB.x) * 0.5
            let midY = (minB.y + maxB.y) * 0.5
            let midZ = (minB.z + maxB.z) * 0.5
            content.pivot = SCNMatrix4MakeTranslation(midX, midY, midZ)

            let longest = max(
                Float(maxB.x - minB.x),
                max(Float(maxB.y - minB.y), Float(maxB.z - minB.z))
            )
            let target = MissionConfig.moonSize
            if longest > 0.01 {
                let s = target / longest
                content.scale = SCNVector3(s, s, s)
            }

            let root = SCNNode()
            root.addChildNode(content)
            NSLog("BananaBlaster: pixel moon fallback target=%.2f", target)
            return root
        } catch {
            NSLog("BananaBlaster: pixelMoon load failed \(error)")
            return nil
        }
    }

    private func makePlaceholderTank() -> SCNNode {
        let root = SCNNode()
        root.name = "tank"
        let box = SCNNode(geometry: SCNBox(width: 3.2, height: 1.2, length: 4.5, chamferRadius: 0.1))
        box.geometry?.firstMaterial?.diffuse.contents = NSColor.systemYellow
        box.geometry?.firstMaterial?.lightingModel = .blinn
        box.geometry?.firstMaterial?.fillMode = .fill
        box.name = "tankVisual"
        box.position = SCNVector3(0, 0.6, 0)
        root.addChildNode(box)
        TankLoader.attachHardware(to: root)
        return root
    }

    private func addGrenadeMarker() {
        let peel = NSColor(calibratedRed: 1.0, green: 0.84, blue: 0.12, alpha: 1)
        let root = SCNNode()
        root.name = "grenadeMarker"

        let disc = SCNCylinder(radius: 1.7, height: 0.05)
        let discMat = SCNMaterial()
        discMat.lightingModel = .constant
        discMat.diffuse.contents = peel.withAlphaComponent(0.28)
        discMat.emission.contents = peel.withAlphaComponent(0.2)
        discMat.transparency = 0.55
        discMat.writesToDepthBuffer = false
        disc.materials = [discMat]
        root.addChildNode(SCNNode(geometry: disc))

        let ring = SCNTorus(ringRadius: 1.7, pipeRadius: 0.07)
        let ringMat = SCNMaterial()
        ringMat.lightingModel = .constant
        ringMat.diffuse.contents = peel
        ringMat.emission.contents = peel
        ring.materials = [ringMat]
        root.addChildNode(SCNNode(geometry: ring))

        let cross = SCNBox(width: 0.12, height: 0.04, length: 3.2, chamferRadius: 0)
        cross.materials = [ringMat]
        let c0 = SCNNode(geometry: cross)
        let c1 = SCNNode(geometry: cross)
        c1.eulerAngles.y = .pi / 2
        root.addChildNode(c0)
        root.addChildNode(c1)

        root.isHidden = true
        root.castsShadow = false
        scene.rootNode.addChildNode(root)
        grenadeMarker = root
    }

    // MARK: - Horizon

    /// West of the map is night, east is dusk. Lights follow whoever you're controlling.
    private func updateHorizonLight() {
        let x: Float
        if missionState == .playing, controlMode != .tank, let s = spaceman {
            x = s.simdPosition.x
        } else if tank.parent != nil {
            x = tank.simdPosition.x
        } else {
            x = camPos.x
        }
        let half = max(1, worldSize * 0.5)
        let linear = Math.clamp(x / half * 0.5 + 0.5, 0, 1)
        let dusk = linear * linear * (3 - 2 * linear)
        let shop = caveShopPrize != nil
        if let lastHorizonDusk, shop == lastHorizonShop, abs(dusk - lastHorizonDusk) < 0.004 {
            return
        }
        lastHorizonDusk = dusk
        lastHorizonShop = shop
        let w = Math.clamp(MissionConfig.atmosphereWarmth, 0, 1)

        // Steely lunar dusk vs a muted warm steel (not peach — peach fog reads pink).
        let coolAmb = SIMD3<Float>(0.40, 0.46, 0.58)
        let warmAmb = SIMD3<Float>(0.48, 0.46, 0.52)
        let coolSun = SIMD3<Float>(0.82, 0.88, 0.98)
        let warmSun = SIMD3<Float>(0.92, 0.86, 0.78)
        let coolFill = SIMD3<Float>(0.36, 0.44, 0.58)
        let warmFill = SIMD3<Float>(0.48, 0.46, 0.52)
        let coolFog = SIMD3<Float>(0.10, 0.12, 0.18)
        let warmFog = SIMD3<Float>(0.14, 0.14, 0.17)
        // Sky / backdrop only — near-black void; do not touch gameplay light intensities below.
        let coolBg = SIMD3<Float>(0.004, 0.005, 0.008)
        let warmBg = SIMD3<Float>(0.01, 0.01, 0.014)
        let coolSky = SIMD3<Float>(0.02, 0.028, 0.045)
        let warmSky = SIMD3<Float>(0.04, 0.038, 0.048)

        let duskAmb = mix3(coolAmb, warmAmb, w)
        let duskSun = mix3(coolSun, warmSun, w)
        let duskFill = mix3(coolFill, warmFill, w)
        let duskFog = mix3(coolFog, warmFog, w)
        let duskBg = mix3(coolBg, warmBg, w)
        let duskSky = mix3(coolSky, warmSky, w)

        ambientLight?.color = color(mix3(SIMD3(0.16, 0.20, 0.30), duskAmb, dusk))
        ambientLight?.intensity = CGFloat(Math.lerp(140, 260, dusk))

        sunNode?.light?.color = color(mix3(SIMD3(0.50, 0.60, 0.88), duskSun, dusk))
        sunNode?.light?.intensity = CGFloat(Math.lerp(420, 1350, dusk))
        sunNode?.eulerAngles = SCNVector3(
            CGFloat(Math.lerp(-1.15, -0.32, dusk)),
            CGFloat(Math.lerp(-0.9, 1.15, dusk)),
            0
        )

        fillNode?.light?.color = color(mix3(SIMD3(0.26, 0.32, 0.46), duskFill, dusk))
        fillNode?.light?.intensity = CGFloat(Math.lerp(180, 320, dusk))

        // Strong zenith fill so tank tops / fruit hulls / croissants stay readable.
        topFillLight?.color = color(mix3(SIMD3(0.82, 0.86, 0.95), duskSun, dusk))
        topFillLight?.intensity = CGFloat(Math.lerp(420, 600, dusk))

        scene.fogColor = color(mix3(SIMD3(0.035, 0.045, 0.08), duskFog, dusk))
        scene.fogStartDistance = CGFloat(Math.lerp(160, 300, dusk))
        scene.fogEndDistance = CGFloat(Math.lerp(420, 760, dusk))
        if caveShopPrize != nil {
            // Floating shop peek — keep a pure black void behind the prize.
            scene.background.contents = NSColor.black
            skyMaterial?.emission.contents = NSColor.black
            skyMaterial?.emission.intensity = 0
        } else {
            scene.background.contents = color(mix3(SIMD3(0.004, 0.005, 0.008), duskBg, dusk))
            let skyGlow = Math.lerp(0.008, MissionConfig.atmosphereSkyGlow, dusk)
            skyMaterial?.emission.contents = color(mix3(SIMD3(0.005, 0.01, 0.02), duskSky, dusk))
            skyMaterial?.emission.intensity = CGFloat(skyGlow)
        }
    }

    private func mix3(_ a: SIMD3<Float>, _ b: SIMD3<Float>, _ t: Float) -> SIMD3<Float> {
        a + (b - a) * t
    }

    private func color(_ rgb: SIMD3<Float>) -> NSColor {
        NSColor(calibratedRed: CGFloat(rgb.x), green: CGFloat(rgb.y), blue: CGFloat(rgb.z), alpha: 1)
    }

    /// Cruise the allies match: sprint in the tank, walk speed on foot.
    private var playerDriveSpeed: Float {
        switch controlMode {
        case .tank:
            let base = sprinting ? MissionConfig.tankSprintSpeed : MissionConfig.tankSpeed
            return base * (isGiant ? MissionConfig.giantSpeedMult : 1)
        case .onFoot, .cave:
            let base = sprinting ? MissionConfig.footSprintSpeed : MissionConfig.footSpeed
            return max(speed, base * 0.85)
        }
    }

    /// Second W within a third of a second holds sprint until throttle is released.
    private func noteThrottleTap(forwardHeld: Bool) {
        let edge = forwardHeld && !forwardWasHeld
        forwardWasHeld = forwardHeld
        if !forwardHeld {
            sprinting = false
            return
        }
        guard edge else { return }
        let now = ProcessInfo.processInfo.systemUptime
        if now - lastForwardTap < 0.32 {
            sprinting = true
            lastForwardTap = -10
        } else {
            lastForwardTap = now
        }
    }

    // MARK: - Vehicle

    private func updateVehicle(dt: Float, input: GameInputState) {
        jumpCooldown = max(0, jumpCooldown - dt)
        fireCooldown = max(0, fireCooldown - dt)
        hoverTimer = max(0, hoverTimer - dt)
        boostTimer = max(0, boostTimer - dt)
        syncPilotBody()

        if input.recover {
            verticalVelocity = 0
            speed = 0
            velocityXZ = .zero
            gunPitch = 0
            health = min(100, health + 25)
            damageFX.update(health: health, tank: tank, visual: tankVisual, dt: 0, force: true)
            self.input.clearHeld()
        }

        let strafe: Float = (input.steerRight ? 1 : 0) - (input.steerLeft ? 1 : 0)
        let throttle: Float = (input.forward ? 1 : 0) - (input.reverse ? 1 : 0)

        noteThrottleTap(forwardHeld: input.forward)

        yaw -= input.mouseDelta.x * 0.0045
        yaw = Math.wrapAngle(yaw)
        heading = yaw

        gunPitch += input.mouseDelta.y * 0.0036
        gunPitch = Math.clamp(gunPitch, gunPitchMin(), 0.38)
        if let mount = tank.childNode(withName: "gunMount", recursively: false) {
            mount.eulerAngles.x = CGFloat(-gunPitch)
        }

        var maxSpeed = playerDriveSpeed
            + (boostTimer > 0 ? MissionConfig.tankBoostSpeedBonus : 0)
            + (isFlyingPill ? MissionConfig.flightPillSpeedBonus : 0)
            + (isCoffeeRushed ? MissionConfig.coffeeSpeedBonus : 0)
        // Air W / WW — quicker horizontal cruise than ground driving.
        if !onGround {
            maxSpeed *= sprinting
                ? MissionConfig.tankAirSprintMult
                : MissionConfig.tankAirSpeedMult
        }
        let forward = Math.forwardXZ(yaw: yaw)
        let right = SIMD3(forward.z, 0, -forward.x)
        var wish = forward * throttle - right * strafe
        let wishLen = length(SIMD2(wish.x, wish.z))
        if wishLen > 1 {
            wish.x /= wishLen
            wish.z /= wishLen
        }

        let wishVel = wish * maxSpeed
        let rate: Float = wishLen > 0.01 ? (onGround ? 70 : 95) : 95
        velocityXZ = Math.approach(velocityXZ, wishVel, maxDelta: rate * dt)
        if length(velocityXZ) < 0.08, wishLen < 0.01 {
            velocityXZ = .zero
        }
        speed = length(velocityXZ)

        var pos = SIMD3<Float>(Float(tank.position.x), Float(tank.position.y), Float(tank.position.z))
        pos.x += velocityXZ.x * dt
        pos.z += velocityXZ.z * dt
        let hullR: Float = 1.45 * giantScale
        let hullH: Float = 1.8 * giantScale
        if pushOutOfRocks(&pos, radius: hullR, height: hullH, cancelVelocity: true) {
            speed = length(velocityXZ)
        }
        if pushOutOfUnits(&pos, radius: hullR, height: hullH, cancelVelocity: true, skipUnitIndex: pilotedUnitIndex) {
            speed = length(velocityXZ)
        }

        jetBoostCool = max(0, jetBoostCool - dt)

        // Double-tap Shift in the air: punch-up boost.
        if input.jump, !onGround, pilotedUnitIndex == nil {
            let now = ProcessInfo.processInfo.systemUptime
            if now - lastJumpTapTime < 0.32, jetBoostCool <= 0, jetFuel >= MissionConfig.jetBoostCost {
                verticalVelocity = max(verticalVelocity, 0) + MissionConfig.jetBoostImpulse
                jetFuel = max(0, jetFuel - MissionConfig.jetBoostCost)
                jetBoostCool = 0.85
                boostTimer = 0.4
                shake = max(shake, 0.22)
                lastJumpTapTime = -10
            } else {
                lastJumpTapTime = now
            }
        }

        let sit = sitOnTerrain(at: pos, forward: forward, right: right)
        let floorY = TankLoader.rideHeight(groundY: sit.y, tank: tank)
        let ceiling = sit.y + (isFlyingPill ? MissionConfig.flyPillCeiling : MissionConfig.jetCeiling)
        let inLander = pilotedUnitIndex != nil

        if isFlyingPill {
            flySoftLanding = false
            // Positive flight pill — free lift, no fuel burn, soft gravity.
            jetFuel = MissionConfig.jetFuelMax
            if input.jumpHeld, pos.y < ceiling {
                verticalVelocity += MissionConfig.jetThrust * 1.35 * dt
                verticalVelocity = min(verticalVelocity, 18)
                onGround = false
                hoverTimer = 0.35
            } else if !onGround, input.reverse {
                // Ease down while holding S in the air.
                verticalVelocity -= 18 * dt
            }
        } else if !inLander, input.jumpHeld, jetFuel > 0, pos.y < ceiling {
            verticalVelocity += MissionConfig.jetThrust * dt
            verticalVelocity = min(verticalVelocity, 14)
            jetFuel = max(0, jetFuel - MissionConfig.jetDrain * dt)
            onGround = false
            hoverTimer = 0.2
        } else if onGround {
            jetFuel = min(MissionConfig.jetFuelMax, jetFuel + MissionConfig.jetRefill * dt)
        } else if !input.jumpHeld, jetFuel < MissionConfig.jetFuelMax {
            jetFuel = min(MissionConfig.jetFuelMax, jetFuel + MissionConfig.jetRefill * 0.15 * dt)
        }

        let gravity: Float
        if isFlyingPill {
            gravity = input.jumpHeld ? 4 : 12
        } else if flySoftLanding {
            gravity = 7
        } else {
            gravity = hoverTimer > 0 ? 10 : 26
        }
        if inLander {
            // No lander vehicle right now — treat like grounded if somehow set.
            pos.y = floorY
            verticalVelocity = 0
            onGround = true
            pilotedUnitIndex = nil
            flySoftLanding = false
        } else {
            verticalVelocity -= gravity * dt
            if flySoftLanding {
                // Parachute — gentle terminal velocity, no hard splat.
                verticalVelocity = max(verticalVelocity, -5.5)
            }
            pos.y += verticalVelocity * dt
            if pos.y > ceiling {
                pos.y = ceiling
                verticalVelocity = min(0, verticalVelocity)
            }
            if pos.y <= floorY {
                pos.y = floorY
                if !onGround, verticalVelocity < -4, !flySoftLanding {
                    shake = max(shake, 0.2)
                }
                verticalVelocity = 0
                onGround = true
                flySoftLanding = false
            } else {
                onGround = false
            }
        }

        var pitchTarget: Float = onGround ? sit.pitch : 0
        var rollTarget: Float = onGround ? sit.roll : 0
        fishShockVibrate = max(0, fishShockVibrate - dt)
        if fishShockVibrate > 0 {
            let amp = min(1, fishShockVibrate / 0.35) * 0.55
            pitchTarget += sin(missionClock * 62) * amp
            rollTarget += cos(missionClock * 71) * amp
            pos.x += sin(missionClock * 88) * amp * 0.35
            pos.z += cos(missionClock * 79) * amp * 0.35
            pos.y += abs(sin(missionClock * 95)) * amp * 0.22
        }
        bodyPitch = Math.lerp(bodyPitch, pitchTarget, min(1, dt * 10))
        bodyRoll = Math.lerp(bodyRoll, rollTarget, min(1, dt * 10))

        tank.simdPosition = pos
        let qYaw = simd_quatf(angle: yaw, axis: SIMD3(0, 1, 0))
        let qPitch = simd_quatf(angle: bodyPitch, axis: SIMD3(1, 0, 0))
        let qRoll = simd_quatf(angle: bodyRoll, axis: SIMD3(0, 0, 1))
        tank.simdOrientation = qYaw * qPitch * qRoll
        heading = yaw
        let hoverAlt = max(0, pos.y - sit.y)
        TankLoader.updateHoverShadow(on: tank, groundY: sit.y, altitude: hoverAlt)
        poseWheels()
        updateClobberRam(dt: dt)
        updateGiantStomp(dt: dt)
    }

    private func sitOnTerrain(
        at pos: SIMD3<Float>,
        forward: SIMD3<Float>,
        right: SIMD3<Float>
    ) -> (y: Float, pitch: Float, roll: Float) {
        func h(_ lx: Float, _ lz: Float) -> Float {
            let wx = pos.x + right.x * lx + forward.x * lz
            let wz = pos.z + right.z * lx + forward.z * lz
            return sampler.height(x: wx, z: wz)
        }
        let fl = h(-1.12, 1.28)
        let fr = h(1.12, 1.28)
        let rl = h(-1.12, -1.18)
        let rr = h(1.12, -1.18)
        let yF = (fl + fr) * 0.5
        let yB = (rl + rr) * 0.5
        let yL = (fl + rl) * 0.5
        let yR = (fr + rr) * 0.5
        let pitch = Math.clamp(atan2(yB - yF, 2.46), -0.42, 0.42)
        let roll = Math.clamp(atan2(yR - yL, 2.24), -0.38, 0.38)
        let y = (fl + fr + rl + rr) * 0.25
        return (y, pitch, roll)
    }

    /// Wheels stay locked to the hull; terrain conformity is hull pitch/roll only.
    private func poseWheels() {
        for rest in wheelRests {
            guard let w = tank.childNode(withName: rest.name, recursively: false) else { continue }
            w.isHidden = cameraMode == .cockpit
            w.position = SCNVector3(rest.x, 0.34, rest.z)
            w.eulerAngles = SCNVector3(0, 0, CGFloat.pi / 2)
        }
    }

    /// Parked next to the Banana Palace (no marked bay — just HQ proximity).
    private func isNearBananaHQ() -> Bool {
        guard let homeUnit = homeRecyclerUnit(), homeUnit.alive else { return false }
        let home = homeUnit.node.simdPosition
        let p = tank.simdPosition
        return length(SIMD2(p.x - home.x, p.z - home.z)) < MissionConfig.serviceRadius
    }

    private func serviceAtHome(dt: Float) {
        guard homeRecyclerUnit()?.alive == true else {
            wasNearBananaHQ = false
            return
        }
        let atHQ = isNearBananaHQ()
        if atHQ {
            if health < 100 {
                health = min(100, health + MissionConfig.serviceRate * dt)
            }
            // Arriving next to the palace restores the whole wing at once.
            if !wasNearBananaHQ {
                restoreAlliedUnitsAtHQ()
            }
        }
        wasNearBananaHQ = atHQ
    }

    /// Full health on the banana and every living friendly combat unit / palace.
    private func restoreAlliedUnitsAtHQ() {
        var restored = 0
        if health < 99.5 {
            restored += 1
        }
        health = 100
        for i in units.indices where units[i].alive && units[i].faction == .friendly {
            switch units[i].role {
            case .tank, .hover, .recycler:
                if units[i].health < units[i].maxHealth - 0.5 {
                    restored += 1
                }
                units[i].health = units[i].maxHealth
                if units[i].isTheBomb {
                    units[i].bombPower = 1
                }
            case .tower:
                break
            }
        }
        if restored == 0 {
            bannerOverlay = "AT HQ"
        } else if restored == 1 {
            bannerOverlay = "1 UNIT TO 100%"
        } else {
            bannerOverlay = "\(restored) UNITS TO 100%"
        }
        bannerTimer = 1.8
    }

    // MARK: - AI

    private func updateUnits(dt: Float) {
        refreshDriveFootprints()
        refreshMarauderSiegeCache()
        let player = playerFocusPosition
        // Snapshot count — recycler production may append mid-loop.
        let count = units.count
        for i in 0..<count {
            guard units.indices.contains(i), units[i].alive else { continue }
            if pilotedUnitIndex == i { continue }
            var u = units[i]
            u.fireCool = max(0, u.fireCool - dt)

            switch u.role {
            case .recycler:
                updateRecyclerTurret(&u, dt: dt, player: player)
                updateRecyclerProduction(&u, dt: dt)
            case .tower:
                updateTower(&u, dt: dt, player: player)
            case .tank, .hover:
                updateGarrisonTank(&u, dt: dt, index: i, player: player)
            }
            if units.indices.contains(i) {
                units[i] = u
            }
        }
        updateTheBombRams(dt: dt)
        updateBaseRaids(dt: dt)
        tickSitRep(player: player)
        tickPowerAuraBanners(player: player)
        refreshSimThreadHUDCaches()
    }

    /// HUD-facing scalars only — never call from the main-thread timer while walking `units`.
    private func refreshSimThreadHUDCaches() {
        if let u = homeRecyclerUnit(), u.alive, u.maxHealth > 0 {
            bananaHQHealthFrac = max(0, min(1, u.health / u.maxHealth))
        } else {
            bananaHQHealthFrac = 0
        }
        var allies = 0
        for u in units where u.alive && u.faction == .friendly
            && (u.role == .tank || u.role == .hover)
        {
            allies += 1
        }
        allyUnitCount = allies
    }

    private func homeRecyclerUnit() -> UnitState? {
        guard homeRecyclerIndex >= 0, units.indices.contains(homeRecyclerIndex) else { return nil }
        return units[homeRecyclerIndex]
    }

    /// Unlock sit-rep on proximity; publish snapshot for nearest unlocked pad in range.
    private func tickSitRep(player: SIMD3<Float>) {
        let focus = SIMD2(player.x, player.z)
        for pad in AssaultPad.campaignOrder {
            let alive = enemyRecyclerIndices.contains {
                units[$0].alive && units[$0].assaultPad == pad
            }
            guard alive else { continue }
            let d = length(focus - pad.xz)
            if d < MissionConfig.defenseRadius {
                sitRepUnlockedPads.insert(pad.rawValue)
            }
        }

        var best: (pad: AssaultPad, d: Float)?
        for pad in AssaultPad.campaignOrder {
            guard sitRepUnlockedPads.contains(pad.rawValue) else { continue }
            let alive = enemyRecyclerIndices.contains {
                units[$0].alive && units[$0].assaultPad == pad
            }
            guard alive else { continue }
            let d = length(focus - pad.xz)
            guard d < MissionConfig.defenseRadius else { continue }
            if best == nil || d < best!.d {
                best = (pad, d)
            }
        }
        if let best {
            sitRep = makeSitRep(for: best.pad)
        } else {
            sitRep = nil
        }
    }

    private func unlockSitRep(for pad: AssaultPad) {
        sitRepUnlockedPads.insert(pad.rawValue)
    }

    private func makeSitRep(for pad: AssaultPad) -> SitRep {
        let towers = units.enumerated().compactMap { idx, u -> (Int, Float)? in
            guard u.faction == .enemy,
                  u.role == .tower,
                  u.towerWeapon == .discoBall,
                  u.assaultPad == pad
            else { return nil }
            let frac = u.alive && u.maxHealth > 0 ? max(0, u.health / u.maxHealth) : 0
            return (idx, frac)
        }
        .sorted { $0.0 < $1.0 }
        let powerTowers: [(label: String, frac: Float)] = towers.enumerated().map { i, item in
            ("TOWER \(i + 1)", item.1)
        }
        // If some towers were never spawned yet, pad to expected count with empty bars.
        var rows = powerTowers
        while rows.count < pad.powerTowerCount {
            rows.append(("TOWER \(rows.count + 1)", 0))
        }
        let enemies = units.filter {
            $0.alive
                && $0.faction == .enemy
                && ($0.role == .tank || $0.role == .hover)
                && $0.assaultPad == pad
        }.count
        let recycler = units.first {
            $0.alive && $0.role == .recycler && $0.assaultPad == pad
        }
        let baseFrac: Float
        if let recycler, recycler.maxHealth > 0 {
            baseFrac = max(0, recycler.health / recycler.maxHealth)
        } else {
            baseFrac = 0
        }
        // Pads with no Power Towers are always "free"; otherwise protected while any stand.
        let isProtected = pad.powerTowerCount > 0 && powerTowerAlive(for: pad)
        return SitRep(
            shortName: pad.sitRepShortName,
            campaignIndex: pad.campaignIndex,
            color: pad.mothershipTheme.pipColor,
            powerTowers: rows,
            baseFrac: baseFrac,
            protected: isProtected,
            enemies: enemies
        )
    }

    /// True while any Power Tower for this pad is still standing.
    private func powerTowerAlive(for pad: AssaultPad) -> Bool {
        powerTowerCountAlive(for: pad) > 0
    }

    private func powerTowerCountAlive(for pad: AssaultPad) -> Int {
        units.filter {
            $0.alive
                && $0.faction == .enemy
                && $0.role == .tower
                && $0.towerWeapon == .discoBall
                && $0.assaultPad == pad
        }.count
    }

    /// 0…1 — living Power Towers over the pad's spawn count.
    private func powerShieldFrac(for pad: AssaultPad) -> Float {
        let total = pad.powerTowerCount
        guard total > 0 else { return 0 }
        return Float(powerTowerCountAlive(for: pad)) / Float(total)
    }

    /// Multiplier for gun / peel damage into an enemy recycler.
    private func recyclerPowerShieldTaken(for pad: AssaultPad) -> Float {
        let frac = powerShieldFrac(for: pad)
        if pad == .skySentinel {
            // Quartered field — four up means no damage.
            return 1 - frac
        }
        return 1 - MissionConfig.powerShieldAbsorb * frac
    }

    private func attachPowerShieldRing(to recycler: SCNNode, theme: MothershipTheme) {
        recycler.childNode(withName: "powerShieldRing", recursively: false)?.removeFromParentNode()
        let r = MissionConfig.powerShieldRingRadius
        let ring = SCNTorus(ringRadius: CGFloat(r), pipeRadius: 0.35)
        let mat = SCNMaterial()
        mat.lightingModel = .constant
        let glow = theme.primaryGlow
        mat.diffuse.contents = glow.withAlphaComponent(0.55)
        mat.emission.contents = glow
        mat.emission.intensity = 0.85
        mat.transparency = 0.35
        mat.writesToDepthBuffer = false
        ring.materials = [mat]
        let node = SCNNode(geometry: ring)
        node.name = "powerShieldRing"
        node.position = SCNVector3(0, 0.35, 0)
        node.eulerAngles.x = .pi / 2
        recycler.addChildNode(node)
    }

    private func refreshPowerShieldRing(for pad: AssaultPad) {
        guard let recycler = units.first(where: {
            $0.alive && $0.role == .recycler && $0.assaultPad == pad
        }) else { return }
        let powered = powerTowerAlive(for: pad)
        if let ring = recycler.node.childNode(withName: "powerShieldRing", recursively: false) {
            ring.isHidden = !powered
            ring.opacity = powered ? 1 : 0
        }
    }

    private func attachBrutalistForceField(to recycler: SCNNode) {
        recycler.childNode(withName: "brutalistForceField", recursively: false)?.removeFromParentNode()
        let root = SCNNode()
        root.name = "brutalistForceField"
        let radius = MissionConfig.brutalistForceFieldRadius
        let height = MissionConfig.brutalistForceFieldHeight
        let cyan = NSColor(calibratedRed: 0.45, green: 0.85, blue: 1.0, alpha: 1)
        for q in 0..<4 {
            let wedge = makeForceFieldWedge(quadrant: q, radius: radius, height: height, color: cyan)
            wedge.name = "forceFieldQuad_\(q)"
            root.addChildNode(wedge)
        }
        root.position = SCNVector3(0, height * 0.45, 0)
        recycler.addChildNode(root)
    }

    private func makeForceFieldWedge(
        quadrant: Int,
        radius: Float,
        height: Float,
        color: NSColor
    ) -> SCNNode {
        let root = SCNNode()
        let segments = 10
        let start = Float(quadrant) * (.pi / 2) - .pi / 4
        let span = Float.pi / 2
        for i in 0..<segments {
            let a0 = start + span * Float(i) / Float(segments)
            let a1 = start + span * Float(i + 1) / Float(segments)
            let mid = (a0 + a1) * 0.5
            let arc = (a1 - a0) * radius
            let panel = SCNBox(
                width: CGFloat(max(0.8, arc * 1.05)),
                height: CGFloat(height),
                length: 0.35,
                chamferRadius: 0
            )
            let mat = SCNMaterial()
            mat.lightingModel = .constant
            mat.diffuse.contents = color.withAlphaComponent(0.22)
            mat.emission.contents = color
            mat.emission.intensity = 0.7
            mat.transparency = 0.65
            mat.isDoubleSided = true
            mat.writesToDepthBuffer = false
            panel.materials = [mat]
            let n = SCNNode(geometry: panel)
            n.position = SCNVector3(sin(mid) * radius, 0, cos(mid) * radius)
            n.eulerAngles.y = CGFloat(mid)
            root.addChildNode(n)
        }
        return root
    }

    private func refreshBrutalistForceField() {
        guard let recycler = units.first(where: {
            $0.alive && $0.role == .recycler && $0.assaultPad == .skySentinel
        }) else { return }
        guard let root = recycler.node.childNode(withName: "brutalistForceField", recursively: false)
        else { return }
        var aliveQuads = Set<Int>()
        for u in units where u.alive
            && u.role == .tower
            && u.towerWeapon == .discoBall
            && u.assaultPad == .skySentinel
        {
            if let q = u.powerTowerQuadrant { aliveQuads.insert(q) }
        }
        for q in 0..<4 {
            let name = "forceFieldQuad_\(q)"
            root.childNode(withName: name, recursively: false)?.isHidden = !aliveQuads.contains(q)
        }
    }

    private func tickPowerAuraBanners(player: SIMD3<Float>) {
        for pad in AssaultPad.allCases where pad.powerTowerCount > 0 {
            guard powerTowerAlive(for: pad) else {
                powerAuraBannerPads.remove(pad.rawValue)
                continue
            }
            let d = length(SIMD2(player.x - pad.xz.x, player.z - pad.xz.y))
            guard d < MissionConfig.powerAuraBannerRadius else { continue }
            guard !powerAuraBannerPads.contains(pad.rawValue) else { continue }
            powerAuraBannerPads.insert(pad.rawValue)
            // Sit-rep covers PT status on first contact — skip the old one-shot banner.
            if sitRepUnlockedPads.contains(pad.rawValue) { continue }
            bannerOverlay = "POWER TOWER ONLINE"
            bannerTimer = 2.2
        }
    }

    /// Tank hull when piloting; spaceman when on foot / in a cave.
    private var playerFocusPosition: SIMD3<Float> {
        if controlMode != .tank, let s = spaceman {
            return s.simdPosition
        }
        return tank.simdPosition
    }

    /// True when a world prop is close enough that its node should move.
    private func propNearPlayer(_ xz: SIMD2<Float>) -> Bool {
        let p = playerFocusPosition
        let dx = xz.x - p.x
        let dz = xz.y - p.z
        let r = MissionConfig.powerSaverActiveRadius
        return dx * dx + dz * dz <= r * r
    }

    private func updateRecyclerProduction(_ u: inout UnitState, dt: Float) {
        guard u.faction == .enemy, let pad = u.assaultPad else { return }
        u.spawnCool = max(0, u.spawnCool - dt)
        guard u.spawnCool <= 0 else { return }

        // Finite reserve — once spent, this pad never tops up again.
        guard u.spawnReserve > 0 else {
            u.spawnCool = 4
            return
        }

        let player = tank.simdPosition
        let distPlayer = length(SIMD2(player.x - pad.xz.x, player.z - pad.xz.y))
        let padAlerted = units.contains {
            $0.alive && $0.faction == .enemy && $0.alerted && length($0.homeXZ - pad.xz) < 1.5
        }
        let hot = distPlayer < MissionConfig.reinforceThreatRadius || padAlerted || u.alerted
        guard hot else {
            u.spawnCool = 1.5
            return
        }

        let live = units.filter {
            $0.alive && $0.faction == .enemy
                && ($0.role == .tank || $0.role == .hover)
                && length($0.homeXZ - pad.xz) < 1.5
        }.count
        guard live < pad.liveCap else {
            u.spawnCool = 2.5
            return
        }

        let ang = debrisRng.nextFloat(in: 0 ... (.pi * 2))
        let spot = SIMD2(pad.xz.x + cos(ang) * 26, pad.xz.y + sin(ang) * 22)
        let kinds = pad.garrisonKinds
        let kind = kinds[Int(debrisRng.nextFloat(in: 0 ... Float(kinds.count) - 0.001))]
        let before = units.count
        spawnTank(
            kind: kind,
            faction: .enemy,
            at: spot,
            home: pad.xz,
            scale: pad.unitScale,
            menace: pad.menace
        )
        if units.count > before {
            units[units.count - 1].alerted = true
            u.spawnReserve -= 1
            hostilesAlive += 1
            // hostilesTotal already included reserve at mission start
        }
        u.spawnCool = pad.spawnInterval
    }

    private func updateRecyclerTurret(_ u: inout UnitState, dt: Float, player: SIMD3<Float>) {
        u.resolveRig()
        let turret = u.turretNode
        let aimNode = turret ?? u.node
        aimTurretYaw(
            node: aimNode,
            heading: &u.heading,
            toward: player,
            turnRate: 1.6,
            dt: dt
        )

        // Only enemy recycler shoots the player.
        guard u.faction == .enemy else { return }
        tickTurretHeat(&u, dt: dt)
        u.lobCool = max(0, u.lobCool - dt)

        let origin = aimNode.simdWorldPosition
        let to = player - origin
        let dist = length(SIMD2(to.x, to.z))
        let desired = atan2(to.x, to.z)
        let menace = u.assaultPad?.menace ?? 0

        func recyclerMuzzle(elevated: Float) -> SIMD3<Float> {
            if let gun = u.towerGun {
                return gun.simdWorldPosition + SIMD3(0, elevated * 0.15, 0)
            }
            // Roof of the foundry / pad base — works even if the Meshy hull has no turret gun.
            let (minB, maxB) = u.node.boundingBox
            let topLocal = SIMD3(
                Float(minB.x + maxB.x) * 0.5,
                Float(maxB.y),
                Float(minB.z + maxB.z) * 0.5
            )
            let top = u.node.simdConvertPosition(topLocal, to: nil)
            let dir = length_squared(SIMD2(to.x, to.z)) > 0.01
                ? normalize(SIMD3(to.x, 0, to.z))
                : Math.forwardXZ(yaw: u.heading)
            return top + SIMD3(0, elevated, 0) + dir * 2.2
        }

        // Brutalist City mothership — lob fireballs that burn the ground.
        if u.assaultPad == .skySentinel {
            let fireInterval = MissionConfig.fireballCooldown - Float(menace) * 0.08
            let heatPer = MissionConfig.fireballHeatPerShot
            if !u.overheated,
               dist > MissionConfig.fireballFireMin,
               dist < MissionConfig.fireballFireMax,
               abs(Math.wrapAngle(desired - u.heading)) < 0.7,
               u.fireCool <= 0
            {
                u.fireCool = max(1.4, fireInterval)
                registerTurretShot(&u, heatPerShot: heatPer)
                let muzzle = recyclerMuzzle(elevated: 2.5)
                let aim = player + SIMD3(0, 0.2, 0)
                spawnFireball(origin: muzzle + SIMD3(0, 1.2, 0), target: aim)
            }
            if let turret {
                applyTurretHeatLook(to: turret, overheated: u.overheated, heat: u.heat)
            }
            return
        }

        // Citadel of Forbidden pads — direct jam balls + arcing jam lobs.
        let fireInterval = max(
            0.85,
            MissionConfig.recyclerJamFireInterval - Float(menace) * 0.12
        )
        let heatPer = MissionConfig.recyclerJamHeatPerShot
        let facingOK = abs(Math.wrapAngle(desired - u.heading)) < 0.85
        if !u.overheated,
           dist > MissionConfig.recyclerJamFireMin,
           dist < MissionConfig.recyclerFireMax + Float(menace) * 12,
           facingOK,
           u.fireCool <= 0
        {
            u.fireCool = fireInterval
            registerTurretShot(&u, heatPerShot: heatPer)
            let muzzle = recyclerMuzzle(elevated: 1.2)
            let dir = normalize(player + SIMD3(0, 0.7, 0) - muzzle)
            spawnJamBall(
                origin: muzzle + dir * 0.4,
                dir: dir,
                fromPlayer: false,
                speed: MissionConfig.jamBallSpeed + Float(menace) * 2
            )
        }

        let lobInterval = max(
            2.2,
            MissionConfig.recyclerJamLobInterval - Float(menace) * 0.2
        )
        if !u.overheated,
           dist > MissionConfig.recyclerJamLobMin,
           dist < MissionConfig.recyclerJamLobMax + Float(menace) * 10,
           facingOK,
           u.lobCool <= 0
        {
            u.lobCool = lobInterval
            registerTurretShot(&u, heatPerShot: heatPer * 0.65)
            let muzzle = recyclerMuzzle(elevated: 2.8)
            spawnJamLob(
                origin: muzzle,
                target: player + SIMD3(0, 0.35, 0),
                fromPlayer: false
            )
        }

        if let turret {
            applyTurretHeatLook(to: turret, overheated: u.overheated, heat: u.heat)
        }
    }

    private func updateTower(_ u: inout UnitState, dt: Float, player: SIMD3<Float>) {
        // Only the brutalist Sky Sentinel gun towers roam — never the mothership or Power Towers.
        if u.faction == .enemy, u.isWalker, u.towerWeapon == .pinkGlob {
            updateMobileTowerMotion(&u, dt: dt, player: player)
        }

        let pos = u.node.simdPosition
        let to = player - pos
        let dist = length(SIMD2(to.x, to.z))
        let desired = atan2(to.x, to.z)

        u.resolveRig()
        // Prefer the yaw pivot; fall back to the whole tower so it always tracks.
        if let head = u.towerHead {
            aimTurretYaw(
                node: head,
                heading: &u.heading,
                toward: player,
                turnRate: 2.4,
                dt: dt
            )
        } else {
            aimTurretYaw(
                node: u.node,
                heading: &u.heading,
                toward: player,
                turnRate: 2.4,
                dt: dt
            )
        }

        guard u.faction == .enemy else { return }
        tickTurretHeat(&u, dt: dt)
        let pad = u.assaultPad
        let fireMax = pad?.towerFireMax ?? MissionConfig.towerFireMax
        let auraFrac = pad.map { powerShieldFrac(for: $0) } ?? 0
        let aura = auraFrac > 0.001
        var fireInterval = pad?.towerFireInterval ?? 1.6
        var heatPer = pad?.towerHeatPerShot ?? 0.3
        switch u.towerWeapon {
        case .discoBall:
            // Steady beacon tempo — ignore pad spray rates (Sky Sentinel was 0.22s).
            fireInterval = MissionConfig.discoTowerFireInterval
            heatPer = max(0.22, heatPer)
        case .pinkGlob where aura:
            if pad == .skySentinel {
                // Brutalist Compound — overcharge scales with living quarters.
                fireInterval *= 1 - (1 - MissionConfig.sentinelPowerAuraFireMult) * auraFrac
                heatPer *= 1 - (1 - MissionConfig.sentinelPowerAuraHeatMult) * auraFrac
            } else {
                fireInterval *= MissionConfig.powerAuraTowerFireMult
                heatPer *= MissionConfig.powerAuraTowerHeatMult
            }
        default:
            break
        }
        let minFireDist: Float = u.isWalker ? 10 : 18
        let aimSlack: Float = u.isWalker ? 0.85 : 0.5
        if !u.overheated,
           dist > minFireDist,
           dist < fireMax,
           abs(Math.wrapAngle(desired - u.heading)) < aimSlack,
           u.fireCool <= 0
        {
            u.fireCool = fireInterval
            registerTurretShot(&u, heatPerShot: heatPer)
            let muzzle: SIMD3<Float>
            if let gun = u.towerGun {
                muzzle = gun.simdWorldPosition
            } else {
                let fwd = Math.forwardXZ(yaw: u.heading)
                let muzzleH: Float = u.towerWeapon == .discoBall ? 6.5 : 2.65
                muzzle = pos + SIMD3(0, muzzleH, 0) + fwd * 1.2
            }

            switch u.towerWeapon {
            case .pinkGlob:
                // Level shot — parallel to ground at muzzle height so globs can reach the tank.
                let aim = SIMD3(player.x, muzzle.y, player.z)
                var dir = aim - muzzle
                if length_squared(dir) < 0.001 {
                    dir = Math.forwardXZ(yaw: u.heading)
                } else {
                    dir = normalize(dir)
                }
                var shotSpeed = MissionConfig.pinkGlobSpeed + Float(pad?.menace ?? 0) * 3
                var shotDamage = MissionConfig.pinkGlobDamage
                if pad == .skySentinel, aura {
                    shotSpeed += MissionConfig.sentinelPowerAuraSpeedBonus * auraFrac
                    shotDamage *= 1 + (MissionConfig.sentinelPowerAuraDamageMult - 1) * auraFrac
                } else if aura {
                    shotDamage *= MissionConfig.powerAuraTowerDamageMult
                }
                spawnPinkGlob(
                    origin: muzzle + dir * 0.25,
                    dir: dir,
                    speed: shotSpeed,
                    life: 3.6,
                    fromPlayer: false,
                    damage: shotDamage
                )
            case .discoBall:
                // Tall beacon fires a disco volley down onto the player.
                let aim = player + SIMD3(0, 0.7, 0)
                var baseDir = aim - muzzle
                if length_squared(baseDir) < 0.001 {
                    baseDir = Math.forwardXZ(yaw: u.heading) + SIMD3(0, -0.35, 0)
                    baseDir = normalize(baseDir)
                } else {
                    baseDir = normalize(baseDir)
                }
                let shotSpeed = MissionConfig.discoBallSpeed + Float(pad?.menace ?? 0) * 3
                let count = max(1, MissionConfig.discoBallVolleyCount)
                let spread = MissionConfig.discoBallVolleySpread
                for vi in 0..<count {
                    let t = count == 1 ? 0 : (Float(vi) / Float(count - 1) - 0.5)
                    let yawOff = t * spread
                    let c = cos(yawOff)
                    let s = sin(yawOff)
                    var dir = SIMD3(
                        baseDir.x * c - baseDir.z * s,
                        baseDir.y,
                        baseDir.x * s + baseDir.z * c
                    )
                    dir = normalize(dir)
                    spawnDiscoBall(
                        origin: muzzle + dir * (0.3 + Float(vi) * 0.08),
                        dir: dir,
                        speed: shotSpeed,
                        life: 3.8,
                        fromPlayer: false
                    )
                }
            }
        }
        if let head = u.towerHead {
            applyTurretHeatLook(to: head, overheated: u.overheated, heat: u.heat)
            // Power Tower down — slight dim on Sonic Muskets / sentinel turrets, not a recolor.
            if u.towerWeapon == .pinkGlob {
                applyPadWeaponPowerLook(to: head, powered: aura)
            }
        }
    }

    /// Sky Sentinel gun towers — hold a wide perimeter; once close, slowly stalk the tank.
    private func updateMobileTowerMotion(_ u: inout UnitState, dt: Float, player: SIMD3<Float>) {
        var pos = u.node.simdPosition
        let home = u.homeXZ
        let slot = home + SIMD2(cos(u.hoverPhase), sin(u.hoverPhase)) * MissionConfig.sentinelTowerRingRadius
        let toPlayer = SIMD2(player.x - pos.x, player.z - pos.z)
        let distPlayer = length(toPlayer)
        let distHomeToPlayer = length(SIMD2(player.x - home.x, player.z - home.y))

        // Stay planted until the player enters engage range — no idle patrol.
        let engaged = distHomeToPlayer < MissionConfig.sentinelTowerEngageRadius
            || distPlayer < MissionConfig.sentinelTowerEngageRadius
        u.alerted = engaged

        let targetXZ: SIMD2<Float>
        if engaged {
            // Crawl toward the tank and keep following; soft standoff, leash from pad.
            var approach = SIMD2(player.x, player.z)
            let standoff = MissionConfig.sentinelTowerStandoff
            if length_squared(toPlayer) > 0.001 {
                approach -= normalize(toPlayer) * standoff
            }
            var fromHome = approach - home
            let leash = MissionConfig.sentinelTowerLeash
            if length(fromHome) > leash {
                fromHome = normalize(fromHome) * leash
                approach = home + fromHome
            }
            targetXZ = approach
        } else {
            targetXZ = slot
        }

        let toTarget = targetXZ - SIMD2(pos.x, pos.z)
        let dist = length(toTarget)
        if dist > 0.8 {
            let dir = toTarget / dist
            let speed = MissionConfig.sentinelTowerMoveSpeed
            let step = min(dist, speed * dt)
            pos.x += dir.x * step
            pos.z += dir.y * step
            u.moveVel = dir * speed
        } else {
            u.moveVel = .zero
        }

        pos.y = sampler.height(x: pos.x, z: pos.z)
        u.node.simdPosition = pos
    }

    /// Smooth yaw so the barrel (+Z) tracks the player on the XZ plane.
    private func aimTurretYaw(
        node: SCNNode,
        heading: inout Float,
        toward target: SIMD3<Float>,
        turnRate: Float,
        dt: Float
    ) {
        let origin = node.simdWorldPosition
        let desired = atan2(target.x - origin.x, target.z - origin.z)
        var dh = Math.wrapAngle(desired - heading)
        let turn = turnRate * dt
        if dh > turn { dh = turn }
        if dh < -turn { dh = -turn }
        heading = Math.wrapAngle(heading + dh)
        // Full vector write — assigning only .y can leave stale pitch/roll on imported meshes.
        node.eulerAngles = SCNVector3(0, CGFloat(heading), 0)
    }

    private func tickTurretHeat(_ u: inout UnitState, dt: Float) {
        if u.overheated {
            u.heat = max(0, u.heat - MissionConfig.towerHeatCoolRate * dt)
            if u.heat <= 0.02 {
                u.heat = 0
                u.overheated = false
            }
            return
        }
        u.heat = max(0, u.heat - MissionConfig.towerHeatIdleDrain * dt)
    }

    private func registerTurretShot(_ u: inout UnitState, heatPerShot: Float) {
        u.heat = min(1, u.heat + heatPerShot)
        if u.heat >= 0.98 {
            u.heat = 1
            u.overheated = true
        }
    }

    private func applyTurretHeatLook(to node: SCNNode, overheated: Bool, heat: Float) {
        // Soft heat cue only — never paint the whole gun black / solid red.
        let hot = overheated || heat > 0.55
        let t: CGFloat = overheated ? 1 : (hot ? CGFloat((heat - 0.55) / 0.45) : 0)
        let warmth = NSColor(
            calibratedRed: 1,
            green: 0.62 - 0.2 * t,
            blue: 0.28,
            alpha: 1
        ).blended(withFraction: 0.82, of: .white) ?? .white
        node.enumerateHierarchy { child, _ in
            guard let mats = child.geometry?.materials else { return }
            for mat in mats {
                if hot {
                    mat.multiply.contents = warmth
                } else if let rgb = rgbComponents(of: mat.multiply.contents as? NSColor),
                          rgb.r > rgb.b + 0.05
                {
                    // Clear a lingering heat tint.
                    mat.multiply.contents = nil
                }
            }
        }
    }

    /// Subtle powered-down cue for pad guns after their Power Tower falls.
    private func applyPadWeaponPowerLook(to node: SCNNode, powered: Bool) {
        let dim = NSColor(calibratedWhite: 0.88, alpha: 1)
        node.enumerateHierarchy { child, _ in
            guard let mats = child.geometry?.materials else { return }
            for mat in mats {
                if powered {
                    // Clear the soft power-down dim (leave heat multiply alone if present).
                    if let rgb = rgbComponents(of: mat.multiply.contents as? NSColor),
                       abs(rgb.r - rgb.g) < 0.02,
                       abs(rgb.g - rgb.b) < 0.02,
                       rgb.r > 0.8, rgb.r < 0.95
                    {
                        mat.multiply.contents = nil
                    }
                } else if mat.multiply.contents == nil {
                    mat.multiply.contents = dim
                    if mat.emission.intensity > 0.08 {
                        mat.emission.intensity = 0.08
                    }
                }
            }
        }
    }

    /// Safe RGB read — grayscale `calibratedWhite` colors throw on `.redComponent`.
    private func rgbComponents(of color: NSColor?) -> (r: CGFloat, g: CGFloat, b: CGFloat)? {
        guard let color else { return nil }
        guard let rgb = color.usingColorSpace(.deviceRGB) ?? color.usingColorSpace(.genericRGB) else {
            return nil
        }
        return (rgb.redComponent, rgb.greenComponent, rgb.blueComponent)
    }

    private func updateGarrisonTank(_ u: inout UnitState, dt: Float, index: Int, player: SIMD3<Float>) {
        let home = SIMD3(u.homeXZ.x, 0, u.homeXZ.y)
        let pos = u.node.simdPosition
        let toPlayer = player - pos
        let distPlayer = length(SIMD2(toPlayer.x, toPlayer.z))
        let toHome = home - pos
        let distHome = length(SIMD2(toHome.x, toHome.z))
        let distPlayerToHome = length(SIMD2(player.x - home.x, player.z - home.z))
        let allied = u.faction == .friendly
        let zombie = allied && u.isZombie
        let berryEscort = allied && u.isStrawberryEscort
        let raspberryBrigade = allied && u.isRaspberryBrigade
        let scrapLemon = allied && u.isScrapLemon
        let bagBros = allied && (u.isBagBros || u.fruit == .bagBros)
        let scrapMothership = allied && (u.isScrapMothership || u.fruit == .mothership)
        let theBomb = allied && (u.isTheBomb || u.fruit == .theBomb)
        // Bag Bros stay at the palace — not a field pack escort.
        let packEscort = berryEscort || raspberryBrigade || scrapLemon
            || scrapMothership || theBomb
        // Field scrap craft: towers→base priority. Bag Bros defend HQ instead.
        let scrapCraft = theBomb || scrapMothership
        // Bag Bros are palace furniture — never wing, never regroup, never escort.
        let obeysWing = allied && !scrapCraft && !bagBros
        let regrouping = allied && wingOrder == .regroup && !bagBros && !scrapCraft
        // Pad peels are dead — only marauders may raid the Banana Palace.
        // Loners wander until they stumble into HQ; then they shoot and others slowly glom.
        let marauder = !allied && u.fruit == .marauder
        let raiding = marauder && u.isRaiding
        let combatRole = enemyCombatRole(for: u.fruit)

        // Pack escorts + non-durian zombies bodyguard the banana; home allies keep pad logic.
        // Zombied durians keep their own hunt home so they can fight without clinging.
        // Bag Bros lock to the palace. Marauders roam, stumble, then commit.
        if bagBros {
            u.homeXZ = BaseBuilder.homeXZ
        } else if marauder {
            updateMarauderWanderOrSiege(&u, pos: pos, player: player)
        } else if packEscort || (zombie && u.fruit != .durian) {
            u.homeXZ = SIMD2(player.x, player.z)
        }

        var shootAt = player
        var threatDist = distPlayer
        var hasHostile = false
        var scrapGoal: SIMD3<Float>?
        if marauder {
            if u.isRaiding {
                // Dumb: easy to pull off the palace; otherwise spray the HQ.
                if distPlayer < MissionConfig.marauderDistractRadius {
                    shootAt = player
                    threatDist = distPlayer
                    hasHostile = true
                    u.alerted = true
                } else if let recUnit = homeRecyclerUnit(), recUnit.alive {
                    let rec = recUnit.node.simdPosition
                    shootAt = rec + SIMD3(0, 2, 0)
                    threatDist = length(SIMD2(rec.x - pos.x, rec.z - pos.z))
                    hasHostile = true
                    u.alerted = true
                } else {
                    shootAt = player
                    hasHostile = true
                    u.alerted = true
                }
            } else if distPlayer < MissionConfig.marauderDistractRadius * 0.55 {
                // Bumped into the banana while wandering — half-hearted spray, keep roaming.
                shootAt = player
                threatDist = distPlayer
                hasHostile = true
                u.alerted = true
            }
        } else if regrouping {
            // Drop the current fight and close on the banana.
        } else if bagBros {
            if let threat = nearestHomeDefenseTarget(near: pos) {
                shootAt = threat
                threatDist = length(SIMD2(threat.x - pos.x, threat.z - pos.z))
                u.alerted = true
                hasHostile = true
            }
        } else if scrapCraft {
            // Mothership / THE BOMB — towers first, then the base.
            if let threat = nearestScrapCraftTarget(near: pos, player: player) {
                shootAt = threat
                threatDist = length(SIMD2(threat.x - pos.x, threat.z - pos.z))
                u.alerted = true
                hasHostile = true
            }
        } else if obeysWing {
            if wingOrder == .scavenge, let scrap = nearestScrap(near: pos, radius: worldSize * 2) {
                scrapGoal = scrap.pos
                let dScrap = length(SIMD2(scrap.pos.x - pos.x, scrap.pos.z - pos.z))
                if dScrap < MissionConfig.scrapPickupRadius + 1.5 {
                    collectScrap(at: scrap.index)
                    scrapGoal = nearestScrap(near: pos, radius: worldSize * 2)?.pos
                }
            }
            // No scrap pile, or an attack order with nothing of that class left:
            // stay in the fight instead of idling on the banana.
            // Scavenge keeps the order even with an empty field — don't fall back into combat.
            if scrapGoal == nil, wingOrder != .scavenge {
                let selfR: Float = (zombie && u.fruit == .durian)
                    ? MissionConfig.durianZombieHuntRadius
                    : (zombie ? 95 : ((berryEscort || raspberryBrigade) ? 160 : 120))
                let playerR: Float = (berryEscort || raspberryBrigade || zombie) ? 140 : 0
                if let threat = nearestWingThreat(near: pos, player: player, selfR: selfR, playerR: playerR) {
                    shootAt = threat
                    threatDist = length(SIMD2(threat.x - pos.x, threat.z - pos.z))
                    u.alerted = true
                    hasHostile = true
                }
            }
        } else if distPlayer < MissionConfig.defenseRadius || distPlayerToHome < MissionConfig.defenseRadius {
            u.alerted = true
        }

        let powerAura = u.assaultPad.map { powerTowerAlive(for: $0) } ?? false
        let leash: Float = u.alerted
            ? MissionConfig.chaseLeash + Float(u.assaultPad?.menace ?? 0) * 20
                + (powerAura ? MissionConfig.powerAuraFruitLeashBonus : 0)
            : MissionConfig.defenseRadius + Float(u.assaultPad?.menace ?? 0) * 12
        let engaged: Bool
        if regrouping {
            engaged = false
        } else if raiding {
            engaged = hasHostile
        } else if bagBros {
            engaged = hasHostile
        } else if obeysWing, wingOrder == .scavenge, scrapGoal != nil {
            engaged = false
        } else if zombie, u.fruit == .durian {
            engaged = hasHostile
        } else if zombie {
            engaged = hasHostile && distPlayer < 42
        } else if packEscort {
            engaged = hasHostile
        } else if allied {
            engaged = hasHostile
        } else {
            let pressLeash = combatRole == .press ? leash + 35 : leash
            engaged = distPlayer < pressLeash
                && distHome < pressLeash + 25
                && distPlayerToHome < pressLeash + 40
        }

        // Player wrapped around the pad — reform the line toward them.
        let homeToPlayerXZ = SIMD2(player.x - home.x, player.z - home.z)
        let homeToUnitXZ = SIMD2(pos.x - home.x, pos.z - home.z)
        let homeToPlayerLen = length(homeToPlayerXZ)
        let homeToUnitLen = length(homeToUnitXZ)
        let onBackArc = !allied && !raiding && u.alerted && u.fruit != .durian
            && homeToPlayerLen > 8 && homeToUnitLen > 8
            && simd_dot(homeToPlayerXZ / homeToPlayerLen, homeToUnitXZ / homeToUnitLen) < 0.2

        // Only committed marauders dump shots into the Banana Palace.
        // Wanderers and pad garrison must not siege HQ.
        if !allied, raiding,
           isWrecked || distPlayer > MissionConfig.fireMax
        {
            if let recUnit = homeRecyclerUnit(), recUnit.alive {
                let rec = recUnit.node.simdPosition
                let dRec = length(SIMD2(rec.x - pos.x, rec.z - pos.z))
                if dRec < 110 {
                    shootAt = rec + SIMD3(0, 2, 0)
                    threatDist = dRec
                }
            }
        }

        let aimTarget: SIMD3<Float>
        if regrouping {
            aimTarget = distPlayer > 12 ? player : (pos + SIMD3(toPlayer.z, 0, -toPlayer.x))
        } else if bagBros {
            let palace = BaseBuilder.homeXZ
            if engaged {
                aimTarget = shootAt
            } else {
                let dPalace = length(SIMD2(pos.x - palace.x, pos.z - palace.y))
                if dPalace > 10 {
                    aimTarget = SIMD3(palace.x, 0, palace.y)
                } else {
                    aimTarget = pos + SIMD3(pos.x - palace.x, 0, pos.z - palace.y)
                }
            }
        } else if obeysWing, wingOrder == .scavenge, let scrapGoal {
            aimTarget = scrapGoal
        } else if zombie || packEscort {
            // Face hostiles when shooting; otherwise face travel toward the banana.
            if engaged {
                aimTarget = shootAt
            } else if theBomb || distPlayer > 14 {
                aimTarget = player
            } else {
                // Orbit: look tangentially around the player.
                aimTarget = pos + SIMD3(toPlayer.z, 0, -toPlayer.x)
            }
        } else if engaged {
            aimTarget = shootAt
        } else if allied {
            aimTarget = distPlayer > 18 ? player : (pos + SIMD3(toPlayer.z, 0, -toPlayer.x))
        } else if u.alerted {
            aimTarget = shootAt
        } else if distHome > 12 {
            aimTarget = home
        } else {
            aimTarget = pos + SIMD3(pos.x - home.x, 0, pos.z - home.z)
        }

        let desired = atan2(aimTarget.x - pos.x, aimTarget.z - pos.z)
        var next = pos
        let isOrange = u.fruit == .orange
        let isMelon = u.fruit == .watermelon
        let isDurian = u.fruit == .durian
        let isMarauder = u.fruit == .marauder
        let turnRate = MissionConfig.enemyTurnRate
            * (u.alerted || allied ? 1.25 : 0.9)
            * (isOrange ? MissionConfig.orangeTurnMult : 1)
            * (isMelon || isDurian ? 0.7 : 1)
            * (isMarauder ? 0.55 : 1)
            * (theBomb ? 2.6 : 1)
            * (regrouping ? 2.4 : 1)
            * (onBackArc ? 1.55 : 1)
            * (!isMarauder && (raiding || combatRole == .press) ? 1.15 : 1)

        let hovers = u.role == .hover || u.fruit == .apple
        var cruise: Float
        if hovers {
            cruise = MissionConfig.hoverCruiseSpeed
        } else if isOrange {
            cruise = MissionConfig.orangeCruiseSpeed
        } else if isMelon {
            cruise = MissionConfig.melonCruiseSpeed
        } else if isDurian {
            cruise = MissionConfig.durianCruiseSpeed
        } else if u.isSuper {
            cruise = MissionConfig.heavyCruiseSpeed
        } else {
            cruise = MissionConfig.cruiseSpeed
        }
        if marauder {
            cruise *= u.isRaiding
                ? MissionConfig.marauderCruiseMult
                : MissionConfig.marauderRoamCruiseMult
        }
        if scrapMothership {
            let gap = max(0, distPlayer - 18)
            cruise = max(MissionConfig.mothershipCruiseSpeed, playerDriveSpeed + min(14, gap * 0.45))
        } else if theBomb {
            let gap = max(0, distPlayer - 16)
            cruise = max(MissionConfig.mothershipCruiseSpeed, playerDriveSpeed + min(12, gap * 0.4))
        } else if allied, !bagBros {
            let gap = max(0, distPlayer - 14)
            cruise = max(cruise, playerDriveSpeed + min(10, gap * 0.5))
        } else if raiding || (!allied && combatRole == .press) {
            cruise *= 1.12
        }
        if regrouping {
            cruise = max(cruise, playerDriveSpeed + 28)
        }

        var delta = Math.wrapAngle(desired - u.heading)
        let turn = turnRate * dt
        if delta > turn { delta = turn }
        if delta < -turn { delta = -turn }
        u.heading = Math.wrapAngle(u.heading + delta)

        let hull = Math.forwardXZ(yaw: u.heading)
        let right = SIMD3(hull.z, 0, -hull.x)
        var wish = SIMD3<Float>.zero
        // Raiders close on the palace (or whoever they're shooting), not the banana's range.
        let rangeRef = (allied || raiding) ? threatDist : distPlayer

        if regrouping {
            let rally: Float = 11
            if distPlayer > rally {
                let toP = SIMD3(player.x - pos.x, 0, player.z - pos.z)
                let pLen = length(toP)
                if pLen > 0.01 {
                    wish += (toP / pLen) * cruise
                }
            }
        } else if obeysWing, wingOrder == .scavenge {
            if let scrapGoal {
                let toS = SIMD3(scrapGoal.x - pos.x, 0, scrapGoal.z - pos.z)
                let sLen = length(toS)
                if sLen > 0.01 {
                    wish += (toS / sLen) * cruise
                }
            } else if distPlayer > 18 {
                let toP = normalize(SIMD3(player.x - pos.x, 0, player.z - pos.z))
                wish += toP * cruise * 0.9
            }
        } else if zombie, isDurian {
            // Hunt on their own — push toward hostiles, only soft-return if far from the banana.
            if engaged {
                let toT = SIMD3(shootAt.x - pos.x, 0, shootAt.z - pos.z)
                let tLen = length(toT)
                if tLen > 0.01 {
                    let toTN = toT / tLen
                    let mortarStandoff: Float = 28
                    if threatDist > mortarStandoff + 8 {
                        wish += toTN * cruise
                    } else if threatDist < mortarStandoff - 6 {
                        wish -= toTN * cruise * 0.55
                    } else {
                        u.hoverPhase += dt
                        let tangent = SIMD3(toTN.z, 0, -toTN.x)
                        wish += tangent * cruise * 0.4 * sin(u.hoverPhase * 0.9)
                    }
                }
            }
            if distPlayer > MissionConfig.durianZombieLeash {
                let toPFlat = SIMD3(player.x - pos.x, 0, player.z - pos.z)
                let toPLen = length(toPFlat)
                if toPLen > 0.01 {
                    wish += (toPFlat / toPLen) * cruise * 0.85
                }
            }
        } else if zombie {
            // Hard leash on the banana tank — close when far, orbit when near.
            let sentryMin: Float = 10
            let sentryMax: Float = 22
            let toPFlat = SIMD3(player.x - pos.x, 0, player.z - pos.z)
            let toPLen = length(toPFlat)
            if toPLen > 0.01 {
                let toPN = toPFlat / toPLen
                let tangent = SIMD3(toPN.z, 0, -toPN.x)
                if distPlayer > sentryMax {
                    wish += toPN * cruise * 1.4
                } else if distPlayer < sentryMin {
                    wish -= toPN * cruise * 0.9
                } else {
                    u.hoverPhase += dt
                    // Slot index from unit index so multiple zombies fan out.
                    let slot = Float(index % 3)
                    let orbit = sin(u.hoverPhase * 1.1 + slot * 2.1)
                    wish += tangent * cruise * 0.55 * orbit
                    wish += toPN * cruise * 0.08
                }
            }
            // While leashed, still nudge toward a nearby hostile without breaking formation.
            if engaged, threatDist > 35, distPlayer < 28 {
                let toT = SIMD3(shootAt.x - pos.x, 0, shootAt.z - pos.z)
                let tLen = length(toT)
                if tLen > 0.01 {
                    wish += (toT / tLen) * cruise * 0.35
                }
            }
        } else if isDurian, !allied {
            // Perimeter guardians — hold a wide ring around the mothership; never chase.
            let ring = MissionConfig.durianHoldRadius
            let slack: Float = 12
            let toHomeFlat = SIMD3(home.x - pos.x, 0, home.z - pos.z)
            let homeLen = length(toHomeFlat)
            let homeDir = homeLen > 0.01 ? toHomeFlat / homeLen : hull
            if distHome > ring + slack {
                wish += homeDir * cruise * 0.75
            } else if distHome < ring - slack {
                wish -= homeDir * cruise * 0.55
            } else {
                u.hoverPhase += dt
                wish += right * cruise * 0.2 * sin(u.hoverPhase * 0.5)
            }
        } else if bagBros {
            // Palace garrison — lock to the palace ring. Ignore the banana / wing entirely.
            u.hoverPhase += dt
            let palace = BaseBuilder.homeXZ
            let ring = MissionConfig.bagBrosPatrolRadius
            let slack = MissionConfig.bagBrosPatrolSlack
            let toPalaceFlat = SIMD3(palace.x - pos.x, 0, palace.y - pos.z)
            let palaceLen = length(toPalaceFlat)
            let palaceDir = palaceLen > 0.01 ? toPalaceFlat / palaceLen : hull
            if palaceLen > ring + slack {
                wish = palaceDir * cruise * 1.35
            } else if palaceLen < ring - slack {
                wish = -palaceDir * cruise * 0.7
            } else {
                let tangent = SIMD3(palaceDir.z, 0, -palaceDir.x)
                let slot = Float(index % 4)
                wish = tangent * cruise * 0.55 * sin(u.hoverPhase * 0.7 + slot)
            }
        } else if theBomb || scrapMothership {
            // Same loose slide as the mothership. THE BOMB flies lower and cuts through targets.
            u.hoverPhase += dt
            let toPFlat = SIMD3(player.x - pos.x, 0, player.z - pos.z)
            let toPLen = length(toPFlat)
            let toPN = toPLen > 0.01 ? toPFlat / toPLen : hull
            let tangent = SIMD3(toPN.z, 0, -toPN.x)
            let orbit = sin(u.hoverPhase * 1.7)
            let juke = cos(u.hoverPhase * 0.85)
            let far: Float = theBomb ? 36 : 46
            let near: Float = theBomb ? 14 : 18
            let holdStill = theBomb && !engaged
            if distPlayer > far {
                wish += toPN * cruise * 1.3
            } else if distPlayer < near {
                wish -= toPN * cruise * (holdStill ? 0.55 : 0.65)
                if !holdStill {
                    wish += tangent * cruise * 0.95 * orbit
                }
            } else if !holdStill {
                wish += tangent * cruise * 0.78 * orbit
                wish += toPN * cruise * 0.22 * juke
            }
            if engaged {
                let toT = SIMD3(shootAt.x - pos.x, 0, shootAt.z - pos.z)
                let tLen = length(toT)
                if tLen > 0.01 {
                    let toTN = toT / tLen
                    let threatTangent = SIMD3(toTN.z, 0, -toTN.x)
                    if theBomb {
                        // Drive through the hull instead of holding a gun range.
                        if threatDist > 16 {
                            wish += toTN * cruise * 1.15
                        } else {
                            wish += toTN * cruise * 0.55
                        }
                        wish += threatTangent * cruise * 0.35 * juke
                    } else if threatDist > 72 {
                        wish += toTN * cruise * 0.9
                    } else if threatDist < 30 {
                        wish -= toTN * cruise * 0.4
                    }
                    if !theBomb {
                        wish += threatTangent * cruise * 0.6 * juke
                    }
                }
            }
        } else if onBackArc {
            // Swing around the pad toward the player's side instead of holding the old front.
            u.hoverPhase += dt
            let toHomeFlat = SIMD3(home.x - pos.x, 0, home.z - pos.z)
            let homeLen = length(toHomeFlat)
            let awayFromHome = homeLen > 0.01 ? -(toHomeFlat / homeLen) : hull
            let toPlayerFlat = SIMD3(player.x - pos.x, 0, player.z - pos.z)
            let pLen = length(toPlayerFlat)
            let toPN = pLen > 0.01 ? toPlayerFlat / pLen : hull
            let orbitDir = SIMD3(awayFromHome.z, 0, -awayFromHome.x)
            let side = simd_dot(orbitDir, toPN) >= 0 ? orbitDir : -orbitDir
            wish += side * cruise * 1.05
            wish += toPN * cruise * 0.45
            if distHome > 55 {
                wish += (toHomeFlat / max(homeLen, 0.01)) * cruise * 0.35
            }
        } else if engaged {
            // Marauders orbit and spray — never a tight press.
            let role: EnemyCombatRole
            if allied {
                role = .press
            } else if isMarauder {
                role = .circle
            } else if raiding {
                role = .press
            } else {
                role = combatRole
            }
            let holdMin: Float
            let holdMax: Float
            if allied {
                holdMin = 22
                holdMax = 55
            } else if isMarauder {
                holdMin = 48
                holdMax = 95
            } else if raiding || role == .press {
                holdMin = hovers ? 28 : (isOrange ? 26 : 30)
                holdMax = hovers ? 58 : (isOrange ? 62 : 58)
            } else if role == .circle {
                holdMin = hovers ? 36 : 40
                holdMax = hovers ? 78 : 88
            } else {
                holdMin = hovers ? 40 : (isOrange ? 36 : 42)
                holdMax = hovers ? 72 : (isOrange ? 82 : 78)
            }
            if rangeRef < holdMin {
                wish -= hull * cruise
            } else if rangeRef > holdMax {
                let push: Float = allied
                    ? 1.35
                    : (isMarauder ? 0.85 : ((raiding || role == .press) ? 1.45 : 1))
                wish += hull * cruise * push
            } else {
                u.hoverPhase += dt
                let weaveRate: Float
                let strafe: Float
                let forwardDrift: Float
                if allied {
                    weaveRate = 0.35
                    strafe = cruise * 0.08
                    forwardDrift = 0.08
                } else if isMarauder {
                    // Waste time circling the palace like confused scrap.
                    weaveRate = 1.35
                    strafe = cruise * 0.72
                    forwardDrift = 0.04
                } else if role == .circle {
                    weaveRate = isOrange ? 1.15 : 0.95
                    strafe = cruise * (isOrange ? 0.32 * MissionConfig.orangeStrafeMult : 0.42)
                    forwardDrift = 0.1
                } else if role == .press {
                    weaveRate = isOrange ? 1.15 : 0.55
                    strafe = cruise * (isOrange ? 0.28 * MissionConfig.orangeStrafeMult : 0.22)
                    forwardDrift = isOrange ? 0.28 : 0.32
                } else {
                    weaveRate = isOrange ? 1.15 : 0.35
                    strafe = isOrange
                        ? cruise * 0.28 * MissionConfig.orangeStrafeMult
                        : cruise * 0.28
                    forwardDrift = isOrange ? 0.18 : 0.12
                }
                // Circle units bias strafe toward the player's approach side.
                var circle = sin(u.hoverPhase * weaveRate)
                if !allied, role == .circle {
                    let approach = SIMD3(player.x - home.x, 0, player.z - home.z)
                    let aLen = length(approach)
                    if aLen > 0.01 {
                        let side = simd_dot(right, approach / aLen)
                        circle = side >= 0 ? abs(circle) : -abs(circle)
                    }
                }
                let juke = isOrange ? cos(u.hoverPhase * 0.55) * 0.35 : 0
                wish += right * strafe * (circle + juke)
                wish += hull * cruise * forwardDrift
            }
        } else if allied {
            if distPlayer > 22 {
                let toP = normalize(SIMD3(player.x - pos.x, 0, player.z - pos.z))
                wish += toP * cruise * 0.9
            }
        } else if distHome > 14 {
            wish += hull * cruise * 0.85
        }

        // Hard fence: pad fruit stays off the palace grounds.
        if !allied, !raiding, u.fruit != .marauder, let palaceUnit = homeRecyclerUnit(), palaceUnit.alive {
            let palace = palaceUnit.node.simdPosition
            let toPalace = SIMD2(palace.x - pos.x, palace.z - pos.z)
            let dPalace = length(toPalace)
            let exclusion = MissionConfig.padPalaceExclusionRadius
            if dPalace < exclusion, dPalace > 0.01 {
                let away = SIMD3(-toPalace.x / dPalace, 0, -toPalace.y / dPalace)
                let push = (exclusion - dPalace) / exclusion
                wish = away * cruise * (1.1 + push)
            }
        }

        let wishXZ = SIMD2(wish.x, wish.z)
        let accel: Float = regrouping
            ? 22
            : (theBomb || scrapMothership)
            ? MissionConfig.mothershipAccel
            : (allied ? 8 : (isMarauder
                ? MissionConfig.marauderAccel
                : (isOrange ? MissionConfig.orangeAccel : 3.4)))
        u.moveVel += (wishXZ - u.moveVel) * min(1, dt * accel)
        if length(wishXZ) < 0.5 {
            u.moveVel *= max(0, 1 - dt * (isOrange ? 3.2 : (isMarauder ? 2.4 : 4.5)))
        }
        let speedCap = allied
            ? cruise
            : cruise * (isMarauder ? 1.35 : (isOrange ? 1.28 : 1.15))
        let speed = length(u.moveVel)
        if speed > speedCap {
            u.moveVel *= speedCap / speed
        }

        next.x = pos.x + u.moveVel.x * dt
        next.z = pos.z + u.moveVel.y * dt

        // Clamp pad garrison outside the palace exclusion bubble.
        if !allied, !raiding, u.fruit != .marauder, let palaceUnit = homeRecyclerUnit(), palaceUnit.alive {
            let palace = palaceUnit.node.simdPosition
            var fromPalace = SIMD2(next.x - palace.x, next.z - palace.z)
            let dPalace = length(fromPalace)
            let exclusion = MissionConfig.padPalaceExclusionRadius
            if dPalace < exclusion, dPalace > 0.01 {
                fromPalace = (fromPalace / dPalace) * exclusion
                next.x = palace.x + fromPalace.x
                next.z = palace.z + fromPalace.y
                let nn = fromPalace / exclusion
                let vn = u.moveVel.x * nn.x + u.moveVel.y * nn.y
                if vn < 0 {
                    u.moveVel.x -= nn.x * vn
                    u.moveVel.y -= nn.y * vn
                }
            }
        }

        let selfFoot = driveFootprints.indices.contains(index) ? driveFootprints[index] : unitBodyRadius(u)
        for j in units.indices where j != index && units[j].alive {
            // Let THE BOMB overlap enemies so the ram can land.
            if theBomb && units[j].faction == .enemy { continue }
            let other = units[j]
            let otherVehicle = other.role == .tank || other.role == .hover
            // Hovers ride above pad buildings. Ground hulls have to go around them.
            if hovers, !otherVehicle { continue }
            let otherPos = other.node.simdPosition
            if !otherVehicle {
                let otherBottom = otherPos.y
                let otherTop = otherBottom + unitBodyHeight(other)
                let selfTop = next.y + unitBodyHeight(u)
                if next.y > otherTop - 0.15 || selfTop < otherBottom + 0.15 { continue }
            }
            var push = SIMD3(next.x - otherPos.x, 0, next.z - otherPos.z)
            let gap = length(push)
            let otherFoot = driveFootprints.indices.contains(j) ? driveFootprints[j] : unitBodyRadius(other)
            let solidGap = selfFoot + otherFoot
            let scaleGap = max(u.baseScale, other.baseScale)
            let softGap: Float = (hovers || other.role == .hover ? 8 : 7) * scaleGap
            let insideMesh = gap < solidGap
            let insideSoft = otherVehicle && gap < max(softGap, solidGap)
            if gap > 0.01, insideMesh || insideSoft {
                // Mesh contact is a hard stop. The wider vehicle ring stays a soft slide.
                let stopAt = insideMesh ? solidGap : softGap
                let resolve: Float = insideMesh ? 1 : 0.25
                push = (push / gap) * (stopAt - gap) * resolve
                next.x += push.x
                next.z += push.z
                if insideMesh {
                    let nn = SIMD2(push.x, push.z)
                    let nLen = length(nn)
                    if nLen > 0.01 {
                        let n = nn / nLen
                        let vn = u.moveVel.x * n.x + u.moveVel.y * n.y
                        if vn < 0 {
                            u.moveVel.x -= n.x * vn
                            u.moveVel.y -= n.y * vn
                        }
                    }
                } else {
                    u.moveVel.x += push.x / max(dt, 0.001) * 0.15
                    u.moveVel.y += push.z / max(dt, 0.001) * 0.15
                }
            } else if !otherVehicle, gap <= 0.01 {
                next.x += solidGap
            }
        }

        // Solid body vs player — enemies block; allies step aside so you never get stuck.
        // (skip while player is CLOBBERIN' so rams can land).
        do {
            let playerR: Float = 1.45 * giantScale
            let unitR = max(unitBodyRadius(u), selfFoot)
            let gapMin = playerR + unitR
            var fromPlayer = SIMD3(next.x - player.x, 0, next.z - player.z)
            let dP = length(fromPlayer)
            let playerBottom = player.y
            let playerTop = player.y + 1.8 * giantScale
            let unitBottom = next.y
            let unitTop = unitBottom + unitBodyHeight(u)
            // Hover allies sit above the tank capsule — still yield when you fly through them.
            let vertOverlap = (allied && (hovers || u.isBagBros || u.isScrapMothership))
                || (playerBottom < unitTop - 0.1 && playerTop > unitBottom + 0.1)
            let smashThrough = isClobbering && !allied && (u.role == .tank || u.role == .hover)
            let allyYield = allied && (u.role == .tank || u.role == .hover)
            if !smashThrough, vertOverlap, dP < gapMin {
                if allyYield {
                    // Hard shove off the player's path + a little lateral slip.
                    let away = dP > 0.01
                        ? fromPlayer / dP
                        : SIMD3(1, 0, 0)
                    let need = (gapMin - dP) + 0.55
                    let side = SIMD3(away.z, 0, -away.x)
                    next.x += away.x * need + side.x * need * 0.4
                    next.z += away.z * need + side.z * need * 0.4
                    u.moveVel.x += away.x * 22 + side.x * 10
                    u.moveVel.y += away.z * 22 + side.z * 10
                } else if dP > 0.01 {
                    fromPlayer = (fromPlayer / dP) * (gapMin - dP)
                    next.x += fromPlayer.x
                    next.z += fromPlayer.z
                    let n = SIMD2(fromPlayer.x, fromPlayer.z)
                    let nLen = length(n)
                    if nLen > 0.01 {
                        let nn = n / nLen
                        let vn = u.moveVel.x * nn.x + u.moveVel.y * nn.y
                        if vn < 0 {
                            u.moveVel.x -= nn.x * vn
                            u.moveVel.y -= nn.y * vn
                        }
                    }
                } else {
                    next.x += gapMin
                }
            }
            // Soft ceiling if sentry zombies somehow get far — yank back.
            // Durian zombies keep a much longer leash while hunting.
            if zombie, u.fruit != .durian, dP > 38 {
                let pull = normalize(SIMD3(player.x - next.x, 0, player.z - next.z))
                next.x += pull.x * cruise * dt * 2
                next.z += pull.z * cruise * dt * 2
            }
        }

        // Scout radius is a small fraction of scale; watermelon / durian hulls are longer than that.
        let rockR: Float = hovers ? (0.9 * u.baseScale) : max(0.7 * u.baseScale, selfFoot)
        let rockH: Float = hovers ? (1.4 * u.baseScale) : max(1.0 * u.baseScale, selfFoot * 0.45)
        next.y = sampler.height(x: next.x, z: next.z)
        _ = pushOutOfRocks(&next, radius: rockR, height: rockH, cancelVelocity: false)

        let groundY = sampler.height(x: next.x, z: next.z)
        if hovers {
            var alt: Float
            switch u.fruit {
            case .lemon: alt = MissionConfig.citrusCruiserHoverAltitude
            case .bagBros: alt = MissionConfig.bagBrosHoverAltitude
            case .mothership: alt = MissionConfig.mothershipHoverAltitude
            case .theBomb:
                alt = MissionConfig.theBombHoverAltitude
                // Dive onto the current ram target so the hull crosses it.
                if engaged, threatDist < MissionConfig.theBombDiveRange {
                    let t = 1 - threatDist / MissionConfig.theBombDiveRange
                    let blend = t * t
                    alt += (MissionConfig.theBombDiveAltitude - alt) * blend
                }
            default: alt = MissionConfig.appleHoverAltitude
            }
            next.y = groundY + alt * u.baseScale
        } else {
            next.y = groundY
        }

        let half = worldSize * 0.5 - 12
        next.x = Math.clamp(next.x, -half, half)
        next.z = Math.clamp(next.z, -half, half)

        // Hard leash — Bag Bros cannot leave the palace ring no matter what.
        if bagBros {
            let palace = BaseBuilder.homeXZ
            let maxR = MissionConfig.bagBrosPatrolRadius + MissionConfig.bagBrosPatrolSlack + 6
            let dx = next.x - palace.x
            let dz = next.z - palace.y
            let d = hypot(dx, dz)
            if d > maxR, d > 0.01 {
                let s = maxR / d
                next.x = palace.x + dx * s
                next.z = palace.y + dz * s
                let radial = SIMD2(dx / d, dz / d)
                let outward = u.moveVel.x * radial.x + u.moveVel.y * radial.y
                if outward > 0 {
                    u.moveVel.x -= radial.x * outward
                    u.moveVel.y -= radial.y * outward
                }
            }
        }

        let fwd = Math.forwardXZ(yaw: u.heading)
        let spd = length(u.moveVel)
        if isOrange {
            u.hoverPhase += dt * (9 + spd * 0.55)
            let bounce = abs(sin(u.hoverPhase * 2.4)) * 0.07 * min(1, spd / 5)
            let shakePitch = sin(u.hoverPhase * 3.3) * 0.035 * min(1, spd / 4)
            let shakeRoll = cos(u.hoverPhase * 2.8) * 0.045 * min(1, spd / 4)
            let sampleDist: Float = 1.6 * u.baseScale
            let right = SIMD3(fwd.z, 0, -fwd.x)
            let yF = sampler.height(x: next.x + fwd.x * sampleDist, z: next.z + fwd.z * sampleDist)
            let yB = sampler.height(x: next.x - fwd.x * sampleDist, z: next.z - fwd.z * sampleDist)
            let yR = sampler.height(x: next.x + right.x * sampleDist, z: next.z + right.z * sampleDist)
            let yL = sampler.height(x: next.x - right.x * sampleDist, z: next.z - right.z * sampleDist)
            let terrainPitch = atan2(yF - yB, sampleDist * 2) * 0.65
            let terrainRoll = atan2(yL - yR, sampleDist * 2) * 0.65
            next.y = groundY + bounce
            u.node.simdPosition = next
            u.node.eulerAngles = SCNVector3(
                terrainPitch + shakePitch,
                u.heading,
                terrainRoll + shakeRoll
            )
        } else if isMarauder {
            // Lopey scrap hop — eased bounce so it lands soft, springs up quick.
            u.hoverPhase += dt * (MissionConfig.marauderBounceRate + spd * 0.35)
            let raw = 0.5 + 0.5 * sin(u.hoverPhase)
            // Smoothstep ease-in-out on the hop envelope.
            let eased = raw * raw * (3 - 2 * raw)
            let speedBlend = min(1, spd / 8)
            let bounce = eased * MissionConfig.marauderBounceAmp * u.baseScale * (0.35 + 0.65 * speedBlend)
            let bobPitch = sin(u.hoverPhase) * 0.08 * speedBlend
            let bobRoll = cos(u.hoverPhase * 0.85) * 0.06 * speedBlend
            let sampleDist: Float = 2.2 * u.baseScale
            let right = SIMD3(fwd.z, 0, -fwd.x)
            let yF = sampler.height(x: next.x + fwd.x * sampleDist, z: next.z + fwd.z * sampleDist)
            let yB = sampler.height(x: next.x - fwd.x * sampleDist, z: next.z - fwd.z * sampleDist)
            let yR = sampler.height(x: next.x + right.x * sampleDist, z: next.z + right.z * sampleDist)
            let yL = sampler.height(x: next.x - right.x * sampleDist, z: next.z - right.z * sampleDist)
            let terrainPitch = atan2(yF - yB, sampleDist * 2) * 0.55
            let terrainRoll = atan2(yL - yR, sampleDist * 2) * 0.55
            next.y = groundY + bounce
            u.node.simdPosition = next
            u.node.eulerAngles = SCNVector3(
                terrainPitch + bobPitch,
                u.heading,
                terrainRoll + bobRoll
            )
        } else if scrapMothership {
            applyScrapMothershipPose(&u, at: next)
        } else if theBomb {
            applyTheBombPose(&u, at: next)
        } else {
            u.node.simdPosition = next
            u.node.simdLook(at: next + fwd, up: SIMD3(0, 1, 0), localFront: SIMD3(0, 0, 1))
        }

        guard engaged else { return }
        let isGrape = u.fruit == .grape
        let isMelonGun = u.fruit == .watermelon
        let isDurianGun = u.fruit == .durian
        let durianPowered = isDurianGun && !allied
            && (u.assaultPad.map { powerTowerAlive(for: $0) } ?? false)
        if isDurianGun, !allied {
            applyPadWeaponPowerLook(to: u.node, powered: durianPowered)
        }
        let toShot = shootAt - next
        let shotDist = length(SIMD2(toShot.x, toShot.z))
        var fireMax = MissionConfig.fireMax + (isGrape || isDurianGun ? 35 : 25)
            + (zombie || packEscort ? 50 : (allied ? 40 : 0))
        if isMelonGun, zombie || !allied {
            fireMax = MissionConfig.melonSeedFireMax + Float(u.assaultPad?.menace ?? 0) * 4
        }
        let fireMin: Float = (zombie || packEscort || allied) ? 6 : MissionConfig.fireMin
        let canShoot = shotDist > fireMin && shotDist < fireMax
        let shotFacing = atan2(toShot.x, toShot.z)
        let faceLimit: Float = (zombie || packEscort || allied)
            ? .pi
            : (isOrange ? 0.55 : (isGrape || isDurianGun ? 0.5 : (isMelonGun ? 0.6 : 0.45)))
        if zombie || packEscort || allied {
            let dh = Math.wrapAngle(shotFacing - u.heading)
            let snap = min(1, 6 * dt)
            if abs(dh) <= snap {
                u.heading = shotFacing
            } else {
                u.heading = Math.wrapAngle(u.heading + (dh > 0 ? snap : -snap))
            }
            if scrapMothership {
                applyScrapMothershipPose(&u, at: next)
            } else if theBomb {
                applyTheBombPose(&u, at: next)
            } else if isOrange {
                u.node.eulerAngles.y = CGFloat(u.heading)
            } else {
                let snapFwd = Math.forwardXZ(yaw: u.heading)
                u.node.simdLook(at: next + snapFwd, up: SIMD3(0, 1, 0), localFront: SIMD3(0, 0, 1))
            }
        }
        // Enemy durians snap-aim while holding the ring (no chase).
        if isDurianGun, !allied, engaged {
            let dh = Math.wrapAngle(shotFacing - u.heading)
            let snap = min(1, 3.2 * dt)
            if abs(dh) <= snap {
                u.heading = shotFacing
            } else {
                u.heading = Math.wrapAngle(u.heading + (dh > 0 ? snap : -snap))
            }
            let snapFwd = Math.forwardXZ(yaw: u.heading)
            u.node.simdLook(at: next + snapFwd, up: SIMD3(0, 1, 0), localFront: SIMD3(0, 0, 1))
        }
        if theBomb { return }
        if canShoot, abs(Math.wrapAngle(shotFacing - u.heading)) < faceLimit, u.fireCool <= 0 {
            let menace = Float(u.assaultPad?.menace ?? 0)
            let fruitAura = !allied && !zombie && !packEscort
                && (u.assaultPad.map { powerTowerAlive(for: $0) } ?? false)
            let friendlyShot = zombie || packEscort || allied
            if isDurianGun, zombie || !allied {
                // Power Towers feed enemy mortars; converted durians always fire.
                if !zombie {
                    guard durianPowered else {
                        u.fireCool = 1.2
                        return
                    }
                }
                u.fireCool = MissionConfig.durianShellCooldown
                let muzzleH: Float = 1.15 * u.baseScale
                let aimFwd = Math.forwardXZ(yaw: u.heading)
                let origin = next + SIMD3(0, muzzleH, 0) + aimFwd * (1.35 * u.baseScale)
                spawnDurianShell(
                    origin: origin,
                    target: shootAt + SIMD3(0, 0.4, 0),
                    fromPlayer: friendlyShot
                )
            } else if isGrape, zombie || !allied {
                u.fireCool = (MissionConfig.grapeLobCooldown - menace * 0.15)
                    * (fruitAura ? MissionConfig.powerAuraFruitFireMult : 1)
                let muzzleH: Float = 0.85 * u.baseScale
                let origin = next + SIMD3(0, muzzleH, 0) + fwd * (1.1 * u.baseScale)
                spawnGrapeLob(
                    origin: origin,
                    target: shootAt + SIMD3(0, 0.4, 0),
                    fromPlayer: friendlyShot
                )
            } else if isMelonGun, zombie || !allied {
                u.fireCool = (MissionConfig.melonSeedCooldown - menace * 0.1)
                    * (fruitAura ? MissionConfig.powerAuraFruitFireMult : 1)
                let shotFwd = Math.forwardXZ(yaw: u.heading)
                let muzzleH: Float = 0.55 * u.baseScale
                let origin = next + SIMD3(0, muzzleH, 0) + shotFwd * (1.15 * u.baseScale)
                var seedDmg = MissionConfig.melonSeedDamage
                if fruitAura { seedDmg *= MissionConfig.powerAuraFruitDamageMult }
                spawnMelonSeedBurst(origin: origin, dir: shotFwd, damage: seedDmg, fromPlayer: friendlyShot)
            } else {
                let marauderGun = !allied && u.fruit == .marauder
                let bagBrosOnMarauder = bagBros && nearestMarauderIndex(
                    near: shootAt,
                    radius: 36
                ) != nil
                let baseCool: Float
                if bagBrosOnMarauder {
                    baseCool = MissionConfig.bagBrosMarauderFireCool
                } else if packEscort || bagBros {
                    baseCool = 0.4
                } else if zombie {
                    baseCool = 0.4
                } else if allied {
                    baseCool = 0.45
                } else if marauderGun {
                    baseCool = MissionConfig.marauderFireCool
                } else if u.isSuper {
                    baseCool = 0.92
                } else {
                    baseCool = 1.25
                }
                u.fireCool = max(0.22, baseCool - (marauderGun || bagBrosOnMarauder ? 0 : menace * 0.12))
                    * (fruitAura ? MissionConfig.powerAuraFruitFireMult : 1)
                let shotFwd = Math.forwardXZ(yaw: u.heading)
                let origin: SIMD3<Float>
                if bagBros {
                    origin = scrapCraftMuzzle(
                        u,
                        forward: shotFwd,
                        heightFrac: 0.55,
                        nosePad: MissionConfig.bagBrosMuzzleForward
                    )
                } else if scrapMothership {
                    origin = scrapCraftMuzzle(
                        u,
                        forward: shotFwd,
                        heightFrac: 0.5,
                        nosePad: MissionConfig.mothershipMuzzleForward
                    )
                } else {
                    let muzzleH = (hovers ? 0.35 : 0.5) * u.baseScale
                        + (zombie || packEscort || allied ? 0.35 : 0)
                    let muzzleFwd = 0.85 * u.baseScale
                    origin = next + SIMD3(0, muzzleH, 0) + shotFwd * muzzleFwd
                }
                let aimPos = shootAt + SIMD3(0, 0.55, 0)
                var aimDir = aimPos - origin
                if length_squared(aimDir) < 0.001 {
                    aimDir = shotFwd
                } else {
                    aimDir = normalize(aimDir)
                    // Keep a strong forward component so shots clear the nose.
                    if simd_dot(aimDir, shotFwd) < 0.35 {
                        aimDir = normalize(shotFwd * 0.75 + aimDir * 0.25 + SIMD3(0, 0.1, 0))
                    }
                }
                if marauderGun {
                    // Sloppy yaw — bolts wander wide of the palace / banana.
                    let scatter = Float.random(
                        in: -MissionConfig.marauderAimScatter ... MissionConfig.marauderAimScatter
                    )
                    let c = cos(scatter)
                    let s = sin(scatter)
                    aimDir = normalize(SIMD3(
                        aimDir.x * c + aimDir.z * s,
                        aimDir.y + Float.random(in: -0.12 ... 0.18),
                        -aimDir.x * s + aimDir.z * c
                    ))
                }
                if berryEscort {
                    spawnHotBerryBolt(origin: origin, dir: aimDir)
                } else if raspberryBrigade {
                    spawnPurpleJamBall(origin: origin, dir: aimDir)
                } else if bagBros {
                    spawnMetalCube(origin: origin, dir: aimDir)
                } else if scrapMothership {
                    u.fireCool = MissionConfig.mothershipFireCool
                    let aim = shootAt + SIMD3(0, 0.9, 0)
                    var beamDir = aim - origin
                    if length_squared(beamDir) < 0.001 {
                        beamDir = shotFwd
                    } else {
                        beamDir = normalize(beamDir)
                    }
                    spawnMothershipLaser(origin: origin, dir: beamDir, reach: length(aim - origin))
                } else if allied, !zombie {
                    spawnZombieAllyBolt(
                        origin: origin,
                        dir: aimDir
                    )
                } else {
                    // Enemy bolts and zombied fruit keep their original shot look.
                    var boltDmg = MissionConfig.boltDamage
                        * (fruitAura ? MissionConfig.powerAuraFruitDamageMult : 1)
                    if marauderGun {
                        boltDmg *= MissionConfig.marauderDamageMult
                    }
                    let boltColor: NSColor
                    if marauderGun {
                        boltColor = NSColor(calibratedRed: 0.85, green: 0.42, blue: 0.12, alpha: 1)
                    } else if isOrange {
                        boltColor = NSColor(calibratedRed: 1.0, green: 0.55, blue: 0.12, alpha: 1)
                    } else if hovers {
                        boltColor = NSColor(calibratedRed: 0.95, green: 0.45, blue: 0.35, alpha: 1)
                    } else if u.isSuper {
                        boltColor = NSColor(calibratedRed: 1.0, green: 0.4, blue: 0.15, alpha: 1)
                    } else {
                        boltColor = NSColor(calibratedRed: 0.3, green: 0.95, blue: 0.4, alpha: 1)
                    }
                    spawnBolt(
                        origin: origin,
                        dir: aimDir,
                        speed: marauderGun
                            ? 28
                            : ((isOrange ? 44 : (u.isSuper ? 48 : 38)) + menace * 3),
                        life: 3.6,
                        fromPlayer: friendlyShot,
                        color: boltColor,
                        damage: boltDmg
                    )
                }
            }
        }
    }

    /// Nearest enemy combat unit within radius of a home point (for ally defense).
    private func nearestHostileNearHome(homeXZ: SIMD2<Float>, radius: Float) -> SIMD3<Float>? {
        nearestHostile(near: SIMD3(homeXZ.x, 0, homeXZ.y), radius: radius)
    }

    /// Closest enemy tank / hover / tower / mothership to a world point.
    private func nearestHostile(near origin: SIMD3<Float>, radius: Float) -> SIMD3<Float>? {
        nearestHostileMatching(near: origin, radius: radius, match: {
            $0.role == .tank || $0.role == .hover || $0.role == .tower || $0.role == .recycler
        })
    }

    /// Standing order if that class is in reach. Otherwise idle onto whatever is still
    /// alive in this fight: units, then towers, then the base.
    private func nearestWingThreat(
        near pos: SIMD3<Float>,
        player: SIMD3<Float>,
        selfR: Float,
        playerR: Float
    ) -> SIMD3<Float>? {
        func search(_ order: WingOrder, around origin: SIMD3<Float>, radius: Float) -> SIMD3<Float>? {
            guard radius > 0 else { return nil }
            return nearestWingTarget(near: origin, radius: radius, order: order)
        }
        if wingOrder != .scavenge, wingOrder != .regroup,
           let ordered = search(wingOrder, around: pos, radius: selfR)
            ?? search(wingOrder, around: player, radius: playerR) {
            return ordered
        }
        let fightR = MissionConfig.defenseRadius
        for order in [WingOrder.units, .towers, .base] {
            if let target = search(order, around: pos, radius: fightR)
                ?? search(order, around: player, radius: fightR) {
                return target
            }
        }
        return nil
    }

    /// Peon wing order — filter hostiles by class. Towers prefer Power Towers first.
    private func nearestWingTarget(near origin: SIMD3<Float>, radius: Float, order: WingOrder) -> SIMD3<Float>? {
        switch order {
        case .scavenge, .regroup:
            return nil
        case .units:
            return nearestHostileMatching(near: origin, radius: radius, match: {
                $0.role == .tank || $0.role == .hover
            })
        case .base:
            return nearestHostileMatching(near: origin, radius: radius, match: {
                $0.role == .recycler
            })
        case .towers:
            if let power = nearestHostileMatching(near: origin, radius: radius, match: {
                $0.role == .tower && $0.towerWeapon == .discoBall
            }) {
                return power
            }
            return nearestHostileMatching(near: origin, radius: radius, match: {
                $0.role == .tower
            })
        }
    }

    private func nearestHostileMatching(
        near origin: SIMD3<Float>,
        radius: Float,
        match: (UnitState) -> Bool
    ) -> SIMD3<Float>? {
        var best: (SIMD3<Float>, Float)?
        for u in units where u.alive && u.faction == .enemy && match(u) {
            let p = u.node.simdPosition
            let d = length(SIMD2(p.x - origin.x, p.z - origin.z))
            guard d < radius else { continue }
            if best == nil || d < best!.1 {
                best = (unitHitCenter(u), d)
            }
        }
        return best?.0
    }

    private func nearestScrap(near origin: SIMD3<Float>, radius: Float) -> (index: Int, pos: SIMD3<Float>)? {
        var best: (Int, SIMD3<Float>, Float)?
        for i in scrapPickups.indices {
            let p = scrapPickups[i].node.simdPosition
            let d = length(SIMD2(p.x - origin.x, p.z - origin.z))
            guard d < radius else { continue }
            if best == nil || d < best!.2 {
                best = (i, p, d)
            }
        }
        guard let best else { return nil }
        return (best.0, best.1)
    }

    private func collectScrap(at index: Int) {
        guard scrapPickups.indices.contains(index) else { return }
        let s = scrapPickups[index]
        score += s.value
        applyScrapPickup(heal: Float(s.value))
        s.node.removeFromParentNode()
        scrapPickups.remove(at: index)
        shake = max(shake, 0.08)
    }

    /// Field scrap craft (mothership / THE BOMB): towers first, then the base.
    private func nearestScrapCraftTarget(near origin: SIMD3<Float>, player: SIMD3<Float>) -> SIMD3<Float>? {
        nearestWingTarget(near: origin, radius: 160, order: .towers)
            ?? nearestWingTarget(near: player, radius: 140, order: .towers)
            ?? nearestWingTarget(near: origin, radius: 160, order: .base)
            ?? nearestWingTarget(near: player, radius: 140, order: .base)
    }

    /// Hostiles inside the Banana Palace defense bubble — marauders first.
    /// Bag Bros stay on the patrol ring; this only picks who to shoot.
    private func nearestHomeDefenseTarget(near origin: SIMD3<Float>) -> SIMD3<Float>? {
        guard let homeUnit = homeRecyclerUnit(), homeUnit.alive else { return nil }
        let home = homeUnit.node.simdPosition
        let r = MissionConfig.homeDefenseEngageRadius
        var bestMarauder: (SIMD3<Float>, Float)?
        var bestOther: (SIMD3<Float>, Float)?
        for u in units where u.alive && u.faction == .enemy {
            guard u.role == .tank || u.role == .hover || u.role == .tower else { continue }
            let p = unitHitCenter(u)
            let dHome = length(SIMD2(p.x - home.x, p.z - home.z))
            guard dHome < r else { continue }
            let d = length(SIMD2(p.x - origin.x, p.z - origin.z))
            if u.fruit == .marauder {
                if bestMarauder == nil || d < bestMarauder!.1 {
                    bestMarauder = (p, d)
                }
            } else if bestOther == nil || d < bestOther!.1 {
                bestOther = (p, d)
            }
        }
        return bestMarauder?.0 ?? bestOther?.0
    }

    private func nearestMarauderIndex(near origin: SIMD3<Float>, radius: Float) -> Int? {
        var best: (Int, Float)?
        for i in units.indices where units[i].alive && units[i].fruit == .marauder {
            let p = units[i].node.simdPosition
            let d = length(SIMD2(p.x - origin.x, p.z - origin.z))
            guard d < radius else { continue }
            if best == nil || d < best!.1 {
                best = (i, d)
            }
        }
        return best?.0
    }

    private enum EnemyCombatRole {
        case press
        case circle
        case hold
    }

    private func enemyCombatRole(for fruit: FruitKind?) -> EnemyCombatRole {
        switch fruit {
        case .orange, .banana: .press
        case .apple, .grape, .strawberry, .raspberry, .pear, .marauder: .circle
        default: .hold
        }
    }

    private func liveMarauderCount() -> Int {
        units.filter { $0.alive && $0.faction == .enemy && $0.fruit == .marauder }.count
    }

    private func maraudersRemainingInQuota() -> Int {
        max(0, MissionConfig.marauderLevelQuota - maraudersSpawnedThisLevel)
    }

    private func canSpawnMarauder() -> Bool {
        maraudersRemainingInQuota() > 0
            && liveMarauderCount() < MissionConfig.marauderConcurrentCap
    }

    /// Loners drip in, wander, stumble onto HQ, then slowly amass — never a focus rush.
    private func updateBaseRaids(dt: Float) {
        tickMarauderAttackBanner(dt: dt)
        noteMarauderWaveWipeIfNeeded()

        raidCheckCool -= dt
        guard raidCheckCool <= 0 else { return }

        guard missionState == .playing else {
            raidCheckCool = MissionConfig.marauderDripInterval
            return
        }
        guard homeRecyclerUnit()?.alive == true else {
            raidCheckCool = MissionConfig.marauderDripInterval
            return
        }
        guard maraudersRemainingInQuota() > 0 else {
            raidCheckCool = 9999
            return
        }
        guard canSpawnMarauder() else {
            // Cap full — check again once someone dies / glom window opens.
            raidCheckCool = 2.5
            return
        }

        let sieging = anyMarauderSiegingHQ()
        if spawnWanderingMarauder(avoiding: playerFocusPosition) {
            marauderWaveHadLife = true
            // Quiet spawn — no inbound banner. The jazz cue waits for real pressure.
            raidCheckCool = sieging
                ? MissionConfig.marauderGlomInterval
                : MissionConfig.marauderDripInterval
        } else {
            raidCheckCool = 5
        }
    }

    /// Soft clear note only when the last loner dies and the quota is empty.
    private func noteMarauderWaveWipeIfNeeded() {
        guard marauderWaveHadLife, liveMarauderCount() == 0 else { return }
        marauderWaveHadLife = false
        if maraudersRemainingInQuota() <= 0 {
            raidCheckCool = 9999
            bannerOverlay = "MARAUDER THREAT CLEAR"
            bannerTimer = 1.8
        }
    }

    private func finishMarauderSpawn(roam: SIMD2<Float>) {
        let i = units.count - 1
        guard units.indices.contains(i), units[i].fruit == .marauder else { return }
        // Wanderer — not committed until it stumbles into the palace.
        units[i].isRaiding = false
        units[i].marauderWaypoint = nil
        units[i].homeXZ = roam
        units[i].alerted = false
        let hp = MissionConfig.marauderHP
        units[i].health = hp
        units[i].maxHealth = hp
        units[i].isSuper = false
        maraudersSpawnedThisLevel += 1
    }

    /// True if `xz` is clear of enemy assault pads (marauders roam the open planet).
    private func marauderSpotClearOfPads(_ xz: SIMD2<Float>) -> Bool {
        let clear = MissionConfig.marauderPadClearRadius
        for pad in AssaultPad.allCases {
            if length(xz - pad.xz) < clear { return false }
        }
        // Also stay clear of Banana Palace spawn disk.
        if length(xz - BaseBuilder.homeXZ) < MissionConfig.marauderRoamerMinHomeDist {
            return false
        }
        return true
    }

    @discardableResult
    private func spawnWanderingMarauder(avoiding player: SIMD3<Float>) -> Bool {
        guard canSpawnMarauder() else { return false }
        guard let spot = marauderSpawnXZ(avoiding: player) else { return false }
        let roam = randomMarauderRoamXZ(avoiding: player) ?? spot
        let before = units.count
        spawnTank(
            kind: .marauder,
            faction: .enemy,
            at: spot,
            home: roam,
            scale: MissionConfig.marauderSpawnScale,
            menace: 0
        )
        guard units.count > before else { return false }
        finishMarauderSpawn(roam: roam)
        return true
    }

    /// Recompute once per sim tick — AI reads `maraudersSiegingHQCached`.
    private func refreshMarauderSiegeCache() {
        guard let homeUnit = homeRecyclerUnit(), homeUnit.alive else {
            maraudersSiegingHQCached = false
            return
        }
        let home = homeUnit.node.simdPosition
        let r = MissionConfig.marauderGlomSenseRadius
        maraudersSiegingHQCached = units.contains { u in
            guard u.alive, u.faction == .enemy, u.fruit == .marauder, u.isRaiding else { return false }
            let p = u.node.simdPosition
            return length(SIMD2(p.x - home.x, p.z - home.z)) < r
        }
    }

    private func anyMarauderSiegingHQ() -> Bool { maraudersSiegingHQCached }

    /// Wander → stumble into HQ → commit. Others slowly glom once someone is shooting.
    private func updateMarauderWanderOrSiege(
        _ u: inout UnitState,
        pos: SIMD3<Float>,
        player: SIMD3<Float>
    ) {
        let palace = BaseBuilder.homeXZ
        let dPalace = length(SIMD2(pos.x - palace.x, pos.z - palace.y))
        if u.isRaiding {
            u.homeXZ = palace
            return
        }
        // Stumble: wandered close enough to notice the shiny palace.
        if dPalace < MissionConfig.marauderStumbleRadius {
            u.isRaiding = true
            u.marauderWaypoint = nil
            u.homeXZ = palace
            u.alerted = true
            return
        }
        // Glom: hear a fight at HQ and lazily drift that way.
        if anyMarauderSiegingHQ(), dPalace < MissionConfig.marauderGlomSenseRadius {
            let pull: Float = 0.35
            let keep = 1 - pull
            let gx = u.homeXZ.x * keep + palace.x * pull
            let gz = u.homeXZ.y * keep + palace.y * pull
            u.homeXZ = SIMD2<Float>(gx, gz)
            if dPalace < MissionConfig.marauderStumbleRadius * 1.35 {
                u.isRaiding = true
                u.marauderWaypoint = nil
                u.homeXZ = palace
                u.alerted = true
            }
            return
        }
        // Dumb roam — pick a new open-field waypoint when the current one is reached.
        let dWP = length(SIMD2(pos.x - u.homeXZ.x, pos.z - u.homeXZ.y))
        if dWP < MissionConfig.marauderWaypointSlack + 10 {
            u.homeXZ = randomMarauderRoamXZ(avoiding: player) ?? u.homeXZ
        }
    }

    /// Soft jazz cue — late, chill, not the focus. No shake siren.
    private func tickMarauderAttackBanner(dt: Float) {
        marauderAlertCool = max(0, marauderAlertCool - dt)
        guard missionState == .playing else {
            bananaHQUnderAttack = false
            marauderSiegeDwell = 0
            return
        }
        guard let homeUnit = homeRecyclerUnit(), homeUnit.alive else {
            bananaHQUnderAttack = false
            marauderSiegeDwell = 0
            return
        }
        let home = homeUnit.node.simdPosition
        let r = MissionConfig.marauderAlertRadius
        let pressing = units.contains { u in
            guard u.alive, u.faction == .enemy, u.fruit == .marauder, u.isRaiding else { return false }
            let p = u.node.simdPosition
            return length(SIMD2(p.x - home.x, p.z - home.z)) < r
        }
        if pressing {
            marauderSiegeDwell += dt
        } else {
            marauderSiegeDwell = max(0, marauderSiegeDwell - dt * 0.6)
        }
        // Jazz pulse on the BASE bar while pressure is on — secondary, not a panic.
        bananaHQUnderAttack = marauderSiegeDwell > 1.2

        guard marauderAlertCool <= 0 else { return }
        guard marauderSiegeDwell >= MissionConfig.marauderAlertDwell else { return }
        bannerOverlay = "BASE UNDER ATTACK"
        bannerTimer = 1.5
        marauderAlertCool = MissionConfig.marauderAlertCooldown
        marauderSiegeDwell = MissionConfig.marauderAlertDwell * 0.35
    }

    /// Open-field wander point — clear of pads, player, and the palace disk.
    private func randomMarauderRoamXZ(avoiding player: SIMD3<Float>) -> SIMD2<Float>? {
        let half = worldSize * 0.5 - 50
        for _ in 0..<28 {
            let spot = SIMD2(
                Float.random(in: -half ... half),
                Float.random(in: -half ... half)
            )
            let dPlayer = length(SIMD2(spot.x - player.x, spot.y - player.z))
            if dPlayer > 140, marauderSpotClearOfPads(spot) {
                return spot
            }
        }
        return marauderSpawnXZ(avoiding: player)
    }

    /// Spawn in an annulus around the palace, clear of the player and enemy pads.
    private func marauderSpawnXZ(avoiding player: SIMD3<Float>) -> SIMD2<Float>? {
        let home = BaseBuilder.homeXZ
        let half = worldSize * 0.5 - 40
        for _ in 0..<24 {
            let ang = Float.random(in: 0 ... (.pi * 2))
            let dist = Float.random(
                in: MissionConfig.marauderSpawnDistMin ... MissionConfig.marauderSpawnDistMax
            )
            var spot = SIMD2(home.x + cos(ang) * dist, home.y + sin(ang) * dist)
            spot.x = Math.clamp(spot.x, -half, half)
            spot.y = Math.clamp(spot.y, -half, half)
            let dPlayer = length(SIMD2(spot.x - player.x, spot.y - player.z))
            if dPlayer > 160, marauderSpotClearOfPads(spot) {
                return spot
            }
        }
        for _ in 0..<12 {
            let ang = Float.random(in: 0 ... (.pi * 2))
            let dist = MissionConfig.marauderSpawnDistMax
            var spot = SIMD2(home.x + cos(ang) * dist, home.y + sin(ang) * dist)
            spot.x = Math.clamp(spot.x, -half, half)
            spot.y = Math.clamp(spot.y, -half, half)
            if marauderSpotClearOfPads(spot) { return spot }
        }
        return nil
    }

    /// Short lateral offset so they don't bee-line in a perfect spoke.
    private func marauderRoamWaypoint(from spawn: SIMD2<Float>, toward home: SIMD2<Float>) -> SIMD2<Float> {
        let mid = spawn * 0.35 + home * 0.65
        var perp = SIMD2(-(home.y - spawn.y), home.x - spawn.x)
        let pLen = length(perp)
        if pLen > 0.01 {
            perp /= pLen
        } else {
            perp = SIMD2(1, 0)
        }
        let half = worldSize * 0.5 - 40
        for _ in 0..<10 {
            let offset = Float.random(in: -90 ... 90)
            var wp = mid + perp * offset
            wp.x = Math.clamp(wp.x, -half, half)
            wp.y = Math.clamp(wp.y, -half, half)
            if marauderSpotClearOfPads(wp) { return wp }
        }
        var wp = mid
        wp.x = Math.clamp(wp.x, -half, half)
        wp.y = Math.clamp(wp.y, -half, half)
        return wp
    }

    private func setWalkerGait(_ speed: Float) {
        _ = speed
    }

    private func lookAim() -> SIMD3<Float> {
        let cy = cos(gunPitch)
        return normalize(SIMD3(sin(yaw) * cy, sin(gunPitch), cos(yaw) * cy))
    }

    /// Camera look axis (matches screen-center reticle).
    private func cameraLookDirection() -> SIMD3<Float> {
        let m = cameraNode.simdWorldTransform
        // simdLook uses localFront -Z toward the look target.
        return normalize(-SIMD3(m.columns.2.x, m.columns.2.y, m.columns.2.z))
    }

    private func gunPitchMin() -> Float {
        let pivot = tank.simdPosition + SIMD3(0, 1.05 * giantScale, 0)
        let fwd = Math.forwardXZ(yaw: yaw)
        let dist: Float = 8 * giantScale
        let ahead = pivot + fwd * dist
        let floorY = sampler.height(x: ahead.x, z: ahead.z) + 0.12
        return Math.clamp(atan2(floorY - pivot.y, dist), -0.32, -0.12)
    }

    /// Gun-based aim point used to point the camera (reticle sits on this).
    private func gunAimPoint(distance: Float = 70) -> SIMD3<Float> {
        // Match scaled gun height while GIANT so reticle/muzzles agree.
        let pivot = tank.simdPosition + SIMD3(0, 1.15 * giantScale, 0)
        let dir = lookAim()
        var p = pivot
        var prev = p
        var travelled: Float = 0
        let step: Float = 0.45
        let minDist: Float = 6 * giantScale
        while travelled < distance {
            prev = p
            p += dir * step
            travelled += step
            if travelled < minDist { continue }
            let g = sampler.height(x: p.x, z: p.z)
            if p.y <= g + 0.12 {
                let dy = p.y - prev.y
                let t = abs(dy) > 0.0001 ? Math.clamp((g + 0.12 - prev.y) / dy, 0, 1) : 1
                return prev + (p - prev) * t
            }
        }
        return p
    }

    /// Point under the reticle after the camera has been aimed — used for shots.
    private func sightAimPoint(distance: Float = 70) -> SIMD3<Float> {
        let origin = cameraNode.simdWorldPosition
        let dir = cameraLookDirection()
        var p = origin
        var prev = p
        var travelled: Float = 0
        let step: Float = 0.45
        let minDist: Float = 4
        while travelled < distance {
            prev = p
            p += dir * step
            travelled += step
            if travelled < minDist { continue }
            let g = sampler.height(x: p.x, z: p.z)
            if p.y <= g + 0.12 {
                let dy = p.y - prev.y
                let t = abs(dy) > 0.0001 ? Math.clamp((g + 0.12 - prev.y) / dy, 0, 1) : 1
                return prev + (p - prev) * t
            }
        }
        return origin + dir * distance
    }

    private func aimPoint(distance: Float = 40) -> SIMD3<Float> {
        gunAimPoint(distance: max(distance, 55))
    }

    private func updateCamera(dt: Float) {
        if controlMode == .cave {
            cameraNode.simdPosition = caveCamPos
            return
        }
        if controlMode == .onFoot {
            updateFootCamera(dt: dt)
            return
        }

        let forward = Math.forwardXZ(yaw: yaw)
        let pivot = tank.simdPosition + SIMD3(0, 1.28 * giantScale, 0)
        let look = aimPoint(distance: 36)

        switch cameraMode {
        case .chase:
            let back: Float = 14.5 * (isGiant ? 2.2 : 1)
            let up: Float = 4.8 * (isGiant ? 1.8 : 1)
            let desired = pivot - forward * back + SIMD3(0, up, 0)
            camPos = mix(camPos, desired, t: min(1, dt * 8))
            var eye = camPos
            var shakeAmt = shake
            if fishShockVibrate > 0 {
                shakeAmt = max(shakeAmt, 1.6)
                let amp = min(1, fishShockVibrate / 0.35)
                eye.x += sin(missionClock * 70) * amp * 0.55
                eye.y += cos(missionClock * 63) * amp * 0.4
                eye.z += sin(missionClock * 51) * amp * 0.3
            }
            if shakeAmt > 0 {
                eye.x += sin(shakeAmt * 40) * shakeAmt * 0.14
                eye.y += cos(shakeAmt * 33) * shakeAmt * 0.1
            }
            cameraNode.simdPosition = eye
            cameraNode.simdLook(at: look, up: SIMD3(0, 1, 0), localFront: SIMD3(0, 0, -1))
            if fishShockVibrate > 0 {
                let amp = min(1, fishShockVibrate / 0.35)
                cameraNode.eulerAngles.z += CGFloat(sin(missionClock * 55) * 0.12 * amp)
                cameraNode.eulerAngles.x += CGFloat(cos(missionClock * 48) * 0.08 * amp)
            }
            cameraNode.camera?.fieldOfView = CGFloat(52 + min(abs(speed), MissionConfig.tankSprintSpeed) * 0.15)
        case .cockpit:
            if let eyeNode = tank.childNode(withName: "cockpitEye", recursively: true) {
                let wp = eyeNode.simdWorldPosition
                cameraNode.simdPosition = wp
                camPos = wp
            } else {
                let eye = pivot + SIMD3(0, 0.67, 0)
                cameraNode.simdPosition = eye
                camPos = eye
            }
            cameraNode.simdLook(at: look, up: SIMD3(0, 1, 0), localFront: SIMD3(0, 0, -1))
            cameraNode.camera?.fieldOfView = 68
        }
    }

    private func updateFootCamera(dt: Float) {
        guard let s = spaceman else { return }
        let forward = Math.forwardXZ(yaw: yaw)
        let pivot = s.simdPosition + SIMD3(0, 1.45, 0)
        let lookDir = normalize(forward + SIMD3(0, gunPitch * 0.85, 0))
        // Shorter look distance keeps his body in the lower half instead of under the frame.
        let look = pivot + lookDir * 11

        if sniperZoomed {
            // Scope sits in front of the face so the helmet never fills the glass.
            s.isHidden = true
            let aim = lookAim()
            let eye = s.simdPosition + SIMD3(0, 1.58, 0) + aim * 1.35
            let lookExact = eye + aim * 120
            camPos = mix(camPos, eye, t: min(1, dt * 14))
            let minY = sampler.height(x: camPos.x, z: camPos.z) + 0.55
            if camPos.y < minY { camPos.y = minY }
            cameraNode.simdPosition = camPos
            cameraNode.simdLook(at: lookExact, up: SIMD3(0, 1, 0), localFront: SIMD3(0, 0, -1))
            cameraNode.camera?.fieldOfView = CGFloat(MissionConfig.sniperFOV)
            cameraNode.camera?.zNear = 0.15
            cameraNode.camera?.zFar = CGFloat(MissionConfig.viewDistance)
        } else {
            s.isHidden = false
            // Close and near shoulder height so the spaceman fills the lower frame.
            var desired = pivot - forward * 4.2 + SIMD3(0, 0.85, 0)
            let groundEye = sampler.height(x: desired.x, z: desired.z) + 0.7
            if desired.y < groundEye { desired.y = groundEye }
            // Nudge sideways if the eye sits inside a rock solid.
            var eyeProbe = desired
            if pushOutOfRocks(&eyeProbe, radius: 0.6, height: 0.8, cancelVelocity: false) {
                desired.x = eyeProbe.x
                desired.z = eyeProbe.z
            }
            camPos = mix(camPos, desired, t: min(1, dt * 10))
            var eye = camPos
            if shake > 0 {
                eye.x += sin(shake * 40) * shake * 0.08
                eye.y += cos(shake * 33) * shake * 0.05
            }
            cameraNode.simdPosition = eye
            cameraNode.simdLook(at: look, up: SIMD3(0, 1, 0), localFront: SIMD3(0, 0, -1))
            cameraNode.camera?.fieldOfView = 64
            cameraNode.camera?.zNear = 0.25
        }
    }

    // MARK: - Combat

    private func updateCombat(dt: Float, input: GameInputState) {
        let inTank = controlMode == .tank
        if inTank {
        if isHotDogMode {
            grenadeCharge = 0
            grenadeMarker.isHidden = true
            gunHeat = 0
            gunOverheated = false
            updateMustardStream(dt: dt, firing: input.fire && !isWrecked)
        } else {
            hideMustardStream()
            updateGrenade(dt: dt, input: input)
            tickPlayerGunHeat(dt: dt, firing: input.fire && !gunOverheated)
            zombieCool = max(0, zombieCool - dt)

            if input.fire, fireCooldown <= 0, !gunOverheated {
                fireCooldown = 0.08
                firePlayerShot()
                registerPlayerGunShot()
                shake = max(shake, 0.1)
            }
            if input.zombiePressed, !isWrecked, zombieCharges > 0, zombieCool <= 0 {
                fireZombieShot()
            }
            applyPlayerGunHeatLook()
        }
        } else {
            fireCooldown = max(0, fireCooldown - dt)
            zombieCool = max(0, zombieCool - dt)
            grenadeCharge = 0
            grenadeMarker.isHidden = true
            hideMustardStream()
        }

        for i in projectiles.indices {
            var p = projectiles[i]
            if p.gravity > 0 {
                p.velocity.y -= p.gravity * dt
            }
            let pos = p.node.simdPosition
            let next = pos + p.velocity * dt
            p.node.simdPosition = next
            if p.ignoreHitsFor > 0 {
                p.ignoreHitsFor = max(0, p.ignoreHitsFor - dt)
            } else {
                let rockR: Float
                switch p.kind {
                case .metalCube:
                    // Visual sphere is huge; use a tighter rock probe or balls die on spawn.
                    rockR = 0.35
                case .grenade, .grapeLob, .durianShell, .discoBall, .pinkGlob, .jamBall, .fireball:
                    rockR = 0.45
                case .melonSeed:
                    rockR = 0.28
                default:
                    rockR = 0.18
                }
                if hitsRock(next, radius: rockR) {
                    if p.kind == .grenade {
                        detonateGrenade(at: next, blast: p.blast, power: max(p.damage, 0.01))
                    } else if p.kind == .grapeLob || p.kind == .durianShell {
                        detonateGrapeLob(
                            at: next,
                            blast: p.blast,
                            damage: p.damage,
                            fromPlayer: p.fromPlayer,
                            durianShell: p.kind == .durianShell
                        )
                    } else if p.kind == .fireball {
                        landFireball(at: next, damage: p.damage)
                    } else if p.kind == .pinkGlob {
                        spawnPinkSplat(at: next)
                        spawnHitSpark(at: next)
                    } else if p.kind == .melonSeed {
                        spawnHitSpark(at: next)
                    } else if p.kind == .jamBall {
                        spawnJamSplat(at: next)
                        spawnHitSpark(at: next)
                    } else if p.kind == .metalCube {
                        spawnHitSpark(at: next)
                    } else if p.kind == .discoBall {
                        if !p.fromPlayer {
                            applyDiscoSplash(at: next)
                        }
                        spawnHitSpark(at: next)
                    } else if p.kind == .banana, p.gravity > 0 {
                        // Boulder strike still arms the nuke — a spark-only fizzle never damages the base.
                        let ground = sampler.height(x: next.x, z: next.z)
                        let hit = SIMD3(next.x, max(ground, next.y), next.z)
                        p.node.simdPosition = hit
                        detonateAirstrikeBanana(at: hit, blast: max(6, p.blast))
                    } else {
                        spawnHitSpark(at: next)
                    }
                    p.life = 0
                    projectiles[i] = p
                    continue
                }
            }
            if p.kind == .grenade {
                // Whole banana tumbles toward the target.
                p.node.eulerAngles.x += CGFloat(dt * 14)
                p.node.eulerAngles.y += CGFloat(dt * 11)
                p.node.eulerAngles.z += CGFloat(dt * 7)
                let ground = sampler.height(x: next.x, z: next.z)
                if next.y <= ground + 0.12 {
                    p.node.simdPosition = SIMD3(next.x, ground, next.z)
                    detonateGrenade(at: p.node.simdPosition, blast: p.blast, power: max(p.damage, 0.01))
                    p.life = 0
                }
            } else if p.kind == .grapeLob || p.kind == .durianShell {
                p.node.eulerAngles.x += CGFloat(dt * 8)
                p.node.eulerAngles.z += CGFloat(dt * 6)
                let ground = sampler.height(x: next.x, z: next.z)
                if next.y <= ground + 0.2 {
                    p.node.simdPosition = SIMD3(next.x, ground, next.z)
                    detonateGrapeLob(
                        at: p.node.simdPosition,
                        blast: p.blast,
                        damage: p.damage,
                        fromPlayer: p.fromPlayer,
                        durianShell: p.kind == .durianShell
                    )
                    p.life = 0
                }
            } else if p.kind == .melonSeed {
                p.node.eulerAngles.y += CGFloat(dt * 18)
            } else if p.kind == .fireball {
                p.node.eulerAngles.x += CGFloat(dt * 10)
                p.node.eulerAngles.y += CGFloat(dt * 14)
                let ground = sampler.height(x: next.x, z: next.z)
                if next.y <= ground + 0.25 {
                    let hit = SIMD3(next.x, ground, next.z)
                    p.node.simdPosition = hit
                    landFireball(at: hit, damage: p.damage)
                    p.life = 0
                }
            } else if p.kind == .discoBall {
                // Mirror ball keeps spinning on the way in.
                p.node.eulerAngles.y += CGFloat(dt * 16)
                p.node.eulerAngles.x += CGFloat(dt * 9)
            } else if p.kind == .pinkGlob || p.kind == .jamBall {
                // Funky wobble — stretchy neon / jam blob.
                p.node.eulerAngles.y += CGFloat(dt * 7)
                p.node.eulerAngles.z += CGFloat(dt * 11)
                let wobble = 1 + 0.12 * sin(p.life * 14)
                p.node.scale = SCNVector3(wobble * 1.15, 1 / wobble, wobble)
            } else if p.kind == .metalCube {
                // Slow tumble so the chrome facets catch light.
                p.node.eulerAngles.x += CGFloat(dt * 6)
                p.node.eulerAngles.y += CGFloat(dt * 9)
            } else if p.kind == .zombie {
                p.node.eulerAngles.y += CGFloat(dt * 10)
                if simd_length(p.velocity) > 0.01 {
                    p.node.simdLook(at: next + p.velocity, up: SIMD3(0, 1, 0), localFront: SIMD3(0, 0, 1))
                }
            } else if p.kind == .banana {
                if p.gravity > 0 {
                    // Airstrike nukes tumble on the way down.
                    p.node.eulerAngles.x += CGFloat(dt * 9)
                    p.node.eulerAngles.y += CGFloat(dt * 13)
                    p.node.eulerAngles.z += CGFloat(dt * 7)
                    let ground = sampler.height(x: next.x, z: next.z)
                    if next.y <= ground + 0.15 {
                        let hit = SIMD3(next.x, ground, next.z)
                        p.node.simdPosition = hit
                        detonateAirstrikeBanana(at: hit, blast: max(6, p.blast))
                        p.life = 0
                    }
                } else {
                    if simd_length(p.velocity) > 0.01 {
                        p.node.simdLook(at: next + p.velocity, up: SIMD3(0, 1, 0), localFront: SIMD3(0, 0, 1))
                    }
                    if let curve = p.node.childNode(withName: "bananaCurve", recursively: false) {
                        curve.eulerAngles.z += CGFloat(dt * 10)
                    }
                }
            } else if simd_length(p.velocity) > 0.01 {
                p.node.simdLook(at: next + p.velocity, up: SIMD3(0, 1, 0), localFront: SIMD3(0, 0, 1))
            }
            p.life -= dt
            projectiles[i] = p
        }

        for ui in units.indices where units[ui].alive {
            for pi in projectiles.indices where projectiles[pi].life > 0 && projectiles[pi].fromPlayer {
                // Tail peels always fly to the landing marker / ground — no mid-air unit pops
                // (that made ground lobs early-detonate on tall bases while air drops felt stronger).
                if projectiles[pi].kind == .grenade { continue }
                // Airstrike nukes arm on the ground. The brutalist mothership's hit sphere
                // reaches the drop height, so a hull test was popping them as gun bananas.
                if projectiles[pi].kind == .banana, projectiles[pi].gravity > 0 { continue }
                if projectiles[pi].ignoreHitsFor > 0 { continue }
                // Ally scrap / pack rounds must not eat their own hull on spawn.
                if (projectiles[pi].kind == .metalCube
                    || projectiles[pi].kind == .jamBall
                    || projectiles[pi].kind == .discoBall
                    || projectiles[pi].kind == .laser),
                   units[ui].faction == .friendly
                {
                    continue
                }
                let a = projectiles[pi].node.simdPosition
                let hitCenter = unitHitCenter(units[ui])
                let hitR = unitHitRadius(units[ui], grenade: false)
                var effectiveR = hitR
                if projectiles[pi].fromPlayer, projectiles[pi].kind == .banana, isGiant {
                    effectiveR += MissionConfig.giantBananaHitBonus
                }
                if projectiles[pi].kind == .jamBall {
                    effectiveR = max(effectiveR, MissionConfig.jamBallHitRadius)
                }
                if projectiles[pi].kind == .metalCube {
                    effectiveR = max(effectiveR, MissionConfig.metalCubeHitRadius)
                }
                let ropeHit: Bool
                if projectiles[pi].kind == .laser, projectiles[pi].beamLength > 0.5 {
                    let vel = projectiles[pi].velocity
                    let spd = length(vel)
                    let forward = spd > 0.01 ? vel / spd : SIMD3<Float>(0, 0, 1)
                    let tip = a + forward * projectiles[pi].beamLength
                    let reach = MissionConfig.mothershipLaserHitRadius + effectiveR
                    ropeHit = distancePointToSegment(hitCenter, a, tip) < reach
                } else {
                    ropeHit = distance_squared(a, hitCenter) < effectiveR * effectiveR
                }
                if ropeHit {
                    if projectiles[pi].kind == .zombie {
                        if zombieCanConvert(ui, at: a) {
                            convertUnit(ui)
                        } else {
                            spawnHitSpark(at: a)
                        }
                    } else {
                        var dmg = projectiles[pi].damage > 0
                            ? projectiles[pi].damage
                            : MissionConfig.bananaShotDamage
                        // Bag Bros chrome is built to shred marauder scrap.
                        if projectiles[pi].kind == .metalCube, units[ui].fruit == .marauder {
                            dmg *= MissionConfig.bagBrosMarauderDamageMult
                        }
                        damageUnit(ui, amount: dmg, at: a)
                        if projectiles[pi].kind == .jamBall {
                            spawnJamSplat(at: a)
                        } else if projectiles[pi].kind == .metalCube || projectiles[pi].kind == .laser {
                            spawnHitSpark(at: a)
                        }
                    }
                    projectiles[pi].life = 0
                }
            }
        }

        let tankPos = playerFocusPosition + SIMD3(0, controlMode == .tank ? 0.55 : 0.9, 0)
        let playerHitR: Float = controlMode == .tank ? 1.0 : 0.55
        for pi in projectiles.indices where projectiles[pi].life > 0 && !projectiles[pi].fromPlayer {
            // Pocket caves are safe from overworld bolts.
            if controlMode == .cave { break }
            let bolt = projectiles[pi].node.simdPosition
            let hitR: Float
            switch projectiles[pi].kind {
            case .grapeLob: hitR = MissionConfig.grapeLobHitRadius
            case .durianShell: hitR = MissionConfig.durianShellBlast * 0.35 + 1.2
            case .fireball: hitR = MissionConfig.fireballHitRadius + 1.0
            case .discoBall: hitR = MissionConfig.discoBallHitRadius + 1.0
            case .pinkGlob: hitR = MissionConfig.pinkGlobHitRadius + 1.1
            case .melonSeed: hitR = MissionConfig.melonSeedHitRadius + 1.0
            default: hitR = 1.4 * playerHitR
            }
            if !isWrecked, distance_squared(bolt, tankPos) < hitR * hitR {
                let dmg = projectiles[pi].damage > 0 ? projectiles[pi].damage : MissionConfig.boltDamage
                if projectiles[pi].kind == .grapeLob || projectiles[pi].kind == .durianShell {
                    detonateGrapeLob(
                        at: bolt,
                        blast: projectiles[pi].blast,
                        damage: dmg,
                        fromPlayer: false,
                        durianShell: projectiles[pi].kind == .durianShell
                    )
                } else if projectiles[pi].kind == .fireball {
                    landFireball(at: bolt, damage: dmg)
                } else {
                    applyPlayerDamage(dmg)
                    if projectiles[pi].kind == .discoBall
                        || projectiles[pi].kind == .pinkGlob
                        || projectiles[pi].kind == .melonSeed
                    {
                        spawnHitSpark(at: bolt)
                        if projectiles[pi].kind == .pinkGlob {
                            spawnPinkSplat(at: bolt)
                        }
                        shake = max(
                            shake,
                            projectiles[pi].kind == .pinkGlob
                                ? 0.4
                                : (projectiles[pi].kind == .melonSeed ? 0.32 : 0.35)
                        )
                    }
                }
                projectiles[pi].life = 0
                continue
            }
            // Enemy bolts / lobs can chip the friendly recycler (and allies).
            // THE BOMB shrugs them off — spark and eat the bolt, no hull damage.
            for ui in units.indices where units[ui].alive && units[ui].faction == .friendly {
                let c = unitHitCenter(units[ui])
                let lobbed = projectiles[pi].kind == .grapeLob || projectiles[pi].kind == .durianShell
                let r = unitHitRadius(units[ui], grenade: lobbed)
                if distance_squared(bolt, c) < r * r {
                    let dmg = projectiles[pi].damage > 0 ? projectiles[pi].damage : MissionConfig.boltDamage
                    if units[ui].isTheBomb {
                        spawnHitSpark(at: bolt)
                    } else if lobbed {
                        detonateGrapeLob(
                            at: bolt,
                            blast: projectiles[pi].blast,
                            damage: dmg,
                            fromPlayer: false,
                            durianShell: projectiles[pi].kind == .durianShell
                        )
                    } else {
                        units[ui].health -= dmg * (units[ui].role == .recycler ? 0.85 : 1)
                        noteWingPeonHit(units[ui])
                        spawnHitSpark(at: bolt)
                        if units[ui].health <= 0 {
                            killUnit(ui)
                        }
                    }
                    projectiles[pi].life = 0
                    break
                }
            }
        }

        for p in projectiles where p.life <= 0 {
            p.node.removeFromParentNode()
        }
        projectiles.removeAll { $0.life <= 0 }
    }

    private func unitHitCenter(_ u: UnitState) -> SIMD3<Float> {
        // Bag Bros–scale scrap (marauder / bomb) — aim at the real mesh, not a tiny pad-tank nub.
        if u.isTheBomb || u.fruit == .marauder {
            return meshHitCenter(u.node)
        }
        let s = max(1, u.baseScale)
        switch u.role {
        case .recycler:
            // Full mesh AABB — Citadel / Palace / Sentinel all track their hull.
            return meshHitCenter(u.node)
        case .tower:
            // Midpoint of the whole mesh so the full turret is shootable.
            return meshHitCenter(u.node)
        case .hover:
            return u.node.simdPosition + SIMD3(0, 0.45 * s, 0)
        case .tank:
            return u.node.simdPosition + SIMD3(0, 0.7 * s, 0)
        }
    }

    private func unitHitRadius(_ u: UnitState, grenade: Bool) -> Float {
        if u.isTheBomb || u.fruit == .marauder {
            let r = unitBodyRadius(u) * (u.fruit == .marauder ? 0.95 : 0.9)
            return grenade ? r * 1.15 : r
        }
        let s = max(1, u.baseScale)
        switch u.role {
        case .recycler:
            let r = meshHitRadius(u.node)
            return grenade ? r * 1.1 : r
        case .tower:
            // Cover the full AABB (pink + disco are both huge scaled Meshy guns).
            let r = meshHitRadius(u.node)
            return grenade ? r * 1.12 : r
        case .hover:
            return (grenade ? 1.4 : 1.1) * s
        case .tank:
            return (grenade ? 1.1 : 0.85) * s
        }
    }

    /// Solid footprint for driving collision (larger than gun hit spheres).
    private func unitBodyRadius(_ u: UnitState) -> Float {
        if u.isBagBros || u.isScrapMothership || u.isTheBomb || u.fruit == .marauder {
            let (minB, maxB) = u.node.boundingBox
            let sx = max(0.01, Float(u.node.scale.x))
            let dx = Float(maxB.x - minB.x) * sx
            let dz = Float(maxB.z - minB.z) * sx
            let meshR = 0.42 * max(dx, dz)
            if u.isScrapMothership { return max(3.8, meshR) }
            if u.isTheBomb { return max(3.2, meshR) }
            if u.fruit == .marauder { return max(2.8, meshR) }
            return max(2.4, meshR)
        }
        let s = max(1, u.baseScale)
        switch u.role {
        case .recycler:
            let (minB, maxB) = u.node.boundingBox
            let sx = max(0.01, Float(u.node.scale.x))
            let dx = Float(maxB.x - minB.x) * sx
            let dz = Float(maxB.z - minB.z) * sx
            let meshR = 0.48 * max(dx, dz)
            // Palace / Sentinel stay chunky; Citadel pads follow the smaller hull.
            if u.assaultPad == .skySentinel || u.faction == .friendly {
                return max(12, meshR)
            }
            return max(5.5, meshR)
        case .tower:
            let (minB, maxB) = u.node.boundingBox
            let sx = max(0.01, Float(u.node.scale.x))
            let dx = Float(maxB.x - minB.x) * sx
            let dz = Float(maxB.z - minB.z) * sx
            return max(3.2, 0.45 * max(dx, dz))
        case .hover:
            return 2.6 * s
        case .tank:
            return 2.4 * s
        }
    }

    /// Ground circle that contains the visible hull. Used so long tanks can't drive through meshes.
    private func refreshDriveFootprints() {
        if driveFootprints.count != units.count {
            driveFootprints = Array(repeating: 0, count: units.count)
        }
        for i in units.indices {
            driveFootprints[i] = units[i].alive ? measuredDriveFootprint(units[i]) : 0
        }
    }

    private func measuredDriveFootprint(_ u: UnitState) -> Float {
        switch u.role {
        case .recycler, .tower:
            return unitBodyRadius(u)
        case .hover, .tank:
            if u.isBagBros || u.isScrapMothership || u.isTheBomb || u.fruit == .marauder {
                return unitBodyRadius(u)
            }
            let (minB, maxB) = u.node.boundingBox
            let sx = max(0.01, Float(u.node.scale.x))
            let sz = max(0.01, Float(u.node.scale.z))
            let dx = abs(Float(maxB.x - minB.x)) * sx
            let dz = abs(Float(maxB.z - minB.z)) * sz
            let meshR = 0.5 * hypot(dx, dz)
            let floorR: Float = (u.role == .hover ? 1.6 : 1.2) * max(1, u.baseScale)
            return max(floorR, meshR)
        }
    }

    private func unitBodyHeight(_ u: UnitState) -> Float {
        if u.isBagBros || u.isScrapMothership || u.isTheBomb || u.fruit == .marauder {
            let (minB, maxB) = u.node.boundingBox
            let sy = max(0.01, Float(u.node.scale.y))
            let h = Float(maxB.y - minB.y) * sy
            if u.isScrapMothership { return max(4.5, h * 0.9) }
            if u.isTheBomb { return max(2.0, h * 0.85) }
            if u.fruit == .marauder { return max(2.4, h * 0.9) }
            return max(2.2, h * 0.9)
        }
        let s = max(1, u.baseScale)
        switch u.role {
        case .recycler:
            let (minB, maxB) = u.node.boundingBox
            let sy = max(0.01, Float(u.node.scale.y))
            let h = Float(maxB.y - minB.y) * sy * 0.95
            if u.assaultPad == .skySentinel || u.faction == .friendly {
                return max(12, h)
            }
            return max(6, h)
        case .tower: return 8
        case .hover: return 2.2 * s
        case .tank: return 2.4 * s
        }
    }

    private func meshHitCenter(_ node: SCNNode) -> SIMD3<Float> {
        let (minB, maxB) = node.boundingBox
        let mid = SIMD3(
            Float(minB.x + maxB.x) * 0.5,
            Float(minB.y + maxB.y) * 0.5,
            Float(minB.z + maxB.z) * 0.5
        )
        return node.simdConvertPosition(mid, to: nil)
    }

    private func meshHitRadius(_ node: SCNNode) -> Float {
        let (minB, maxB) = node.boundingBox
        let sx = max(0.01, Float(node.scale.x))
        let sy = max(0.01, Float(node.scale.y))
        let sz = max(0.01, Float(node.scale.z))
        let dx = Float(maxB.x - minB.x) * sx
        let dy = Float(maxB.y - minB.y) * sy
        let dz = Float(maxB.z - minB.z) * sz
        let halfDiag = 0.5 * sqrt(dx * dx + dy * dy + dz * dz)
        return max(3.5, halfDiag * 0.95)
    }

    private enum DamageSource {
        case gun
        case grenade
        case airstrike
    }

    private func damageUnit(
        _ ui: Int,
        amount: Float,
        at impact: SIMD3<Float>,
        source: DamageSource = .gun
    ) {
        guard units[ui].alive else { return }
        // Don't let friendly fire destroy own recycler / allies from bananas (grenade AOE still can — skip friendlies).
        if units[ui].faction == .friendly { return }

        var amount = amount
        if units[ui].role == .recycler
            || units[ui].role == .tower
        {
            switch source {
            case .gun:
                if units[ui].role == .recycler
                    || units[ui].towerWeapon == .discoBall
                {
                    amount *= MissionConfig.recyclerDamageScale
                }
            case .grenade:
                if units[ui].role == .recycler
                    || units[ui].towerWeapon == .discoBall
                {
                    amount *= MissionConfig.recyclerGrenadeDamageScale
                } else {
                    amount *= MissionConfig.towerGrenadeDamageScale
                }
                if units[ui].assaultPad == .skySentinel {
                    amount *= MissionConfig.sentinelGrenadeDamageScale
                }
            case .airstrike:
                if units[ui].towerWeapon == .discoBall {
                    amount *= MissionConfig.powerTowerAirstrikeDamageScale
                } else if units[ui].role == .recycler {
                    amount *= MissionConfig.recyclerAirstrikeDamageScale
                }
            }
        }
        // Power Tower / Brutalist force field — gun, peel, and airstrike into the mothership.
        if units[ui].role == .recycler,
           units[ui].faction == .enemy,
           let pad = units[ui].assaultPad,
           pad.powerTowerCount > 0
        {
            amount *= recyclerPowerShieldTaken(for: pad)
        }
        // Durian protectors — hard while towers feed them, soft when cold.
        if units[ui].fruit == .durian,
           units[ui].faction == .enemy,
           let pad = units[ui].assaultPad
        {
            amount *= powerTowerAlive(for: pad)
                ? MissionConfig.durianPoweredDamageTaken
                : MissionConfig.durianUnpoweredDamageTaken
        }
        units[ui].health -= amount
        spawnHitSpark(at: impact)
        if units[ui].faction == .enemy {
            alertPadGarrison(home: units[ui].homeXZ)
            if let pad = units[ui].assaultPad {
                unlockSitRep(for: pad)
            }
            if units[ui].role == .recycler {
                refreshNearestRecyclerHUD()
            }
        }
        if units[ui].health <= 0 {
            killUnit(ui)
        }
    }

    /// Flip bolt: other fruit convert on body hit. Durians only convert on the crown dot.
    private func zombieCanConvert(_ ui: Int, at bolt: SIMD3<Float>) -> Bool {
        guard units[ui].alive, units[ui].faction == .enemy else { return false }
        guard units[ui].role == .tank || units[ui].role == .hover else { return false }
        guard units[ui].fruit == .durian else { return true }
        guard let spot = BaseBuilder.durianFlipSpot(on: units[ui].node), !spot.isHidden else {
            return false
        }
        let r = MissionConfig.durianFlipSpotHitRadius
        return distance_squared(bolt, spot.simdWorldPosition) < r * r
    }

    /// Flip an enemy fruit tank/hover onto the player's team — no kill, no scrap.
    private func convertUnit(_ ui: Int) {
        guard units[ui].alive, units[ui].faction == .enemy else { return }
        guard units[ui].role == .tank || units[ui].role == .hover else { return }

        units[ui].faction = .friendly
        units[ui].alerted = true
        units[ui].fireCool = 0
        units[ui].isZombie = true
        units[ui].assaultPad = nil
        // Sentry on the banana — home tracks the player each AI tick.
        let p = units[ui].node.simdPosition
        units[ui].homeXZ = SIMD2(p.x, p.z)
        hostilesAlive = max(0, hostilesAlive - 1)
        // Charge only spends on a successful convert.
        zombieCharges = max(0, zombieCharges - 1)
        zombieCool = MissionConfig.zombieCooldown
        BaseBuilder.hideDurianFlipSpot(on: units[ui].node)
        applyZombieWash(to: units[ui].node)
        spawnHitSpark(at: unitHitCenter(units[ui]))
        shake = max(shake, 0.25)
        bannerOverlay = "ENEMY FLIPPED"
        bannerTimer = 1.6
        score += 15
    }

    /// Unique materials per node — Meshy clones share mats; mutating them greens the whole fleet.
    private func applyZombieWash(to root: SCNNode) {
        let sick = NSColor(calibratedRed: 0.35, green: 0.85, blue: 0.28, alpha: 1)
        let multiply = NSColor(calibratedRed: 0.55, green: 0.95, blue: 0.45, alpha: 1)
        root.enumerateHierarchy { node, _ in
            if node.name == BaseBuilder.durianFlipSpotName
                || node.parent?.name == BaseBuilder.durianFlipSpotName
            {
                return
            }
            guard let geo = node.geometry else { return }
            guard let copyGeo = geo.copy() as? SCNGeometry else { return }
            var mats: [SCNMaterial] = []
            for src in geo.materials {
                guard let mat = src.copy() as? SCNMaterial else { continue }
                mat.multiply.contents = multiply
                mat.emission.contents = sick.withAlphaComponent(0.45)
                mat.emission.intensity = 0.35
                mats.append(mat)
            }
            copyGeo.materials = mats
            node.geometry = copyGeo
        }
    }

    private func alertPadGarrison(home: SIMD2<Float>) {
        for i in units.indices where units[i].alive && units[i].faction == .enemy
            && (units[i].role == .tank || units[i].role == .hover)
        {
            if length(units[i].homeXZ - home) < 1.5 {
                units[i].alerted = true
            }
        }
    }

    private func killUnit(_ ui: Int) {
        guard units[ui].alive else { return }
        // Bail out of a lander if it dies under you.
        if pilotedUnitIndex == ui {
            exitVehicle(force: true)
        }
        units[ui].alive = false
        let origin = unitHitCenter(units[ui])
        let role = units[ui].role
        let fruit = units[ui].fruit
        let wasTheBomb = units[ui].isTheBomb
        let wasMarauder = fruit == .marauder && units[ui].faction == .enemy
        units[ui].node.isHidden = true

        switch role {
        case .tank, .hover:
            if wasTheBomb {
                detonateTheBombDeath(at: origin)
                bannerOverlay = "RIP THE BOMB"
                bannerTimer = 2.2
            } else {
                if let fruit {
                    explodeFruit(fruit, at: origin, heavy: units[ui].isSuper)
                } else {
                    spawnExplosion(at: origin, radius: 3.6 * units[ui].baseScale)
                }
                dropScrap(at: origin, value: units[ui].isSuper ? 40 : 25, count: units[ui].isSuper ? 5 : 3)
                if wasMarauder {
                    // Wave wipe / single kill → reset arm happens in `noteMarauderWaveWipeIfNeeded`.
                    noteMarauderWaveWipeIfNeeded()
                }
                if units[ui].faction == .enemy {
                    hostilesAlive = max(0, hostilesAlive - 1)
                } else {
                    // Under-reticle alert — scrap yard / converted allies / escorts.
                    let name = units[ui].displayName.trimmingCharacters(in: .whitespacesAndNewlines)
                    bannerOverlay = name.isEmpty ? "ALLY DOWN" : "ALLY DOWN — \(name)"
                    bannerTimer = 2.2
                }
            }
        case .tower:
            spawnExplosion(at: origin, radius: 4.5)
            dropScrap(at: origin, value: 20, count: 2)
            if units[ui].towerWeapon == .discoBall, units[ui].faction == .enemy {
                spawnExplosion(at: origin + SIMD3(0, 2, 0), radius: 7)
                // This tower is already marked dead — 0 left means the pad just lost its aura.
                if let pad = units[ui].assaultPad {
                    powerAuraBannerPads.remove(pad.rawValue)
                    if pad == .skySentinel {
                        refreshBrutalistForceField()
                    } else {
                        refreshPowerShieldRing(for: pad)
                    }
                    if powerTowerCountAlive(for: pad) == 0 {
                        bannerOverlay = "TOWERS DOWN: BASE AND ENEMIES WEAKER"
                        bannerTimer = 3.2
                    } else {
                        bannerOverlay = "POWER TOWER DOWN"
                        bannerTimer = 2.4
                    }
                } else {
                    bannerOverlay = "POWER TOWER DOWN"
                    bannerTimer = 2.4
                }
            }
        case .recycler:
            spawnExplosion(at: origin, radius: 12)
            dropScrap(at: origin, value: 100, count: 8)
            if units[ui].faction == .enemy {
                if let pad = units[ui].assaultPad {
                    recyclerPips[pad.rawValue] = false
                    bannerOverlay = pad.destroyedBanner
                    bannerTimer = 2.4
                }
                maybeUnlockSkySentinel()
                refreshNearestRecyclerHUD()
                if recyclersAlive <= 0 {
                    missionState = .won
                    bannerOverlay = MissionConfig.playerWinMessage
                    bannerTimer = 99
                }
                shake = max(shake, 0.8)
            } else {
                missionState = .lost
                loseMessage = MissionConfig.playerRecyclerLostMessage
                shake = max(shake, 0.8)
            }
        }
        shake = max(shake, 0.5)
    }

    private func applyPlayerDamage(_ amount: Float) {
        if isClobbering {
            // CLOBBERIN' TIME — fully invulnerable.
            shake = max(shake, 0.08)
            return
        }
        if shieldTime > 0 {
            // Forcefield eats the hit; knock a little time off as feedback.
            shieldTime = max(0, shieldTime - min(4, amount * 0.35))
            shake = max(shake, 0.15)
            pulseShieldHit()
            return
        }
        health = max(0, health - amount)
        shake = max(shake, 0.4)
        damageFX.flashHit(visual: tankVisual)
        if health <= 0 {
            wreckPlayer()
        }
    }

    private func wreckPlayer() {
        guard !isWrecked else { return }
        clearHotDogMode()
        if controlMode == .cave {
            exitCave(tookLoot: false)
        }
        if controlMode == .onFoot {
            spaceman?.isHidden = true
            tank.simdPosition = parkedTankPos
            let y = sampler.height(x: parkedTankPos.x, z: parkedTankPos.z)
            tank.simdPosition = SIMD3(parkedTankPos.x, y, parkedTankPos.z)
            yaw = parkedTankYaw
            heading = parkedTankYaw
            controlMode = .tank
            vehicleName = "TANK"
            sniperZoomed = false
        }
        if pilotedUnitIndex != nil {
            exitVehicle(force: true)
        }
        isWrecked = true
        shieldTime = 0
        clearShieldVisual()
        clearPillEffects()
        fishShockVibrate = 0
        livesRemaining = max(0, livesRemaining - 1)
        respawnTimer = MissionConfig.respawnDelay
        velocityXZ = .zero
        speed = 0
        grenadeCharge = 0
        grenadeMarker.isHidden = true
        cameraMode = .chase
        tankVisual?.isHidden = false
        damageFX.applyWreck(tank: tank, visual: tankVisual)
        spawnExplosion(at: tank.simdPosition + SIMD3(0, 0.8, 0), radius: 3.2)
        if let peel = tankVisual {
            _ = peel
            dropShortDebris(at: tank.simdPosition + SIMD3(0, 1, 0))
        }
        if homeRecyclerUnit()?.alive != true {
            missionState = .lost
            loseMessage = MissionConfig.playerRecyclerLostMessage
            return
        }
        if livesRemaining <= 0 {
            missionState = .lost
            loseMessage = MissionConfig.playerOutOfLivesMessage
            bannerOverlay = MissionConfig.playerOutOfLivesMessage
            bannerTimer = 4
        }
    }

    private func respawnPlayer() {
        guard missionState == .playing else { return }
        guard livesRemaining > 0 else {
            missionState = .lost
            loseMessage = MissionConfig.playerOutOfLivesMessage
            return
        }
        let spawn = playerSpawn()
        tank.simdPosition = spawn
        yaw = 0
        heading = 0
        gunPitch = 0
        bodyPitch = 0
        bodyRoll = 0
        velocityXZ = .zero
        verticalVelocity = 0
        health = 100
        shieldTime = 0
        clearShieldVisual()
        clearPillEffects()
        isWrecked = false
        gunHeat = 0
        gunOverheated = false
        damageFX.reset(tank: tank, visual: tankVisual)
        camPos = spawn + SIMD3(0, 6, 12)
        tank.isHidden = false
        tank.opacity = 1
        tank.eulerAngles.z = 0
        tank.scale = SCNVector3(1, 1, 1)
    }

    private func dropShortDebris(at origin: SIMD3<Float>) {
        let peel = NSColor(calibratedRed: 1, green: 0.84, blue: 0.12, alpha: 1)
        for _ in 0..<5 {
            let size = debrisRng.nextFloat(in: 0.1 ... 0.22)
            let geo = SCNBox(width: CGFloat(size), height: CGFloat(size * 0.4), length: CGFloat(size * 1.2), chamferRadius: 0.02)
            geo.materials = [chunkMaterial(peel)]
            let node = SCNNode(geometry: geo)
            node.simdPosition = origin
            scene.rootNode.addChildNode(node)
            debris.append(DebrisState(
                node: node,
                velocity: SIMD3(
                    debrisRng.nextFloat(in: -4 ... 4),
                    debrisRng.nextFloat(in: 2 ... 6),
                    debrisRng.nextFloat(in: -4 ... 4)
                ),
                life: 0.7,
                spin: SIMD3(
                    debrisRng.nextFloat(in: -8 ... 8),
                    debrisRng.nextFloat(in: -8 ... 8),
                    debrisRng.nextFloat(in: -6 ... 6)
                )
            ))
        }
    }

    // MARK: - Wing orders

    private func cycleWingMenuCursor(_ delta: Int) {
        let all = WingOrder.allCases
        guard let idx = all.firstIndex(of: wingMenuCursor), !all.isEmpty else { return }
        let next = (idx + delta + all.count) % all.count
        wingMenuCursor = all[next]
    }

    private func confirmWingMenuSelection() {
        wingOrder = wingMenuCursor
        wingMenuOpen = false
        wingOrderEngaged = false
        wingPeonHit = false
        if wingOrder == .regroup {
            bannerOverlay = "WING: REGROUP"
            bannerTimer = 1.6
        }
    }

    /// Friendly tank / hover that follows V-menu orders (not palace furniture or scrap craft).
    private func unitObeysWing(_ u: UnitState) -> Bool {
        guard u.alive, u.faction == .friendly else { return false }
        if u.isBagBros || u.fruit == .bagBros { return false }
        if u.isScrapMothership || u.fruit == .mothership { return false }
        if u.isTheBomb || u.fruit == .theBomb { return false }
        return u.role == .tank || u.role == .hover
    }

    private func noteWingPeonHit(_ u: UnitState) {
        if unitObeysWing(u) {
            wingPeonHit = true
        }
    }

    /// Drop towers/base once this fight's targets are gone. Other pads still have them,
    /// and that used to leave the wing stuck on an order with nothing to shoot.
    /// Scavenge drops when the field is empty or a peon is hit; regroup drops when
    /// every peon has closed on the banana.
    private func refreshWingOrderFallback() {
        guard wingOrder != .units else { return }
        let player = playerFocusPosition
        let reach = MissionConfig.defenseRadius
        switch wingOrder {
        case .units:
            return
        case .towers:
            let near = nearestWingTarget(near: player, radius: reach, order: .towers) != nil
            if near {
                wingOrderEngaged = true
                return
            }
            let anyLeft = units.contains {
                $0.alive && $0.faction == .enemy && $0.role == .tower
            }
            guard wingOrderEngaged || !anyLeft else { return }
        case .base:
            let near = nearestWingTarget(near: player, radius: reach, order: .base) != nil
            if near {
                wingOrderEngaged = true
                return
            }
            let anyLeft = units.contains {
                $0.alive && $0.faction == .enemy && $0.role == .recycler
            }
            guard wingOrderEngaged || !anyLeft else { return }
        case .scavenge:
            guard scrapPickups.isEmpty || wingPeonHit else { return }
        case .regroup:
            let rally: Float = 11
            let stillOut = units.contains { u in
                guard unitObeysWing(u) else { return false }
                let p = u.node.simdPosition
                return length(SIMD2(p.x - player.x, p.z - player.z)) > rally
            }
            guard !stillOut else { return }
        }
        wingOrder = .units
        wingOrderEngaged = false
        wingPeonHit = false
        if !wingMenuOpen {
            wingMenuCursor = .units
        }
        bannerOverlay = "WING: \(WingOrder.units.hudTag)"
        bannerTimer = 1.8
    }

    // MARK: - Scrap yard build

    private func openBuildMenu() {
        buildMenuOpen = true
        buildMenuCraft = .bagBros
        buildMenuFlash = nil
        buildMenuFlashTimer = 0
        velocityXZ = .zero
        speed = 0
        grenadeCharge = 0
        grenadeMarker.isHidden = true
        showBuildMenuShowroom()
    }

    private func closeBuildMenu() {
        buildMenuOpen = false
        buildMenuFlash = nil
        buildMenuFlashTimer = 0
        clearBuildMenuPreview()
    }

    private func flashBuildMenu(_ text: String) {
        buildMenuFlash = text
        buildMenuFlashTimer = 1.6
    }

    /// Bases 1…6 are all down. A pad that never spawned stays locked.
    private func refreshMothershipYardUnlock() {
        let required = AssaultPad.campaignOrder.filter {
            $0.campaignIndex <= MissionConfig.mothershipUnlockCampaignIndex
        }
        guard !required.isEmpty else {
            mothershipYardUnlocked = false
            return
        }
        mothershipYardUnlocked = required.allSatisfy { pad in
            let recyclers = units.filter {
                $0.role == .recycler && $0.faction == .enemy && $0.assaultPad == pad
            }
            return !recyclers.isEmpty && recyclers.allSatisfy { !$0.alive }
        }
    }

    /// Scrap-yard crafts shown in the store. Locked ones stay visible.
    func scrapYardOfferings() -> [ScrapCraftKind] {
        ScrapCraftKind.allCases
    }

    private func cycleBuildMenuSelection(dx: Int, dy: Int) {
        let all = scrapYardOfferings()
        guard !all.isEmpty else { return }
        let cols = ScrapYardLayout.columns
        let rows = ScrapYardLayout.rows
        guard let idx = all.firstIndex(of: buildMenuCraft) else {
            buildMenuCraft = all[0]
            return
        }
        let col = ((idx % cols) + dx + cols) % cols
        let row = ((idx / cols) + dy + rows) % rows
        let next = row * cols + col
        guard all.indices.contains(next) else { return }
        buildMenuCraft = all[next]
    }

    private func liveCount(for craft: ScrapCraftKind) -> Int {
        switch craft {
        case .bagBros:
            return units.filter { $0.alive && $0.isBagBros }.count
        case .theBomb:
            return units.filter { $0.alive && $0.isTheBomb }.count
        case .mothership:
            return units.filter { $0.alive && $0.isScrapMothership }.count
        case .strawberry:
            // Timed pill escorts do not consume scrap slots.
            return units.filter {
                $0.alive && $0.isStrawberryEscort && !$0.isTimedStrawberryEscort
            }.count
        case .raspberry:
            return units.filter { $0.alive && $0.isRaspberryBrigade }.count
        case .lemon:
            return units.filter { $0.alive && $0.isScrapLemon }.count
        }
    }

    private func tryConfirmScrapBuild() {
        refreshMothershipYardUnlock()
        let craft = buildMenuCraft
        if craft == .mothership, !mothershipYardUnlocked {
            flashBuildMenu(MissionConfig.mothershipLockLine)
            return
        }
        if scrapBuildJob != nil {
            flashBuildMenu("FACTORY BUSY")
            return
        }
        if liveCount(for: craft) + craft.packSize > craft.liveCap {
            flashBuildMenu("\(craft.displayName) CAP REACHED")
            return
        }
        guard score >= craft.scrapCost else {
            flashBuildMenu("NEED \(craft.scrapCost) SCRAP")
            return
        }
        score -= craft.scrapCost
        let duration = craft.buildSeconds
        scrapBuildJob = (craft, duration, duration)
        scrapBuildProgress = 0
        scrapBuildLabel = craft.displayName
        closeBuildMenu()
        if isNearBananaHQ() {
            bannerOverlay = "HQ BOOST  \(craft.displayName)"
        } else {
            bannerOverlay = "SUMMONING \(craft.displayName)"
        }
        bannerTimer = 1.8
    }

    private func updateScrapBuild(dt: Float) {
        guard var job = scrapBuildJob else { return }
        // Next to the palace cooks the factory faster for as long as you stay there.
        let rate: Float = isNearBananaHQ() ? MissionConfig.scrapHQBuildSpeedMult : 1
        job.remaining -= dt * rate
        if job.remaining <= 0 {
            scrapBuildJob = nil
            scrapBuildProgress = nil
            scrapBuildLabel = nil
            completeScrapBuild(job.craft)
            return
        }
        scrapBuildJob = job
        scrapBuildProgress = 1 - (job.remaining / max(0.001, job.duration))
        scrapBuildLabel = job.craft.displayName
    }

    private func completeScrapBuild(_ craft: ScrapCraftKind) {
        switch craft {
        case .bagBros:
            spawnBagBrosAlly()
        case .theBomb:
            spawnTheBombAlly()
        case .mothership:
            spawnScrapMothershipAlly()
        case .strawberry:
            spawnScrapStrawberryAlly()
        case .raspberry:
            spawnScrapRaspberryAlly()
        case .lemon:
            spawnScrapLemonAlly()
        }
        scrapReadyLine = craft.readyMessage
        scrapReadyVisible = true
        scrapReadyHalfCyclesLeft = MissionConfig.scrapReadyBlinkCount * 2
        scrapReadyBlinkTimer = MissionConfig.scrapReadyBlinkHalf
        bannerOverlay = craft.readyMessage
        bannerTimer = 1.2
    }

    private func updateScrapReadyBlink(dt: Float) {
        guard scrapReadyHalfCyclesLeft > 0 else {
            if scrapReadyLine != nil {
                scrapReadyLine = nil
                scrapReadyVisible = false
            }
            return
        }
        scrapReadyBlinkTimer -= dt
        guard scrapReadyBlinkTimer <= 0 else { return }
        scrapReadyBlinkTimer = MissionConfig.scrapReadyBlinkHalf
        scrapReadyVisible.toggle()
        scrapReadyHalfCyclesLeft -= 1
        if scrapReadyHalfCyclesLeft <= 0 {
            scrapReadyLine = nil
            scrapReadyVisible = false
        }
    }

    private func spawnBagBrosAlly() {
        let home = BaseBuilder.homeXZ
        let live = units.filter { $0.alive && $0.isBagBros }.count
        let angle = Float(live) * (Float.pi * 2 / max(1, Float(ScrapCraftKind.bagBros.liveCap)))
        let ring = MissionConfig.bagBrosPatrolRadius
        // Always drop on the palace ring — never beside the banana in the field.
        let xz = SIMD2(home.x + cos(angle) * ring, home.y + sin(angle) * ring)
        let before = units.count
        spawnTank(
            kind: .bagBros,
            faction: .friendly,
            at: xz,
            home: home,
            scale: MissionConfig.bagBrosSpawnScale,
            menace: 0
        )
        if units.count > before {
            units[units.count - 1].isBagBros = true
            units[units.count - 1].alerted = true
            units[units.count - 1].heading = atan2(home.x - xz.x, home.y - xz.y)
            units[units.count - 1].displayName = ScrapCraftKind.bagBros.unitDisplayName
            units[units.count - 1].homeXZ = home
        }
        bannerOverlay = "DEFENDING HQ"
        bannerTimer = 1.6
    }

    private func spawnTheBombAlly() {
        let player = tank.simdPosition
        let fwd = Math.forwardXZ(yaw: yaw)
        let ahead = MissionConfig.theBombSpawnAhead
        let xz = SIMD2(
            player.x + fwd.x * ahead,
            player.z + fwd.z * ahead
        )
        let before = units.count
        spawnTank(
            kind: .theBomb,
            faction: .friendly,
            at: xz,
            home: SIMD2(player.x, player.z),
            scale: MissionConfig.theBombSpawnScale,
            menace: 0
        )
        if units.count > before {
            let i = units.count - 1
            units[i].isTheBomb = true
            units[i].bombPower = 1
            units[i].alerted = true
            units[i].heading = yaw
            units[i].displayName = ScrapCraftKind.theBomb.displayName
            units[i].role = .hover
            // Boost out on the centerline; idle band coasts it to a stop in front.
            let launch = MissionConfig.theBombLaunchSpeed
            units[i].moveVel = SIMD2(fwd.x, fwd.z) * launch
        }
    }

    private func spawnScrapMothershipAlly() {
        let player = tank.simdPosition
        let fwd = Math.forwardXZ(yaw: yaw)
        let right = SIMD3(fwd.z, 0, -fwd.x)
        let xz = SIMD2(
            player.x + fwd.x * 18 + right.x * 8,
            player.z + fwd.z * 18 + right.z * 8
        )
        let before = units.count
        spawnTank(
            kind: .mothership,
            faction: .friendly,
            at: xz,
            home: SIMD2(player.x, player.z),
            scale: MissionConfig.mothershipSpawnScale,
            menace: 0
        )
        if units.count > before {
            // Strip pad-base bob / sniper orbs — this is a mobile scrap craft.
            let node = units[units.count - 1].node
            node.removeAllActions()
            node.enumerateHierarchy { child, _ in
                if child.name?.hasPrefix("sniperOrb") == true
                    || child.name == "recyclerTurret"
                {
                    child.removeFromParentNode()
                }
                child.removeAllActions()
            }
            units[units.count - 1].isScrapMothership = true
            units[units.count - 1].alerted = true
            units[units.count - 1].heading = yaw
            units[units.count - 1].displayName = ScrapCraftKind.mothership.displayName
            units[units.count - 1].role = .hover
        }
    }

    /// Scrap fruit 3-pack slots ahead of the banana.
    private func scrapFruitPackSlots() -> [(Float, Float)] {
        [(-7, 12), (0, 15), (7, 12)]
    }

    /// Permanent scrap strawberry pack (not timed — pill clear leaves them alone).
    private func spawnScrapStrawberryAlly() {
        let player = tank.simdPosition
        let fwd = Math.forwardXZ(yaw: yaw)
        let right = SIMD3(fwd.z, 0, -fwd.x)
        let craft = ScrapCraftKind.strawberry
        for slot in scrapFruitPackSlots().prefix(craft.packSize) {
            let xz = SIMD2(
                player.x + fwd.x * slot.1 + right.x * slot.0,
                player.z + fwd.z * slot.1 + right.z * slot.0
            )
            let before = units.count
            spawnTank(
                kind: .strawberry,
                faction: .friendly,
                at: xz,
                home: SIMD2(player.x, player.z),
                scale: MissionConfig.strawberrySpawnScale,
                menace: 0
            )
            if units.count > before {
                units[units.count - 1].isStrawberryEscort = true
                units[units.count - 1].isTimedStrawberryEscort = false
                units[units.count - 1].alerted = true
                units[units.count - 1].heading = yaw
                units[units.count - 1].displayName = craft.unitDisplayName
            }
        }
    }

    /// Raspberry warship pack toward the shared brigade cap.
    private func spawnScrapRaspberryAlly() {
        let player = tank.simdPosition
        let fwd = Math.forwardXZ(yaw: yaw)
        let right = SIMD3(fwd.z, 0, -fwd.x)
        let craft = ScrapCraftKind.raspberry
        for slot in scrapFruitPackSlots().prefix(craft.packSize) {
            let xz = SIMD2(
                player.x + fwd.x * slot.1 + right.x * slot.0,
                player.z + fwd.z * slot.1 + right.z * slot.0
            )
            let before = units.count
            spawnTank(
                kind: .raspberry,
                faction: .friendly,
                at: xz,
                home: SIMD2(player.x, player.z),
                scale: MissionConfig.raspberrySpawnScale,
                menace: 0
            )
            if units.count > before {
                units[units.count - 1].isRaspberryBrigade = true
                units[units.count - 1].alerted = true
                units[units.count - 1].heading = yaw
                units[units.count - 1].displayName = craft.unitDisplayName
            }
        }
    }

    /// Scrap citrus cruiser pack — separate from palace / cave garrison lemons.
    private func spawnScrapLemonAlly() {
        let player = tank.simdPosition
        let fwd = Math.forwardXZ(yaw: yaw)
        let right = SIMD3(fwd.z, 0, -fwd.x)
        let craft = ScrapCraftKind.lemon
        for slot in scrapFruitPackSlots().prefix(craft.packSize) {
            let xz = SIMD2(
                player.x + fwd.x * slot.1 + right.x * slot.0,
                player.z + fwd.z * slot.1 + right.z * slot.0
            )
            let before = units.count
            spawnTank(
                kind: .lemon,
                faction: .friendly,
                at: xz,
                home: SIMD2(player.x, player.z),
                scale: MissionConfig.lemonSpawnScale,
                menace: 0
            )
            if units.count > before {
                units[units.count - 1].isScrapLemon = true
                units[units.count - 1].alerted = true
                units[units.count - 1].heading = yaw
                units[units.count - 1].displayName = craft.unitDisplayName
            }
        }
    }

    private func showBuildMenuShowroom() {
        clearBuildMenuPreview()
        caveShopHiddenWorld.removeAll()
        for child in scene.rootNode.childNodes where child !== cameraNode {
            guard !child.isHidden else { continue }
            child.isHidden = true
            caveShopHiddenWorld.append(child)
        }
        for name in ["sky", "skyNear", "planet", "moon"] {
            if let n = cameraNode.childNode(withName: name, recursively: false), !n.isHidden {
                n.isHidden = true
                caveShopHiddenWorld.append(n)
            }
        }
        scene.background.contents = NSColor.black
        if let cam = cameraNode.camera, caveShopSavedExposure == nil {
            caveShopSavedExposure = (
                adapt: cam.wantsExposureAdaptation,
                minE: cam.minimumExposure,
                maxE: cam.maximumExposure,
                offset: cam.exposureOffset,
                hdr: cam.wantsHDR
            )
            cam.wantsExposureAdaptation = false
            cam.minimumExposure = 0
            cam.maximumExposure = 0
            cam.exposureOffset = 0
        }

        let root = SCNNode()
        root.name = "buildMenuPreviewRoot"

        // Full-frustum black behind corner pedestals (HUD punches the six holes).
        let card = SCNPlane(width: 80, height: 50)
        let cardMat = SCNMaterial()
        cardMat.lightingModel = .constant
        cardMat.diffuse.contents = NSColor.black
        cardMat.isDoubleSided = true
        card.materials = [cardMat]
        let cardNode = SCNNode(geometry: card)
        cardNode.position = SCNVector3(0, 0, -3.4)
        cardNode.categoryBitMask = 0
        root.addChildNode(cardNode)

        let mask = CaveBuilder.shopPrizeLightCategory
        let crafts = scrapYardOfferings()
        let holes = ScrapYardLayout.holes(viewW: hudViewSize.x, viewH: hudViewSize.y)
        let fovY = Float(cameraNode.camera?.fieldOfView ?? 52)
        buildMenuPreviewSpins = []
        for (i, craft) in crafts.enumerated() {
            let fallback = craft.fruitKind
            let craftNode: SCNNode
            if craft.isFruitCraft {
                craftNode = EnemyModelLoader.loadFruit(fallback)
                    ?? FruitTankBuilder.make(fallback, menace: 0)
            } else {
                craftNode = EnemyModelLoader.loadScrapCraft(craft)
                    ?? FruitTankBuilder.make(fallback, menace: 0)
            }
            // Strip citadel/pad extras from scrap mothership preview.
            if craft == .mothership {
                craftNode.enumerateHierarchy { child, _ in
                    if child.name?.hasPrefix("sniperOrb") == true
                        || child.name == "recyclerTurret"
                    {
                        child.removeFromParentNode()
                    }
                    child.removeAllActions()
                }
            }
            if craft == .theBomb {
                quietBuyScreenJets(on: craftNode)
            }
            let holder = SCNNode()
            holder.name = "scrapPedestal\(i)"
            holder.addChildNode(craftNode)
            let (minB, maxB) = holder.boundingBox
            holder.pivot = SCNMatrix4MakeTranslation(
                (minB.x + maxB.x) * 0.5,
                (minB.y + maxB.y) * 0.5,
                (minB.z + maxB.z) * 0.5
            )
            let size = SIMD3(
                Float(maxB.x - minB.x),
                Float(maxB.y - minB.y),
                Float(maxB.z - minB.z)
            )
            let s = scrapPreviewScale(craft: craft, size: size)
            if s > 0.001 {
                holder.scale = SCNVector3(s, s, s)
            }
            let hole = i < holes.count ? holes[i] : ScrapYardLayout.Hole(x: 0, y: 0, w: 1, h: 1)
            let local = ScrapYardLayout.cameraLocal(
                hole: hole,
                viewW: hudViewSize.x,
                viewH: hudViewSize.y,
                fovYDegrees: fovY
            )
            holder.position = SCNVector3(local.x, local.y + craft.previewYOffset, local.z)
            holder.eulerAngles.y = CGFloat(i % 2 == 0 ? 0.55 : -0.55)
            craftNode.enumerateHierarchy { node, _ in
                node.categoryBitMask = mask
            }
            holder.categoryBitMask = mask
            root.addChildNode(holder)
            buildMenuPreviewSpins.append(holder)
        }

        let key = SCNNode()
        key.light = SCNLight()
        key.light?.type = .directional
        key.light?.intensity = 720
        key.light?.color = NSColor(calibratedRed: 1.0, green: 0.96, blue: 0.88, alpha: 1)
        key.light?.categoryBitMask = mask
        key.eulerAngles = SCNVector3(-0.85, 0.55, 0)
        root.addChildNode(key)

        let fill = SCNNode()
        fill.light = SCNLight()
        fill.light?.type = .ambient
        fill.light?.intensity = 180
        fill.light?.color = NSColor(calibratedRed: 0.55, green: 0.55, blue: 0.58, alpha: 1)
        fill.light?.categoryBitMask = mask
        root.addChildNode(fill)

        cameraNode.addChildNode(root)
        buildMenuPreview = root
    }

    /// Bag Bros keeps the front-on fit. THE BOMB and the mothership are sized
    /// so their widest horizontal axis is `previewTarget` pixels on screen.
    private func scrapPreviewScale(craft: ScrapCraftKind, size: SIMD3<Float>) -> Float {
        let front = max(size.x, size.y)
        guard craft == .theBomb || craft == .mothership else {
            return front > 0.01 ? craft.previewTarget / front : 1
        }
        let broad = max(size.x, size.z)
        guard broad > 0.01 else { return 1 }
        let pxPerWorld = scrapPreviewPixelsPerWorldUnit()
        guard pxPerWorld > 0.01 else { return 1 }
        return (craft.previewTarget / pxPerWorld) / broad
    }

    /// Screen pixels per world unit at the showroom models (camera-local z = -3.15).
    private func scrapPreviewPixelsPerWorldUnit() -> Float {
        let viewH = max(480, hudViewSize.y)
        let fovY = Float(cameraNode.camera?.fieldOfView ?? 52) * (.pi / 180)
        let dist: Float = 3.15
        let worldH = 2 * dist * tan(fovY * 0.5)
        return viewH / max(worldH, 0.01)
    }

    private func clearBuildMenuPreview() {
        buildMenuPreview?.removeFromParentNode()
        buildMenuPreview = nil
        buildMenuPreviewSpins = []
        if caveShopPrize == nil {
            for n in caveShopHiddenWorld {
                n.isHidden = false
            }
            caveShopHiddenWorld.removeAll()
            if let saved = caveShopSavedExposure, let cam = cameraNode.camera {
                cam.wantsExposureAdaptation = saved.adapt
                cam.minimumExposure = saved.minE
                cam.maximumExposure = saved.maxE
                cam.exposureOffset = saved.offset
                cam.wantsHDR = saved.hdr
            }
            caveShopSavedExposure = nil
        }
    }

    /// The yard card is a tiny spinning copy. Same jets read as a blown-out glow there.
    private func quietBuyScreenJets(on node: SCNNode) {
        node.enumerateHierarchy { child, _ in
            guard let systems = child.particleSystems, !systems.isEmpty else { return }
            child.removeAllParticleSystems()
            for system in systems {
                guard let copy = system.copy() as? SCNParticleSystem else { continue }
                let fire = child.name == "tireFire"
                copy.birthRate = fire ? 9 : 3
                copy.particleSize *= 0.45
                copy.warmupDuration = 0.08
                child.addParticleSystem(copy)
            }
        }
    }

    private func updateBuildMenuPreview(dt: Float) {
        let rate = CGFloat(MissionConfig.scrapYardSpinRate)
        let crafts = scrapYardOfferings()
        let holes = ScrapYardLayout.holes(viewW: hudViewSize.x, viewH: hudViewSize.y)
        let fovY = Float(cameraNode.camera?.fieldOfView ?? 52)
        for (i, spin) in buildMenuPreviewSpins.enumerated() {
            if i < holes.count {
                let local = ScrapYardLayout.cameraLocal(
                    hole: holes[i],
                    viewW: hudViewSize.x,
                    viewH: hudViewSize.y,
                    fovYDegrees: fovY
                )
                let yOff = i < crafts.count ? crafts[i].previewYOffset : 0
                spin.position = SCNVector3(local.x, local.y + yOff, local.z)
            }
            spin.eulerAngles.y += rate * CGFloat(dt)
        }
    }

    // MARK: - Scrap

    private func dropScrap(at origin: SIMD3<Float>, value: Int, count: Int) {
        let ground = sampler.height(x: origin.x, z: origin.z)
        let per = max(1, value / max(1, count))
        for i in 0..<count {
            let chunk = SCNSphere(radius: 0.28)
            chunk.segmentCount = 8
            let mat = SCNMaterial()
            mat.lightingModel = .physicallyBased
            mat.diffuse.contents = NSColor(calibratedRed: 0.42, green: 0.36, blue: 0.22, alpha: 1)
            mat.metalness.contents = NSNumber(value: 0.45)
            mat.roughness.contents = NSNumber(value: 0.55)
            mat.emission.contents = nil
            chunk.materials = [mat]
            let node = SCNNode(geometry: chunk)
            let ox = debrisRng.nextFloat(in: -2.5 ... 2.5)
            let oz = debrisRng.nextFloat(in: -2.5 ... 2.5)
            node.simdPosition = SIMD3(origin.x + ox, ground + 0.2, origin.z + oz)
            node.scale = SCNVector3(
                debrisRng.nextFloat(in: 0.7 ... 1.3),
                debrisRng.nextFloat(in: 0.45 ... 0.8),
                debrisRng.nextFloat(in: 0.7 ... 1.3)
            )
            node.eulerAngles.y = CGFloat(Float(i) * 0.7)
            scene.rootNode.addChildNode(node)
            scrapPickups.append(ScrapPickup(node: node, value: per))
        }
    }

    private func updateScrap(dt: Float) {
        let p = tank.simdPosition
        for i in scrapPickups.indices.reversed() {
            let s = scrapPickups[i]
            // Bob
            s.node.eulerAngles.y += CGFloat(dt * 1.5)
            let d = length(SIMD2(Float(s.node.position.x) - p.x, Float(s.node.position.z) - p.z))
            if d < MissionConfig.scrapPickupRadius, !isWrecked {
                collectScrap(at: i)
            }
        }
    }

    // MARK: - Land pills + angler fish

    private func clearWorldPickups() {
        for p in pillPickups { p.node.removeFromParentNode() }
        pillPickups.removeAll()
        pillRespawns.removeAll()
        for f in anglerFish { f.node.removeFromParentNode() }
        anglerFish.removeAll()
        for c in croissants { c.node.removeFromParentNode() }
        croissants.removeAll()
        for c in coffeeMakers { c.node.removeFromParentNode() }
        coffeeMakers.removeAll()
        coffeeSpeedEndsAt = 0
        for d in hotDogs { d.node.removeFromParentNode() }
        hotDogs.removeAll()
        clearHotDogMode()
        fishHitCool = 0
        fishShockVibrate = 0
        flySoftLanding = false
        clobberRamCool.removeAll()
        clobberRamHits.removeAll()
        theBombRamCool.removeAll()
        clearStrawberryEscorts()
    }

    private func clearPillEffects() {
        let endingFlight = activePillKind == .fly && !onGround
        activePillKind = nil
        pillEndsAt = 0
        lastPillStatusLine = ""
        croissantFlightActive = false
        tank.scale = SCNVector3(1, 1, 1)
        cameraNode.camera?.wantsDepthOfField = false
        cameraNode.camera?.bloomIntensity = 0
        // Only timed pill berries expire — cave STRAWBERRY FORCE stays for the mission.
        clearTimedStrawberryEscorts()
        clobberRamCool.removeAll()
        clobberRamHits.removeAll()
        clobberHitCount = 0
        // Title / comic cards keep fading on their own clocks.
        if endingFlight {
            flySoftLanding = true
            verticalVelocity = min(max(verticalVelocity, -1.5), 3)
        }
        if pillStatusNode?.parent == nil {
            pillStatusNode = nil
            pillStatusText = nil
        } else {
            pillStatusNode?.isHidden = true
        }
    }

    /// Open map spawn used by fish / flight pills — far from pads / home / caves.
    private func emptyLandXZ(attempts: Int = 80) -> SIMD2<Float>? {
        let half = worldSize * 0.5 - 80
        let padClear = MissionConfig.pillFieldPadClearance
        for _ in 0..<attempts {
            let x = worldPickupRng.nextFloat(in: -half ... half)
            let z = worldPickupRng.nextFloat(in: -half ... half)
            let xz = SIMD2(x, z)
            if length(xz) < 55 { continue }
            if length(xz - BaseBuilder.homeXZ) < padClear { continue }
            var blocked = false
            for pad in AssaultPad.allCases {
                if length(xz - pad.xz) < padClear { blocked = true; break }
            }
            if blocked { continue }
            for site in CaveSite.allCases {
                if length(xz - site.mouthXZ) < 20 { blocked = true; break }
            }
            if blocked { continue }
            return xz
        }
        return nil
    }

    /// Pill ring around a base — usable in a pad fight (not on the disk, not a hike away).
    private func nearBasePillXZ(
        anchor: SIMD2<Float>,
        used: [SIMD2<Float>],
        attempts: Int = 180
    ) -> SIMD2<Float>? {
        let half = worldSize * 0.5 - 80
        let minR = min(MissionConfig.pillNearPadMinR, MissionConfig.pillNearPadMaxR)
        let maxR = max(MissionConfig.pillNearPadMinR, MissionConfig.pillNearPadMaxR)
        // Same as min ring — never closer to any pad (incl. neighbors) than the usable band.
        let padClear = minR
        for _ in 0..<attempts {
            let ang = worldPickupRng.nextFloat(in: 0 ... (.pi * 2))
            let r = worldPickupRng.nextFloat(in: minR ... maxR)
            let xz = SIMD2(anchor.x + cos(ang) * r, anchor.y + sin(ang) * r)
            if abs(xz.x) > half || abs(xz.y) > half { continue }
            if length(xz - BaseBuilder.homeXZ) < padClear { continue }
            var blocked = false
            for pad in AssaultPad.allCases {
                if length(xz - pad.xz) < padClear { blocked = true; break }
            }
            if blocked { continue }
            for site in CaveSite.allCases {
                if length(xz - site.mouthXZ) < 22 { blocked = true; break }
            }
            if blocked { continue }
            // Spread pills apart from each other.
            for other in used {
                if length(xz - other) < 40 { blocked = true; break }
            }
            if blocked { continue }
            return xz
        }
        return nil
    }

    private func spawnPills() {
        // Pad ring: giant / escort / clobber only (never open-field).
        // Open field: flight pills only.
        let padAnchors = AssaultPad.allCases.map(\.xz)
        guard !padAnchors.isEmpty else { return }
        var used: [SIMD2<Float>] = []

        var padBag: [PillKind] = []
        for kind in PillKind.allCases where kind != .fly {
            padBag.append(contentsOf: repeatElement(kind, count: kind.spawnCount))
        }
        for i in stride(from: padBag.count - 1, through: 1, by: -1) {
            let j = Int(worldPickupRng.nextFloat(in: 0 ... Float(i + 1) - 0.001))
            padBag.swapAt(i, max(0, min(i, j)))
        }

        for (i, padXZ) in padAnchors.enumerated() {
            guard i < padBag.count else { break }
            let kind = padBag[i]
            let fallback = padAnchors[Int(worldPickupRng.nextFloat(in: 0 ... Float(padAnchors.count) - 0.001))]
            if let xz = nearBasePillXZ(anchor: padXZ, used: used)
                ?? nearBasePillXZ(anchor: fallback, used: used)
            {
                placePill(kind: kind, at: xz)
                used.append(xz)
            }
        }
        // Leftover pad-bag pills (if more kinds than pads) — still pad-adjacent only.
        for kind in padBag.dropFirst(padAnchors.count) {
            let pick = padAnchors[Int(worldPickupRng.nextFloat(in: 0 ... Float(padAnchors.count) - 0.001))]
            if let xz = nearBasePillXZ(anchor: pick, used: used) {
                placePill(kind: kind, at: xz)
                used.append(xz)
            }
        }

        // Flight pills live out in the fields, away from pads.
        for _ in 0..<PillKind.fly.spawnCount {
            if let xz = emptyLandXZ() {
                placePill(kind: .fly, at: xz)
                used.append(xz)
            }
        }

        if MissionConfig.clobber_test {
            // Right outside home recycler for quick smash testing.
            let home = BaseBuilder.homeXZ
            placePill(kind: .clobber, at: SIMD2(home.x + 16, home.y + 12))
        }
    }

    private func placePill(kind: PillKind, at xz: SIMD2<Float>) {
        let node = WorldPickupLoader.makePill()
        let y = sampler.height(x: xz.x, z: xz.y) + 3.4
        node.simdPosition = SIMD3(xz.x, y, xz.y)
        scene.rootNode.addChildNode(node)
        pillPickups.append(PillPickup(
            node: node,
            kind: kind,
            bobPhase: worldPickupRng.nextFloat(in: 0 ... (.pi * 2)),
            materials: Self.materials(in: node)
        ))
    }

    private static func materials(in node: SCNNode) -> [SCNMaterial] {
        var found: [SCNMaterial] = []
        node.enumerateHierarchy { child, _ in
            if let mats = child.geometry?.materials {
                found.append(contentsOf: mats)
            }
        }
        return found
    }

    private func spawnAnglerFish() {
        for _ in 0..<MissionConfig.anglerFishCount {
            guard let xz = emptyLandXZ() else { continue }
            let node = WorldPickupLoader.makeAnglerFish()
            let hover = worldPickupRng.nextFloat(in: 1.5 ... 2.5)
            let y = sampler.height(x: xz.x, z: xz.y) + hover
            node.simdPosition = SIMD3(xz.x, y, xz.y)
            let heading = worldPickupRng.nextFloat(in: -.pi ... .pi)
            node.eulerAngles.y = CGFloat(heading)
            scene.rootNode.addChildNode(node)
            anglerFish.append(AnglerFish(
                node: node,
                heading: heading,
                turnTimer: worldPickupRng.nextFloat(in: 1.2 ... 3.5),
                speed: worldPickupRng.nextFloat(
                    in: MissionConfig.anglerFishCruiseMin ... MissionConfig.anglerFishCruiseMax
                ),
                phase: worldPickupRng.nextFloat(in: 0 ... (.pi * 2)),
                xz: xz
            ))
        }
    }

    private func updatePills(dt: Float) {
        for i in pillRespawns.indices.reversed() {
            pillRespawns[i].cool -= dt
            if pillRespawns[i].cool <= 0 {
                let kind = pillRespawns[i].kind
                pillRespawns.remove(at: i)
                let used = pillPickups.map { SIMD2(Float($0.node.position.x), Float($0.node.position.z)) }
                let anchors = AssaultPad.allCases.map(\.xz)
                let prefer = anchors[Int(worldPickupRng.nextFloat(in: 0 ... Float(anchors.count) - 0.001))]
                // Flight respawns in open field; everything else stays near pads.
                let xz: SIMD2<Float>?
                if kind == .fly {
                    xz = emptyLandXZ() ?? nearBasePillXZ(anchor: prefer, used: used)
                } else {
                    xz = nearBasePillXZ(anchor: prefer, used: used)
                }
                if let xz {
                    placePill(kind: kind, at: xz)
                } else {
                    pillRespawns.append(PillRespawn(kind: kind, cool: 2))
                }
            }
        }

        let t = missionClock
        let p = tank.simdPosition
        for i in pillPickups.indices.reversed() {
            let pill = pillPickups[i]
            let xz = SIMD2(Float(pill.node.position.x), Float(pill.node.position.z))
            let dx = xz.x - p.x
            let dz = xz.y - p.z
            let d = length(SIMD2(dx, dz))
            if propNearPlayer(xz) {
                let bob = sin(t * 2.1 + pill.bobPhase) * 0.55
                let ground = sampler.height(x: xz.x, z: xz.y)
                pill.node.position.y = CGFloat(ground + 3.4 + bob)
                pill.node.eulerAngles.y += CGFloat(dt * 1.6)
                let throb = 0.55 + 0.45 * (0.5 + 0.5 * sin(t * 4.2 + pill.bobPhase))
                let pulse = 1.0 + 0.07 * sin(t * 4.2 + pill.bobPhase)
                pill.node.scale = SCNVector3(pulse, pulse, pulse)
                let emission = CGFloat(throb)
                for mat in pill.materials {
                    mat.emission.intensity = emission
                }
            }

            guard controlMode == .tank, !isWrecked, d < MissionConfig.pillPickupRadius else { continue }
            applyPillEffect(pill.kind)
            pill.node.removeFromParentNode()
            pillPickups.remove(at: i)
            // Giant is a one-shot power — only two per Instant Action.
            if pill.kind != .giant {
                pillRespawns.append(PillRespawn(kind: pill.kind, cool: MissionConfig.pillRespawnDelay))
            }
        }
    }

    private func tickPillTimers(dt: Float) {
        _ = dt
        guard activePillKind != nil, pillEndsAt > 0 else {
            if activePillKind != nil { clearPillEffects() }
            return
        }
        if MissionConfig.clobber_test, activePillKind == .clobber {
            // Endless while clobber_test is on.
            return
        }
        if pillTimeRemaining <= 0 {
            clearPillEffects()
            return
        }
        // Keep giant scale latched while active.
        if activePillKind == .giant, abs(tank.scale.x - 3) > 0.01 {
            tank.scale = SCNVector3(3, 3, 3)
        }
    }

    private func applyPillEffect(_ kind: PillKind) {
        clearHotDogMode()
        clearPillEffects()
        activePillKind = kind
        let duration: Float
        if kind == .clobber, MissionConfig.clobber_test {
            duration = 1_000_000
        } else if kind == .clobber {
            duration = MissionConfig.clobberDuration
        } else {
            duration = MissionConfig.pillEffectDuration
        }
        pillEndsAt = CACurrentMediaTime() + TimeInterval(duration)
        switch kind {
        case .giant:
            tank.scale = SCNVector3(3, 3, 3)
        case .fly:
            jetFuel = MissionConfig.jetFuelMax
            // Pop up so FLIGHT is obvious immediately.
            verticalVelocity = max(verticalVelocity, 10)
            onGround = false
        case .escort:
            // Timed pack — stacks on top of any permanent cave strawberries.
            spawnStrawberryEscorts(timed: true, count: MissionConfig.strawberryEscortCount)
        case .clobber:
            clobberRamCool.removeAll()
            clobberRamHits.removeAll()
            clobberHitCount = 0
            // Always — not gated on clobber_test.
            clobberTitleBornAt = CACurrentMediaTime()
            shake = max(shake, 0.45)
        }
        ensurePillStatusLabel()
        if kind != .clobber {
            bannerOverlay = kind.banner
            bannerTimer = 1.4
        } else {
            // Big slam title owns the screen; skip the tiny peel banner.
            bannerOverlay = nil
            bannerTimer = 0
        }
        shake = max(shake, 0.2)
    }

    private var isGiant: Bool { activePillKind == .giant && pillTimeRemaining > 0 }
    private var isFlyingPill: Bool { activePillKind == .fly && pillTimeRemaining > 0 }
    private var isClobbering: Bool { activePillKind == .clobber && pillTimeRemaining > 0 }
    private var giantScale: Float { isGiant ? 3 : 1 }

    private func updateClobberRam(dt: Float) {
        guard isClobbering, controlMode == .tank, !isWrecked else {
            if !isClobbering {
                clobberRamCool.removeAll()
                clobberRamHits.removeAll()
            }
            return
        }
        clobberComicSpawnedThisTick = false
        for key in clobberRamCool.keys {
            clobberRamCool[key] = max(0, (clobberRamCool[key] ?? 0) - dt)
        }
        // Body-radius contact (not tiny gun hit spheres) — matches solid collision footprint.
        let hullR: Float = 1.45 * giantScale + MissionConfig.clobberRamRadius
        let tankPos = tank.simdPosition
        for ui in units.indices where units[ui].alive && units[ui].faction == .enemy {
            let id = ObjectIdentifier(units[ui].node)
            if (clobberRamCool[id] ?? 0) > 0 { continue }
            let center = unitHitCenter(units[ui])
            let hitR = hullR + unitBodyRadius(units[ui])
            let d = length(SIMD2(center.x - tankPos.x, center.z - tankPos.z))
            let dy = abs(center.y - tankPos.y)
            guard d < hitR, dy < 4.5 * giantScale else { continue }
            clobberRamCool[id] = MissionConfig.clobberRamCool
            damageUnit(ui, amount: MissionConfig.clobberRamDamage, at: center, source: .gun)
            // Knock the victim off the hull — each successive hit on the same unit flings further.
            if units[ui].alive {
                let hits = (clobberRamHits[id] ?? 0) + 1
                clobberRamHits[id] = hits
                let scale = 1 + Float(hits - 1) * MissionConfig.clobberKnockPerHit
                let push = MissionConfig.clobberKnockPush * scale
                let speed = MissionConfig.clobberKnockSpeed * scale
                var p = units[ui].node.simdPosition
                var away = SIMD3(p.x - tankPos.x, 0, p.z - tankPos.z)
                let al = length(away)
                away = al > 0.01 ? away / al : Math.forwardXZ(yaw: yaw)
                p.x += away.x * push
                p.z += away.z * push
                units[ui].node.simdPosition = p
                units[ui].moveVel += SIMD2(away.x, away.z) * speed
            }
            shake = max(shake, 0.55)
            spawnHitSpark(at: center)
            noteClobberHit(at: center)
            let flash = SCNNode(geometry: SCNSphere(radius: 0.55 * CGFloat(giantScale)))
            let mat = SCNMaterial()
            mat.lightingModel = .constant
            let orange = NSColor(calibratedRed: 1.0, green: 0.45, blue: 0.1, alpha: 1)
            mat.diffuse.contents = orange
            mat.emission.contents = orange
            mat.emission.intensity = 1.6
            mat.writesToDepthBuffer = false
            flash.geometry?.materials = [mat]
            flash.simdPosition = center
            flash.castsShadow = false
            scene.rootNode.addChildNode(flash)
            flash.runAction(.sequence([
                .group([.scale(to: 2.2, duration: 0.1), .fadeOut(duration: 0.14)]),
                .removeFromParentNode(),
            ]))
        }
        pruneClobberComics()
    }

    private func noteClobberHit(at world: SIMD3<Float>) {
        _ = world
        clobberHitCount += 1
        // One drive-through can mash several tanks in the same tick — one PNG only.
        guard !clobberComicSpawnedThisTick else { return }
        guard clobberHitCount % MissionConfig.clobberComicEveryNHits == 0 else { return }
        let names = MissionConfig.clobberComicResources
        guard !names.isEmpty else { return }

        pruneClobberComics()
        let now = CACurrentMediaTime()
        let minGap = TimeInterval(MissionConfig.clobberComicMinInterval)
        if minGap > 0, now - clobberComicLastSpawn < minGap { return }

        let maxLive = max(1, MissionConfig.clobberComicMaxConcurrent)
        guard clobberComicBursts.count < maxLive else { return }

        let name = names[Int(worldPickupRng.nextFloat(in: 0 ... Float(names.count) - 0.001))]
        let (nx, ny) = clobberComicNormalizedSpawn()
        clobberComicBursts.append(ClobberComicBurst(
            resourceName: name,
            nx: nx,
            ny: ny,
            bornMedia: now
        ))
        clobberComicLastSpawn = now
        clobberComicSpawnedThisTick = true
    }

    /// Random viewport point that keeps peak-sized cards `clobberComicEdgeInset` from edges.
    private func clobberComicNormalizedSpawn() -> (Float, Float) {
        let inset = Float(MissionConfig.clobberComicEdgeInset)
        let half = Float(MissionConfig.clobberComicPeakWidth) * 0.5
        let pad = inset + half
        let vw = max(pad * 2 + 8, hudViewSize.x)
        let vh = max(pad * 2 + 8, hudViewSize.y)
        let minX = pad
        let maxX = max(minX, vw - pad)
        let minY = pad
        let maxY = max(minY, vh - pad)
        let x = worldPickupRng.nextFloat(in: minX ... maxX)
        let y = worldPickupRng.nextFloat(in: minY ... maxY)
        return (x / vw, y / vh)
    }

    private func pruneClobberComics() {
        let now = CACurrentMediaTime()
        let life = TimeInterval(MissionConfig.clobberComicFadeSeconds)
        clobberComicBursts.removeAll { now - $0.bornMedia >= life }
        // Safety: never exceed the concurrent cap even if something races.
        let maxLive = max(1, MissionConfig.clobberComicMaxConcurrent)
        if clobberComicBursts.count > maxLive {
            clobberComicBursts.removeFirst(clobberComicBursts.count - maxLive)
        }
    }

    /// GIANT BANANA hull crush — step on fruit tanks and they pulp.
    private func updateGiantStomp(dt: Float) {
        guard isGiant, !isClobbering, controlMode == .tank, !isWrecked else { return }
        for key in clobberRamCool.keys {
            clobberRamCool[key] = max(0, (clobberRamCool[key] ?? 0) - dt)
        }
        let stompR = 3.8 * giantScale
        let tankPos = tank.simdPosition
        for ui in units.indices where units[ui].alive && units[ui].faction == .enemy {
            guard units[ui].role == .tank || units[ui].role == .hover else { continue }
            let id = ObjectIdentifier(units[ui].node)
            if (clobberRamCool[id] ?? 0) > 0 { continue }
            let center = unitHitCenter(units[ui])
            let d = length(SIMD2(center.x - tankPos.x, center.z - tankPos.z))
            let dy = abs(center.y - tankPos.y)
            guard d < stompR + unitBodyRadius(units[ui]) * 0.35, dy < 3.2 * giantScale else { continue }
            clobberRamCool[id] = MissionConfig.giantStompCool
            damageUnit(ui, amount: MissionConfig.giantStompDamage, at: center, source: .gun)
            shake = max(shake, 0.4)
            spawnHitSpark(at: center)
        }
    }

    private func clearStrawberryEscorts() {
        // Mission reset — wipe timed and permanent berry tanks.
        for i in units.indices where units[i].isStrawberryEscort && units[i].alive {
            units[i].alive = false
            units[i].node.removeFromParentNode()
            units[i].node.isHidden = true
            units[i].isTimedStrawberryEscort = false
        }
    }

    private func clearTimedStrawberryEscorts() {
        // Keep slots in `units` (index-stable for recyclers); just despawn quietly.
        for i in units.indices where units[i].isTimedStrawberryEscort && units[i].alive {
            units[i].alive = false
            units[i].node.removeFromParentNode()
            units[i].node.isHidden = true
            units[i].isStrawberryEscort = false
            units[i].isTimedStrawberryEscort = false
        }
    }

    /// Pill strawberries only (`timed: true`). Cave berries are raspberries now.
    private func spawnStrawberryEscorts(timed: Bool, count: Int) {
        if timed {
            clearTimedStrawberryEscorts()
        }
        let player = tank.simdPosition
        let fwd = Math.forwardXZ(yaw: yaw)
        let right = SIMD3(fwd.z, 0, -fwd.x)
        // Spawn nearby in a loose pack ahead — then they hunt on their own.
        let slots: [(Float, Float)] = [
            (-8, 10),
            (-4, 14),
            (0, 16),
            (4, 14),
            (8, 10),
            (-10, 6),
            (10, 6),
        ]
        for slot in slots.prefix(max(0, count)) {
            let xz = SIMD2(
                player.x + fwd.x * slot.1 + right.x * slot.0,
                player.z + fwd.z * slot.1 + right.z * slot.0
            )
            let before = units.count
            spawnTank(
                kind: .strawberry,
                faction: .friendly,
                at: xz,
                home: SIMD2(player.x, player.z),
                scale: 1.65, // match little citrus sky cruisers
                menace: 0
            )
            if units.count > before {
                units[units.count - 1].isStrawberryEscort = true
                units[units.count - 1].isTimedStrawberryEscort = timed
                units[units.count - 1].alerted = true
                units[units.count - 1].heading = yaw
            }
        }
    }

    /// Permanent cave RASPBERRY BRIGADE — Meshy warships with purple jam-balls.
    private func spawnRaspberryBrigade(count: Int) {
        let player = tank.simdPosition
        let fwd = Math.forwardXZ(yaw: yaw)
        let right = SIMD3(fwd.z, 0, -fwd.x)
        let slots: [(Float, Float)] = [
            (-7, 12),
            (0, 15),
            (7, 12),
            (-11, 8),
            (11, 8),
        ]
        for slot in slots.prefix(max(0, count)) {
            let xz = SIMD2(
                player.x + fwd.x * slot.1 + right.x * slot.0,
                player.z + fwd.z * slot.1 + right.z * slot.0
            )
            let before = units.count
            spawnTank(
                kind: .raspberry,
                faction: .friendly,
                at: xz,
                home: SIMD2(player.x, player.z),
                scale: 1.9,
                menace: 0
            )
            if units.count > before {
                units[units.count - 1].isRaspberryBrigade = true
                units[units.count - 1].alerted = true
                units[units.count - 1].heading = yaw
                units[units.count - 1].displayName = "RASPBERRY BRIGADE"
            }
        }
    }

    private func ensurePillStatusLabel() {
        guard pillStatusNode == nil else { return }
        let text = SCNText(string: "", extrusionDepth: 0)
        text.font = NSFont.monospacedSystemFont(ofSize: 64, weight: .medium)
        text.flatness = 0.4
        let mat = SCNMaterial()
        mat.lightingModel = .constant
        mat.diffuse.contents = NSColor.white
        mat.emission.contents = NSColor.white
        mat.emission.intensity = 0.35
        mat.isDoubleSided = true
        text.materials = [mat]
        pillStatusText = text

        let node = SCNNode(geometry: text)
        node.name = "pillStatus"
        // SCNText is in point units — shrink to world-readable small type.
        node.scale = SCNVector3(0.004, 0.004, 0.004)
        node.constraints = [SCNBillboardConstraint()]
        node.castsShadow = false
        node.isHidden = true
        scene.rootNode.addChildNode(node)
        pillStatusNode = node
    }

    private func updatePillStatusLabel() {
        // World SCNText is a backup; primary countdown is HUD-projected (real-time).
        guard let line = pillStatusLine, let world = pillStatusWorldPosition else {
            pillStatusNode?.isHidden = true
            lastPillStatusLine = ""
            return
        }
        ensurePillStatusLabel()
        if line != lastPillStatusLine {
            lastPillStatusLine = line
            pillStatusText?.string = line
            if let text = pillStatusText {
                let (minB, maxB) = text.boundingBox
                pillStatusNode?.pivot = SCNMatrix4MakeTranslation(
                    (minB.x + maxB.x) * 0.5,
                    minB.y,
                    minB.z
                )
            }
        }
        pillStatusNode?.simdPosition = world
        // Keep world label hidden — HUD draws the readable countdown.
        pillStatusNode?.isHidden = true
    }

    private func updateAnglerFish(dt: Float) {
        fishHitCool = max(0, fishHitCool - dt)
        let half = worldSize * 0.5 - 24
        let tankPos = tank.simdPosition

        for i in anglerFish.indices {
            var fish = anglerFish[i]
            // Activate from the visible mesh, not a drifted sim position.
            let nodeXZ = SIMD2(fish.node.simdPosition.x, fish.node.simdPosition.z)
            if !propNearPlayer(nodeXZ) {
                fish.xz = nodeXZ
                fish.turnTimer = max(0, fish.turnTimer - dt)
                anglerFish[i] = fish
                continue
            }

            fish.turnTimer -= dt
            if fish.turnTimer <= 0 {
                fish.heading = Math.wrapAngle(
                    fish.heading + worldPickupRng.nextFloat(in: -1.1 ... 1.1)
                )
                fish.turnTimer = worldPickupRng.nextFloat(in: 1.4 ... 3.8)
                fish.speed = worldPickupRng.nextFloat(
                    in: MissionConfig.anglerFishCruiseMin ... MissionConfig.anglerFishCruiseMax
                )
            }

            let fwd = Math.forwardXZ(yaw: fish.heading)
            fish.xz.x += fwd.x * fish.speed * dt
            fish.xz.y += fwd.z * fish.speed * dt

            var bounced = false
            if fish.xz.x > half { fish.xz.x = half; fish.heading = Math.wrapAngle(.pi - fish.heading); bounced = true }
            if fish.xz.x < -half { fish.xz.x = -half; fish.heading = Math.wrapAngle(.pi - fish.heading); bounced = true }
            if fish.xz.y > half { fish.xz.y = half; fish.heading = Math.wrapAngle(-fish.heading); bounced = true }
            if fish.xz.y < -half { fish.xz.y = -half; fish.heading = Math.wrapAngle(-fish.heading); bounced = true }
            if bounced { fish.turnTimer = worldPickupRng.nextFloat(in: 0.8 ... 1.8) }

            fish.phase += dt
            let ground = sampler.height(x: fish.xz.x, z: fish.xz.y)
            let bob = sin(fish.phase * 2.2) * 0.35
            let pos = SIMD3(fish.xz.x, ground + 2.0 + bob, fish.xz.y)
            fish.node.simdPosition = pos
            fish.node.eulerAngles.y = CGFloat(fish.heading)
            fish.node.eulerAngles.z = CGFloat(sin(fish.phase * 1.6) * 0.12)
            if controlMode == .tank, !isWrecked, fishHitCool <= 0 {
                let d = length(SIMD2(pos.x - tankPos.x, pos.z - tankPos.z))
                if d < MissionConfig.anglerFishHitRadius {
                    shockFromFish()
                }
            }
            anglerFish[i] = fish
        }
    }

    private func spawnCroissants() {
        croissants.removeAll()
        for _ in 0..<MissionConfig.croissantCount {
            placeCroissant()
        }
    }

    @discardableResult
    private func placeCroissant() -> Bool {
        guard let xz = emptyLandXZ() else { return false }
        let node = WorldPickupLoader.makeCroissant()
        let hover = worldPickupRng.nextFloat(
            in: MissionConfig.croissantHoverMin ... MissionConfig.croissantHoverMax
        )
        let y = sampler.height(x: xz.x, z: xz.y) + hover
        node.simdPosition = SIMD3(xz.x, y, xz.y)
        let heading = worldPickupRng.nextFloat(in: -.pi ... .pi)
        node.eulerAngles.y = CGFloat(heading)
        scene.rootNode.addChildNode(node)
        croissants.append(CroissantPickup(
            node: node,
            heading: heading,
            turnTimer: worldPickupRng.nextFloat(in: 1.6 ... 4.2),
            speed: worldPickupRng.nextFloat(
                in: MissionConfig.croissantCruiseMin ... MissionConfig.croissantCruiseMax
            ),
            phase: worldPickupRng.nextFloat(in: 0 ... (.pi * 2)),
            hover: hover,
            xz: xz
        ))
        return true
    }

    private func updateCroissants(dt: Float) {
        let half = worldSize * 0.5 - 24
        let tankPos = tank.simdPosition
        var hitIndex: Int?

        for i in croissants.indices {
            var crumb = croissants[i]
            // Activate from the visible mesh. Far sims used to wander while the
            // node stayed put, so nearby croissants looked frozen and uncollectable.
            let nodeXZ = SIMD2(crumb.node.simdPosition.x, crumb.node.simdPosition.z)
            if !propNearPlayer(nodeXZ) {
                crumb.xz = nodeXZ
                crumb.turnTimer = max(0, crumb.turnTimer - dt)
                croissants[i] = crumb
                continue
            }

            crumb.turnTimer -= dt
            if crumb.turnTimer <= 0 {
                crumb.heading = Math.wrapAngle(
                    crumb.heading + worldPickupRng.nextFloat(in: -0.9 ... 0.9)
                )
                crumb.turnTimer = worldPickupRng.nextFloat(in: 1.8 ... 4.5)
                crumb.speed = worldPickupRng.nextFloat(
                    in: MissionConfig.croissantCruiseMin ... MissionConfig.croissantCruiseMax
                )
            }

            let fwd = Math.forwardXZ(yaw: crumb.heading)
            crumb.xz.x += fwd.x * crumb.speed * dt
            crumb.xz.y += fwd.z * crumb.speed * dt

            var bounced = false
            if crumb.xz.x > half { crumb.xz.x = half; crumb.heading = Math.wrapAngle(.pi - crumb.heading); bounced = true }
            if crumb.xz.x < -half { crumb.xz.x = -half; crumb.heading = Math.wrapAngle(.pi - crumb.heading); bounced = true }
            if crumb.xz.y > half { crumb.xz.y = half; crumb.heading = Math.wrapAngle(-crumb.heading); bounced = true }
            if crumb.xz.y < -half { crumb.xz.y = -half; crumb.heading = Math.wrapAngle(-crumb.heading); bounced = true }
            if bounced { crumb.turnTimer = worldPickupRng.nextFloat(in: 1.0 ... 2.2) }

            crumb.phase += dt
            let ground = sampler.height(x: crumb.xz.x, z: crumb.xz.y)
            let bob = sin(crumb.phase * 1.7) * 0.55
            let pos = SIMD3(crumb.xz.x, ground + crumb.hover + bob, crumb.xz.y)
            crumb.node.simdPosition = pos
            crumb.node.eulerAngles.y = CGFloat(crumb.heading + crumb.phase * 0.35)
            crumb.node.eulerAngles.z = CGFloat(sin(crumb.phase * 1.3) * 0.18)
            if hitIndex == nil, controlMode == .tank, !isWrecked,
               distance(pos, tankPos) < MissionConfig.croissantHitRadius * giantScale {
                hitIndex = i
            }
            croissants[i] = crumb
        }

        if let hitIndex {
            collectCroissant(at: hitIndex)
        }
    }

    private func collectCroissant(at index: Int) {
        guard croissants.indices.contains(index) else { return }
        let crumb = croissants.remove(at: index)
        let puffAt = crumb.node.simdPosition
        crumb.node.removeFromParentNode()

        // Same glide FX as the FLIGHT pill — labeled LIGHT AND FLAKEY, never FLIGHT.
        applyPillEffect(.fly)
        croissantFlightActive = true
        pillEndsAt = CACurrentMediaTime() + TimeInterval(MissionConfig.croissantFlightDuration)
        verticalVelocity = max(verticalVelocity, MissionConfig.croissantLaunchImpulse)
        onGround = false
        flySoftLanding = false
        shake = max(shake, 0.35)
        bannerOverlay = "LIGHT AND FLAKEY"
        bannerTimer = 1.8

        // Buttery puff at the snack.
        let gold = NSColor(calibratedRed: 0.95, green: 0.72, blue: 0.28, alpha: 1)
        let puff = SCNNode(geometry: SCNSphere(radius: 1.2))
        let mat = SCNMaterial()
        mat.lightingModel = .constant
        mat.diffuse.contents = gold
        mat.emission.contents = gold
        mat.emission.intensity = 1.1
        mat.writesToDepthBuffer = false
        puff.geometry?.materials = [mat]
        puff.simdPosition = puffAt
        puff.castsShadow = false
        scene.rootNode.addChildNode(puff)
        puff.runAction(.sequence([
            .group([
                .scale(to: 3.2, duration: 0.22),
                .fadeOut(duration: 0.28),
            ]),
            .removeFromParentNode(),
        ]))
    }

    private func spawnCoffeeMakers() {
        coffeeMakers.removeAll()
        for _ in 0..<MissionConfig.coffeeMakerCount {
            placeCoffeeMaker()
        }
    }

    @discardableResult
    private func placeCoffeeMaker() -> Bool {
        guard let xz = emptyLandXZ() else { return false }
        let node = WorldPickupLoader.makeCoffeeMaker()
        let hover = worldPickupRng.nextFloat(
            in: MissionConfig.coffeeMakerHoverMin ... MissionConfig.coffeeMakerHoverMax
        )
        let y = sampler.height(x: xz.x, z: xz.y) + hover
        node.simdPosition = SIMD3(xz.x, y, xz.y)
        node.eulerAngles.y = CGFloat(worldPickupRng.nextFloat(in: -.pi ... .pi))
        scene.rootNode.addChildNode(node)
        coffeeMakers.append(CoffeeMakerPickup(
            node: node,
            phase: worldPickupRng.nextFloat(in: 0 ... (.pi * 2)),
            hover: hover
        ))
        return true
    }

    private func updateCoffeeMakers(dt: Float) {
        let tankPos = tank.simdPosition
        var hitIndex: Int?

        for i in coffeeMakers.indices {
            var pot = coffeeMakers[i]
            pot.phase += dt * MissionConfig.coffeeMakerBobRate
            let xz = SIMD2(pot.node.simdPosition.x, pot.node.simdPosition.z)
            guard propNearPlayer(xz) else {
                coffeeMakers[i] = pot
                continue
            }
            var pos = pot.node.simdPosition
            let ground = sampler.height(x: pos.x, z: pos.z)
            let bob = sin(pot.phase) * MissionConfig.coffeeMakerBobAmp
            pos.y = ground + pot.hover + bob
            pot.node.simdPosition = pos
            // Gentle spin while bopping.
            pot.node.eulerAngles.y += CGFloat(dt * 0.55)
            coffeeMakers[i] = pot

            guard hitIndex == nil, controlMode == .tank, !isWrecked else { continue }
            if distance(pos, tankPos) < MissionConfig.coffeeMakerHitRadius * giantScale {
                hitIndex = i
            }
        }

        if let hitIndex {
            collectCoffeeMaker(at: hitIndex)
        }
    }

    private func collectCoffeeMaker(at index: Int) {
        guard coffeeMakers.indices.contains(index) else { return }
        let pot = coffeeMakers.remove(at: index)
        let puffAt = pot.node.simdPosition
        pot.node.removeFromParentNode()

        coffeeSpeedEndsAt = CACurrentMediaTime() + TimeInterval(MissionConfig.coffeeSpeedDuration)
        shake = max(shake, 0.22)
        bannerOverlay = "BONUS CUP - PRETTY GOOD!"
        bannerTimer = 2.2

        let brew = NSColor(calibratedRed: 0.45, green: 0.22, blue: 0.1, alpha: 1)
        let puff = SCNNode(geometry: SCNSphere(radius: 1.0))
        let mat = SCNMaterial()
        mat.lightingModel = .constant
        mat.diffuse.contents = brew
        mat.emission.contents = brew
        mat.emission.intensity = 1.0
        mat.writesToDepthBuffer = false
        puff.geometry?.materials = [mat]
        puff.simdPosition = puffAt
        puff.castsShadow = false
        scene.rootNode.addChildNode(puff)
        puff.runAction(.sequence([
            .group([
                .scale(to: 2.8, duration: 0.2),
                .fadeOut(duration: 0.26),
            ]),
            .removeFromParentNode(),
        ]))
    }

    private func spawnHotDogs() {
        hotDogs.removeAll()
        for _ in 0..<MissionConfig.hotDogCount {
            placeHotDog()
        }
    }

    @discardableResult
    private func placeHotDog() -> Bool {
        guard let xz = emptyLandXZ() else { return false }
        let node = WorldPickupLoader.makeHotDog()
        let hover = worldPickupRng.nextFloat(
            in: MissionConfig.hotDogHoverMin ... MissionConfig.hotDogHoverMax
        )
        let y = sampler.height(x: xz.x, z: xz.y) + hover
        node.simdPosition = SIMD3(xz.x, y, xz.y)
        node.eulerAngles.y = CGFloat(worldPickupRng.nextFloat(in: -.pi ... .pi))
        scene.rootNode.addChildNode(node)
        hotDogs.append(HotDogPickup(
            node: node,
            phase: worldPickupRng.nextFloat(in: 0 ... (.pi * 2)),
            hover: hover
        ))
        return true
    }

    private func updateHotDogs(dt: Float) {
        let tankPos = tank.simdPosition
        var hitIndex: Int?

        for i in hotDogs.indices {
            var dog = hotDogs[i]
            dog.phase += dt * MissionConfig.hotDogBobRate
            let xz = SIMD2(dog.node.simdPosition.x, dog.node.simdPosition.z)
            guard propNearPlayer(xz) else {
                hotDogs[i] = dog
                continue
            }
            var pos = dog.node.simdPosition
            let ground = sampler.height(x: pos.x, z: pos.z)
            let bob = sin(dog.phase) * MissionConfig.hotDogBobAmp
            pos.y = ground + dog.hover + bob
            dog.node.simdPosition = pos
            dog.node.eulerAngles.y += CGFloat(dt * 0.7)
            hotDogs[i] = dog

            guard hitIndex == nil, controlMode == .tank, !isWrecked, !isHotDogMode else { continue }
            if distance(pos, tankPos) < MissionConfig.hotDogHitRadius * giantScale {
                hitIndex = i
            }
        }

        if let hitIndex {
            collectHotDog(at: hitIndex)
        }
    }

    private func collectHotDog(at index: Int) {
        guard hotDogs.indices.contains(index) else { return }
        let dog = hotDogs.remove(at: index)
        let puffAt = dog.node.simdPosition
        dog.node.removeFromParentNode()
        beginHotDogMode()
        shake = max(shake, 0.3)
        bannerOverlay = "MUSTARD TIME"
        bannerTimer = 2.0

        let mustard = NSColor(calibratedRed: 0.72, green: 0.52, blue: 0.08, alpha: 1)
        let puff = SCNNode(geometry: SCNSphere(radius: 1.1))
        let mat = SCNMaterial()
        mat.lightingModel = .constant
        mat.diffuse.contents = mustard
        mat.emission.contents = mustard
        mat.emission.intensity = 0.85
        mat.writesToDepthBuffer = false
        puff.geometry?.materials = [mat]
        puff.simdPosition = puffAt
        puff.castsShadow = false
        scene.rootNode.addChildNode(puff)
        puff.runAction(.sequence([
            .group([
                .scale(to: 3.0, duration: 0.22),
                .fadeOut(duration: 0.28),
            ]),
            .removeFromParentNode(),
        ]))
    }

    private func tickHotDogMode() {
        guard hotDogEndsAt > 0 else { return }
        if !isHotDogMode {
            clearHotDogMode()
        }
    }

    private func beginHotDogMode() {
        clearPillEffects()
        clearHotDogMode()
        hotDogEndsAt = CACurrentMediaTime() + TimeInterval(MissionConfig.hotDogDuration)
        tank.scale = SCNVector3(1, 1, 1)
        tankVisual?.isHidden = true
        // Rebuild hull every time so nose-forward / tip math can't go stale.
        WorldPickupLoader.invalidateHotDogHullCache()
        let hull = WorldPickupLoader.makeHotDogHull()
        hull.name = "hotDogVisual"
        hull.position = SCNVector3(0, 0, 0)
        tank.addChildNode(hull)
        hotDogVisual = hull

        ensureMustardStream()
        ensureMustardNozzleMarker()
        vehicleName = "HOT DOG"
        mustardHasAim = false
        mustardWavePhase = 0
        mustardPrevYaw = yaw
        mustardRopePoints.removeAll(keepingCapacity: true)
        gunHeat = 0
        gunOverheated = false
        grenadeCharge = 0
        grenadeMarker.isHidden = true
    }

    private func clearHotDogMode() {
        hideMustardStream()
        mustardStreamRoot?.removeFromParentNode()
        mustardStreamRoot = nil
        mustardSegNodes.removeAll()
        mustardRopePoints.removeAll()
        mustardNozzleMarker?.removeFromParentNode()
        mustardNozzleMarker = nil
        hotDogVisual?.removeFromParentNode()
        hotDogVisual = nil
        hotDogEndsAt = 0
        mustardHasAim = false
        if controlMode == .tank, !isWrecked {
            tankVisual?.isHidden = cameraMode == .cockpit
            vehicleName = "TANK"
        }
    }

    private func ensureMustardStream() {
        if mustardStreamRoot != nil { return }
        let root = SCNNode()
        root.name = "mustardStream"
        root.castsShadow = false
        // Darker golden mustard (not neon yellow).
        let mustard = NSColor(calibratedRed: 0.72, green: 0.52, blue: 0.08, alpha: 1)
        let mustardDeep = NSColor(calibratedRed: 0.55, green: 0.38, blue: 0.05, alpha: 1)
        let links = max(8, MissionConfig.mustardStreamSegments)
        mustardSegNodes.removeAll(keepingCapacity: true)
        for i in 0..<links {
            let t = Float(i) / Float(max(1, links - 1))
            // Thinner near the nozzle so it doesn't swallow the bun tip.
            let radius = CGFloat(0.14 + (1 - t) * 0.10)
            let geo = SCNCylinder(radius: radius, height: 1)
            geo.radialSegmentCount = 8
            geo.heightSegmentCount = 1
            let mat = SCNMaterial()
            mat.lightingModel = .constant
            mat.diffuse.contents = i % 2 == 0 ? mustard : mustardDeep
            mat.emission.contents = mustard
            mat.emission.intensity = 0.55
            mat.writesToDepthBuffer = false
            mat.readsFromDepthBuffer = false
            geo.materials = [mat]
            let n = SCNNode(geometry: geo)
            n.castsShadow = false
            n.renderingOrder = 40
            root.addChildNode(n)
            mustardSegNodes.append(n)
        }
        scene.rootNode.addChildNode(root)
        mustardStreamRoot = root
        root.isHidden = true
    }

    private func ensureMustardNozzleMarker() {
        mustardNozzleMarker?.removeFromParentNode()
        guard MissionConfig.mustardShowNozzleMarker else {
            mustardNozzleMarker = nil
            return
        }
        let ball = SCNSphere(radius: 0.28)
        ball.segmentCount = 12
        let mat = SCNMaterial()
        mat.lightingModel = .constant
        mat.diffuse.contents = NSColor(calibratedRed: 1.0, green: 0.2, blue: 0.1, alpha: 1)
        mat.emission.contents = NSColor(calibratedRed: 1.0, green: 0.35, blue: 0.1, alpha: 1)
        mat.emission.intensity = 1.4
        mat.writesToDepthBuffer = false
        ball.materials = [mat]
        let node = SCNNode(geometry: ball)
        node.name = "mustardNozzleMarker"
        node.castsShadow = false
        node.renderingOrder = 50
        scene.rootNode.addChildNode(node)
        mustardNozzleMarker = node
    }

    private func hideMustardStream() {
        mustardStreamRoot?.isHidden = true
    }

    /// Nozzle in world space: ahead of the tank along yaw, at bun front-center height.
    /// Tune with MissionConfig.mustardNoseForward / mustardNoseHeight.
    private func mustardMuzzleWorld() -> SIMD3<Float> {
        let fwd = Math.forwardXZ(yaw: yaw) // (sinYaw, 0, cosYaw)
        let p = tank.simdPosition
        return SIMD3(
            p.x + fwd.x * MissionConfig.mustardNoseForward,
            p.y + MissionConfig.mustardNoseHeight,
            p.z + fwd.z * MissionConfig.mustardNoseForward
        )
    }

    /// Distance from point `p` to segment `a`→`b`.
    private func distancePointToSegment(_ p: SIMD3<Float>, _ a: SIMD3<Float>, _ b: SIMD3<Float>) -> Float {
        let ab = b - a
        let lenSq = length_squared(ab)
        guard lenSq > 1e-6 else { return distance(p, a) }
        let t = Math.clamp(dot(p - a, ab) / lenSq, 0, 1)
        return distance(p, a + ab * t)
    }

    private func updateMustardStream(dt: Float, firing: Bool) {
        ensureMustardStream()
        let origin = mustardMuzzleWorld()
        if let marker = mustardNozzleMarker {
            marker.isHidden = !MissionConfig.mustardShowNozzleMarker
            marker.simdPosition = origin
        }
        guard let root = mustardStreamRoot, !mustardSegNodes.isEmpty else { return }
        guard firing else {
            root.isHidden = true
            mustardHasAim = false
            mustardPrevYaw = yaw
            return
        }
        root.isHidden = false
        mustardWavePhase += dt * MissionConfig.mustardWaveRate

        // Aim from the nozzle toward the reticle — start OUTSIDE the bun so it
        // doesn't clip through the sausage and look like a mid-body muzzle.
        let aimDir = lookAim()
        let rawAim = origin + aimDir * MissionConfig.mustardStreamRange
        let speedXZ = length(velocityXZ)
        let yawRate = abs(yaw - mustardPrevYaw) / max(dt, 1e-4)
        mustardPrevYaw = yaw
        let motion = Math.clamp(speedXZ / 16 + yawRate / 2.8, 0, 1)

        if !mustardHasAim {
            mustardAimSmoothed = rawAim
            mustardHasAim = true
        } else if motion < 0.04 {
            mustardAimSmoothed = rawAim
        } else {
            let blend = min(1, dt * (5 + motion * 4))
            mustardAimSmoothed = mix(mustardAimSmoothed, rawAim, t: blend)
        }

        var to = mustardAimSmoothed - origin
        if length_squared(to) < 0.25 {
            to = aimDir * MissionConfig.mustardStreamRange
        }
        let range = min(MissionConfig.mustardStreamRange, max(8, length(to)))
        let dir = normalize(to)
        let right = length_squared(SIMD3(dir.z, 0, -dir.x)) > 1e-6
            ? normalize(SIMD3(dir.z, 0, -dir.x))
            : SIMD3(1, 0, 0)
        let up = SIMD3<Float>(0, 1, 0)
        let pointCount = mustardSegNodes.count + 1
        mustardRopePoints.removeAll(keepingCapacity: true)
        mustardRopePoints.reserveCapacity(pointCount)
        let waveAmp = MissionConfig.mustardWaveAmp * motion
        for i in 0..<pointCount {
            let t = Float(i) / Float(max(1, pointCount - 1))
            let along = origin + dir * (range * t)
            let wave = waveAmp > 0.01
                ? sin(mustardWavePhase * 1.1 + t * 4.8) * waveAmp * (t * t)
                : 0
            let sway = waveAmp > 0.01
                ? sin(mustardWavePhase * 0.5 + t * 2.0) * waveAmp * 0.3 * t
                : 0
            mustardRopePoints.append(along + right * (wave + sway) + up * (sway * 0.15))
        }

        let dps = MissionConfig.mustardStreamDPS * dt
        var hitUnits = Set<ObjectIdentifier>()
        for i in mustardSegNodes.indices {
            let a = mustardRopePoints[i]
            let b = mustardRopePoints[i + 1]
            let mid = (a + b) * 0.5
            let seg = b - a
            let segLen = max(0.08, length(seg))
            let node = mustardSegNodes[i]
            node.simdPosition = mid
            node.simdLook(at: b, up: up, localFront: SIMD3(0, 1, 0))
            let t = Float(i) / Float(max(1, mustardSegNodes.count - 1))
            let fat: Float = 1.0 - t * 0.25
            node.simdScale = SIMD3(fat, segLen, fat)

            guard dps > 0, t > 0.04 else { continue }
            let hitR = MissionConfig.mustardStreamHitRadius
            for ui in units.indices where units[ui].alive && units[ui].faction == .enemy {
                let id = ObjectIdentifier(units[ui].node)
                if hitUnits.contains(id) { continue }
                let c = unitHitCenter(units[ui])
                let bodyR = unitHitRadius(units[ui], grenade: false)
                if distancePointToSegment(c, a, b) < hitR + bodyR {
                    hitUnits.insert(id)
                    damageUnit(ui, amount: dps, at: c, source: .gun)
                }
            }
        }
        if !hitUnits.isEmpty {
            shake = max(shake, 0.08)
        } else {
            shake = max(shake, 0.03)
        }
    }

    private func shockFromFish() {
        let loss = health / 3
        applyPlayerDamage(loss)
        shake = max(shake, 2.2)
        fishShockVibrate = 0.85
        fishHitCool = MissionConfig.anglerFishHitCool
        bannerOverlay = "ZAPPED"
        bannerTimer = 1.6

        let center = tank.simdPosition + SIMD3(0, 1.6 * giantScale, 0)
        let cyan = NSColor(calibratedRed: 0.45, green: 1.0, blue: 0.95, alpha: 1)
        let white = NSColor(calibratedRed: 0.85, green: 1.0, blue: 1.0, alpha: 1)

        // Big core flash
        let core = SCNNode(geometry: SCNSphere(radius: 1.8 * CGFloat(giantScale)))
        let coreMat = SCNMaterial()
        coreMat.lightingModel = .constant
        coreMat.diffuse.contents = white
        coreMat.emission.contents = cyan
        coreMat.emission.intensity = 2.2
        coreMat.writesToDepthBuffer = false
        core.geometry?.materials = [coreMat]
        core.simdPosition = center
        core.castsShadow = false
        scene.rootNode.addChildNode(core)
        core.runAction(.sequence([
            .group([
                .scale(to: 4.5, duration: 0.16),
                .fadeOut(duration: 0.28),
            ]),
            .removeFromParentNode(),
        ]))

        // Ring of secondary sparks
        for i in 0..<8 {
            let ang = Float(i) * (.pi * 2 / 8)
            let spark = SCNNode(geometry: SCNSphere(radius: 0.45))
            let mat = SCNMaterial()
            mat.lightingModel = .constant
            mat.diffuse.contents = cyan
            mat.emission.contents = cyan
            mat.emission.intensity = 1.8
            mat.writesToDepthBuffer = false
            spark.geometry?.materials = [mat]
            spark.castsShadow = false
            spark.simdPosition = center + SIMD3(cos(ang) * 1.2, 0.2, sin(ang) * 1.2)
            scene.rootNode.addChildNode(spark)
            let outward = SIMD3(cos(ang) * 3.5, 1.8, sin(ang) * 3.5)
            spark.runAction(.sequence([
                .group([
                    .move(by: SCNVector3(outward.x, outward.y, outward.z), duration: 0.28),
                    .scale(to: 0.15, duration: 0.28),
                    .fadeOut(duration: 0.28),
                ]),
                .removeFromParentNode(),
            ]))
        }

        // Vertical lightning bolts
        for _ in 0..<3 {
            let bolt = SCNBox(
                width: 0.12,
                height: CGFloat(3.8 * giantScale),
                length: 0.12,
                chamferRadius: 0
            )
            let bm = SCNMaterial()
            bm.lightingModel = .constant
            bm.diffuse.contents = white
            bm.emission.contents = cyan
            bm.emission.intensity = 2.0
            bm.writesToDepthBuffer = false
            bolt.materials = [bm]
            let node = SCNNode(geometry: bolt)
            node.castsShadow = false
            let jx = worldPickupRng.nextFloat(in: -1.2 ... 1.2)
            let jz = worldPickupRng.nextFloat(in: -1.2 ... 1.2)
            node.simdPosition = center + SIMD3(jx, 1.2 * giantScale, jz)
            node.eulerAngles.z = CGFloat(worldPickupRng.nextFloat(in: -0.25 ... 0.25))
            scene.rootNode.addChildNode(node)
            node.runAction(.sequence([
                .group([
                    .fadeOut(duration: 0.22),
                    .scale(to: 0.2, duration: 0.22),
                ]),
                .removeFromParentNode(),
            ]))
        }
    }

    private func applyScrapPickup(heal: Float) {
        if health < 100 {
            health = min(100, health + heal)
            damageFX.update(health: health, tank: tank, visual: tankVisual, dt: 0, force: true)
        } else {
            // Full hull → blue forcefield, refreshed to 30s.
            grantShield(duration: MissionConfig.shieldDuration)
        }
    }

    private func grantShield(duration: Float) {
        shieldTime = max(shieldTime, duration)
        ensureShieldVisual()
    }

    private func updateShield(dt: Float) {
        guard shieldTime > 0 else {
            clearShieldVisual()
            return
        }
        shieldTime = max(0, shieldTime - dt)
        ensureShieldVisual()
        guard let shield = shieldNode else { return }
        let frac = shieldTime / MissionConfig.shieldDuration
        shield.opacity = CGFloat(0.18 + 0.42 * frac)
        // Soft pulse
        let pulse = 1.0 + 0.04 * sin(Double(shieldTime) * 6)
        shield.scale = SCNVector3(pulse, pulse, pulse)
        if shieldTime <= 0 {
            clearShieldVisual()
        }
    }

    private func ensureShieldVisual() {
        let r: CGFloat = 2.6 * CGFloat(giantScale)
        if shieldNode == nil {
            let sphere = SCNSphere(radius: r)
            sphere.segmentCount = 24
            let mat = SCNMaterial()
            mat.lightingModel = .constant
            let blue = NSColor(calibratedRed: 0.25, green: 0.65, blue: 1.0, alpha: 1)
            mat.diffuse.contents = blue.withAlphaComponent(0.35)
            mat.emission.contents = blue
            mat.emission.intensity = 0.55
            mat.transparency = 0.55
            mat.writesToDepthBuffer = false
            mat.isDoubleSided = true
            sphere.materials = [mat]
            let node = SCNNode(geometry: sphere)
            node.name = "forceShield"
            node.position = SCNVector3(0, 1.1, 0)
            node.castsShadow = false
            tank.addChildNode(node)
            shieldNode = node
        } else if let sphere = shieldNode?.geometry as? SCNSphere, abs(sphere.radius - r) > 0.05 {
            sphere.radius = r
        }
        shieldNode?.isHidden = false
    }

    private func pulseShieldHit() {
        guard let shield = shieldNode else { return }
        shield.runAction(.sequence([
            .group([
                .fadeOpacity(to: 0.85, duration: 0.05),
                .scale(to: 1.12, duration: 0.05),
            ]),
            .group([
                .fadeOpacity(to: CGFloat(0.18 + 0.42 * (shieldTime / MissionConfig.shieldDuration)), duration: 0.15),
                .scale(to: 1.0, duration: 0.15),
            ]),
        ]))
    }

    private func clearShieldVisual() {
        shieldNode?.removeFromParentNode()
        shieldNode = nil
    }

    private func updateGrenade(dt: Float, input: GameInputState) {
        guard grenadeAmmo > 0 else {
            grenadeCharge = 0
            grenadeMarker.isHidden = true
            return
        }
        if input.grenadeHeld {
            if grenadeCharge <= 0 { grenadeCharge = 0.18 }
            grenadeCharge = min(1, grenadeCharge + dt / 1.2)
            if let land = predictGrenadeLanding() {
                grenadeMarker.isHidden = false
                grenadeMarker.simdPosition = land + SIMD3(0, 0.07, 0)
                // Shrink with altitude so air drops preview the weaker blast.
                let s = (0.8 + grenadeCharge * 0.85)
                    * (isGiant ? 1.55 : 1)
                    * grenadeAirPowerScale()
                grenadeMarker.scale = SCNVector3(s, 1, s)
            } else {
                grenadeMarker.isHidden = true
            }
        } else {
            grenadeMarker.isHidden = true
            if input.grenadeReleased, grenadeCharge > 0.02 {
                fireGrenade()
            }
            grenadeCharge = 0
        }
    }

    private func updateAirstrike(dt: Float, input: GameInputState, allowPaint: Bool) {
        if airstrikeDropsLeft > 0 {
            airstrikeDropCool -= dt
            refreshAirstrikeCallsign()
            if airstrikeDropCool <= 0 {
                dropAirstrikeBanana(index: airstrikeDropIndex)
                airstrikeDropIndex += 1
                airstrikeDropsLeft -= 1
                // Stagger the five banana nukes after the inbound wait.
                airstrikeDropCool = airstrikeDropsLeft > 0 ? 0.55 : 0
                if airstrikeDropsLeft <= 0 {
                    airstrikeBannerLife = max(airstrikeBannerLife, 1.2)
                }
                refreshAirstrikeCallsign()
            }
        }

        if let flare = airstrikeFlare {
            flare.eulerAngles.y += CGFloat(dt * 1.4)
            if let glow = flare.childNode(withName: "flareCore", recursively: false) {
                let pulse = 1.0 + 0.12 * sin(Double(flare.eulerAngles.y) * 4)
                glow.scale = SCNVector3(pulse, pulse * 1.2, pulse)
            }
        }

        guard allowPaint else {
            if !input.airstrikeHeld { airstrikeCharge = 0 }
            return
        }

        // Token-limited only — no cooldown refresh.
        let canPaint = airstrikeDropsLeft <= 0 && airstrikeTokens > 0
        if input.airstrikeHeld, canPaint, !input.grenadeHeld {
            airstrikeCharge = min(1, airstrikeCharge + dt / MissionConfig.airstrikeHold)
            if airstrikeCharge >= 1 {
                paintAirstrikeTarget()
                airstrikeCharge = 0
            }
        } else {
            airstrikeCharge = 0
        }
    }

    private func paintAirstrikeTarget() {
        let pos = tank.simdPosition
        // Brutalist Compound force field — any living quarter blocks a nuke on that pad.
        let brutalistXZ = AssaultPad.skySentinel.xz
        let nearBrutalist = length(SIMD2(pos.x - brutalistXZ.x, pos.z - brutalistXZ.y)) < 140
        if nearBrutalist, powerTowerAlive(for: .skySentinel) {
            forceFieldAbortLine = "Force field. Can't see the target. Aborting."
            forceFieldAbortTimer = 3.2
            shake = max(shake, 0.12)
            return
        }

        let ground = sampler.height(x: pos.x, z: pos.z)
        airstrikeTarget = SIMD3(pos.x, ground, pos.z)
        airstrikeFlare?.removeFromParentNode()
        let flare = makeRedGasFlare()
        flare.simdPosition = airstrikeTarget + SIMD3(0, 0.4, 0)
        scene.rootNode.addChildNode(flare)
        airstrikeFlare = flare

        airstrikeCallsign = MissionConfig.airstrikeInboundCallsign
            .replacingOccurrences(of: "{n}", with: "5")
        airstrikeBannerLife = MissionConfig.airstrikeInboundDelay + 4
        airstrikeTokens = max(0, airstrikeTokens - 1)
        airstrikeCool = 0
        airstrikeDropsLeft = MissionConfig.airstrikeBombs
        airstrikeDropIndex = 0
        airstrikeDropCool = MissionConfig.airstrikeInboundDelay
        shake = max(shake, 0.2)
        refreshAirstrikeCallsign()
    }

    private func refreshAirstrikeCallsign() {
        guard airstrikeDropsLeft > 0 else { return }
        if airstrikeDropIndex == 0, airstrikeDropCool > 0 {
            let n = max(1, min(5, Int(ceil(airstrikeDropCool))))
            airstrikeCallsign = MissionConfig.airstrikeInboundCallsign
                .replacingOccurrences(of: "{n}", with: "\(n)")
        } else {
            airstrikeCallsign = "WE'RE COMING IN HOT."
        }
    }

    private func makeRedGasFlare() -> SCNNode {
        let root = SCNNode()
        root.name = "airstrikeFlare"

        let coreGeo = SCNSphere(radius: 1.1)
        let coreMat = SCNMaterial()
        coreMat.lightingModel = .constant
        coreMat.diffuse.contents = NSColor(calibratedRed: 1, green: 0.12, blue: 0.05, alpha: 0.55)
        coreMat.emission.contents = NSColor(calibratedRed: 1, green: 0.2, blue: 0.05, alpha: 1)
        coreMat.emission.intensity = 1.4
        coreMat.transparency = 0.45
        coreMat.writesToDepthBuffer = false
        coreGeo.materials = [coreMat]
        let core = SCNNode(geometry: coreGeo)
        core.name = "flareCore"
        root.addChildNode(core)

        let plumeGeo = SCNCylinder(radius: 0.55, height: 4.2)
        let plumeMat = SCNMaterial()
        plumeMat.lightingModel = .constant
        plumeMat.diffuse.contents = NSColor(calibratedRed: 0.95, green: 0.15, blue: 0.08, alpha: 0.35)
        plumeMat.emission.contents = NSColor(calibratedRed: 1, green: 0.25, blue: 0.05, alpha: 1)
        plumeMat.emission.intensity = 0.9
        plumeMat.transparency = 0.55
        plumeMat.writesToDepthBuffer = false
        plumeGeo.materials = [plumeMat]
        let plume = SCNNode(geometry: plumeGeo)
        plume.position = SCNVector3(0, 2.4, 0)
        root.addChildNode(plume)

        let ringGeo = SCNTorus(ringRadius: 1.6, pipeRadius: 0.12)
        let ringMat = SCNMaterial()
        ringMat.lightingModel = .constant
        ringMat.diffuse.contents = NSColor(calibratedRed: 1, green: 0.3, blue: 0.1, alpha: 0.7)
        ringMat.emission.contents = NSColor(calibratedRed: 1, green: 0.35, blue: 0.1, alpha: 1)
        ringMat.writesToDepthBuffer = false
        ringGeo.materials = [ringMat]
        let ring = SCNNode(geometry: ringGeo)
        ring.position = SCNVector3(0, 0.05, 0)
        root.addChildNode(ring)

        let light = SCNNode()
        light.light = SCNLight()
        light.light?.type = .omni
        light.light?.color = NSColor(calibratedRed: 1, green: 0.2, blue: 0.05, alpha: 1)
        light.light?.intensity = 650
        light.light?.attenuationStartDistance = 2
        light.light?.attenuationEndDistance = 28
        light.position = SCNVector3(0, 1.5, 0)
        root.addChildNode(light)

        return root
    }

    private func dropAirstrikeBanana(index: Int) {
        // Ring the five nukes around the flare so they read as a strike pattern.
        let ang = Float(index) / Float(max(1, MissionConfig.airstrikeBombs)) * (.pi * 2)
        let radius: Float = index == 0 ? 0 : 6.5
        let ox = cos(ang) * radius
        let oz = sin(ang) * radius
        let origin = SIMD3(
            airstrikeTarget.x + ox,
            airstrikeTarget.y + 70,
            airstrikeTarget.z + oz
        )
        // Giant Meshy banana — small-nuke scale; tumble applied in flight.
        let node = BananaShotLoader.make(scale: 22)
        node.simdPosition = origin
        node.eulerAngles = SCNVector3(
            debrisRng.nextFloat(in: 0 ... 6),
            debrisRng.nextFloat(in: 0 ... 6),
            debrisRng.nextFloat(in: 0 ... 6)
        )
        scene.rootNode.addChildNode(node)
        projectiles.append(
            ProjectileState(
                node: node,
                velocity: SIMD3(0, -36, 0),
                life: 6,
                fromPlayer: true,
                kind: .banana,
                gravity: 55,
                blast: MissionConfig.airstrikeBlast,
                damage: 0
            )
        )
        shake = max(shake, 0.25)
    }

    private func detonateAirstrikeBanana(at p: SIMD3<Float>, blast: Float) {
        // Small nuke: fat peel fireball + ground ring.
        spawnExplosion(at: p, radius: blast)
        spawnExplosion(at: p + SIMD3(0, 2.5, 0), radius: blast * 0.55)
        shake = max(shake, 0.85)
        for ui in units.indices where units[ui].alive && units[ui].faction == .enemy {
            let c = unitHitCenter(units[ui])
            // Ground strike — ignore height so tall recyclers don't under-hit.
            let d = length(SIMD2(c.x - p.x, c.z - p.z))
            if d < blast {
                let falloff = 1 - d / blast
                damageUnit(
                    ui,
                    amount: MissionConfig.airstrikeDamageBase + MissionConfig.airstrikeDamageFalloff * falloff,
                    at: p,
                    source: .airstrike
                )
            }
        }
    }

    /// Spent-hull blast: one third of a banana nuke, same ground-plane falloff.
    private func detonateTheBombDeath(at p: SIMD3<Float>) {
        let blast = MissionConfig.theBombDeathBlastRadius
        spawnExplosion(at: p, radius: blast)
        spawnExplosion(at: p + SIMD3(0, 2.4, 0), radius: blast * 0.7)
        let near = length(SIMD2(p.x - tank.simdPosition.x, p.z - tank.simdPosition.z))
        if near < 80 { shake = max(shake, 0.9) }
        for ui in units.indices where units[ui].alive && units[ui].faction == .enemy {
            let c = unitHitCenter(units[ui])
            let d = length(SIMD2(c.x - p.x, c.z - p.z))
            if d < blast {
                let falloff = 1 - d / blast
                damageUnit(
                    ui,
                    amount: MissionConfig.theBombDeathDamageBase
                        + MissionConfig.theBombDeathDamageFalloff * falloff,
                    at: p,
                    source: .airstrike
                )
            }
        }
    }

    private func grenadeMaxRange() -> Float {
        let t = grenadeCharge * grenadeCharge * 0.35 + grenadeCharge * 0.65
        let base = Math.lerp(12, MissionConfig.grenadeMaxRange, t)
        return base * (isGiant ? MissionConfig.giantGrenadeRangeMult : 1)
    }

    private func predictGrenadeLanding() -> SIMD3<Float>? {
        let maxDist = grenadeMaxRange()
        let dir = cameraLookDirection()
        var p = cameraNode.simdPosition
        var prev = p
        let step: Float = 0.7
        var travelled: Float = 0
        while travelled < maxDist {
            prev = p
            p += dir * step
            travelled += step
            let g = sampler.height(x: p.x, z: p.z)
            if p.y <= g {
                let dy = p.y - prev.y
                let t = abs(dy) > 0.0001 ? Math.clamp((g - prev.y) / dy, 0, 1) : 1
                let hit = prev + (p - prev) * t
                return SIMD3(hit.x, g, hit.z)
            }
        }
        let g = sampler.height(x: p.x, z: p.z)
        return SIMD3(p.x, g, p.z)
    }

    /// Peels are ground weapons — blast / damage fall off with hull altitude at release.
    private func grenadeAirPowerScale() -> Float {
        let pos = tank.simdPosition
        let ground = sampler.height(x: pos.x, z: pos.z)
        let alt = max(0, pos.y - ground)
        let full = MissionConfig.grenadeFullPowerAltitude
        if alt <= full { return 1 }
        let weak = max(full + 0.01, MissionConfig.grenadeWeakAltitude)
        let t = Math.clamp((alt - full) / (weak - full), 0, 1)
        return Math.lerp(1, MissionConfig.grenadeAirPowerMin, t)
    }

    private func fireGrenade() {
        guard grenadeAmmo > 0 else { return }
        guard let land = predictGrenadeLanding() else { return }
        grenadeAmmo = max(0, grenadeAmmo - MissionConfig.grenadeAmmoPerVolley)
        let origin: SIMD3<Float>
        if let tail = tank.childNode(withName: "tailMuzzle", recursively: true) {
            origin = tail.simdWorldPosition + SIMD3(0, 0.15 * giantScale, 0)
        } else {
            origin = tank.simdPosition + SIMD3(0, 1.1 * giantScale, 0)
                - Math.forwardXZ(yaw: yaw) * (1.9 * giantScale)
        }

        let to = land - origin
        let horiz = length(SIMD2(to.x, to.z))
        // Slower cruise / longer airtime → readable lob that still hits the marker.
        let cruise: Float = isGiant ? MissionConfig.giantGrenadeCruise : MissionConfig.grenadeCruise
        let maxFlight: Float = isGiant ? MissionConfig.giantGrenadeMaxFlight : MissionConfig.grenadeMaxFlight
        let flight = Math.clamp(horiz / cruise, 0.32, maxFlight)
        let g: Float = 36
        let bombScale = MissionConfig.grenadeBananaScale * giantScale
            * (isGiant ? MissionConfig.giantGrenadeBananaScaleMult : 1)
        let airPower = grenadeAirPowerScale()
        let blast = MissionConfig.grenadeBlast
            * (isGiant ? MissionConfig.giantGrenadeBlastMult : 1)
            * airPower
        let count = max(1, MissionConfig.grenadeBananaCount)
        let mid = Float(count - 1) * 0.5
        let landSpacing: Float = isGiant
            ? MissionConfig.giantGrenadeLandSpacing
            : MissionConfig.grenadeLandSpacing
        let landJitter: Float = isGiant
            ? MissionConfig.giantGrenadeLandJitter
            : MissionConfig.grenadeLandJitter
        let rangeJitterFrac: Float = isGiant
            ? MissionConfig.giantGrenadeRangeJitterFrac
            : MissionConfig.grenadeRangeJitterFrac
        let flightJitter: Float = isGiant
            ? MissionConfig.giantGrenadeFlightJitter
            : MissionConfig.grenadeFlightJitter
        let fwdLen = length(SIMD2(to.x, to.z))
        let fwd = fwdLen > 1e-4
            ? SIMD3(to.x / fwdLen, 0, to.z / fwdLen)
            : Math.forwardXZ(yaw: yaw)
        let rightBase = SIMD3(fwd.z, 0, -fwd.x)

        for i in 0..<count {
            // Uneven fan slots + noise so the volley isn't a perfect rake.
            let slot = Float(i) - mid
            let slotWarp = slot * (0.85 + Float.random(in: 0...0.55))
            let side = slotWarp * landSpacing
                + Float.random(in: -landJitter...landJitter)
            let along = horiz * Float.random(in: -rangeJitterFrac...rangeJitterFrac)
            let landTo = to + rightBase * side + fwd * along
            let bananaFlight = Math.clamp(
                flight + Float.random(in: -flightJitter...flightJitter),
                0.28,
                maxFlight + 0.35
            )
            var vel = SIMD3(landTo.x / bananaFlight, 0, landTo.z / bananaFlight)
            // y(t) = y0 + vy t − ½ g t²  →  land at this banana's flight time.
            vel.y = (landTo.y + 0.5 * g * bananaFlight * bananaFlight) / bananaFlight
            let muzzleSpread: Float = isGiant ? 0.28 * giantScale : 0.18
            let node = BananaShotLoader.make(scale: bombScale)
            node.simdPosition = origin
                + rightBase * (side * 0.12 + Float.random(in: -0.2...0.2) * muzzleSpread)
                + SIMD3(0, Float.random(in: 0...0.12) * giantScale, 0)
            node.eulerAngles.y = CGFloat(Float.random(in: -0.8...0.8))
            scene.rootNode.addChildNode(node)
            projectiles.append(
                ProjectileState(
                    node: node,
                    velocity: vel,
                    life: bananaFlight + 0.35,
                    fromPlayer: true,
                    kind: .grenade,
                    gravity: g,
                    blast: blast,
                    // Reuse damage as air-power scale baked at release.
                    damage: airPower
                )
            )
        }
        shake = max(shake, isGiant ? 0.28 : 0.18)
    }

    private func detonateGrenade(at p: SIMD3<Float>, blast: Float, power: Float = 1) {
        // Collapse the rest of a peel volley so we don't chain-detonate.
        for i in projectiles.indices where projectiles[i].life > 0 && projectiles[i].kind == .grenade {
            if distance_squared(projectiles[i].node.simdPosition, p) < 100 {
                projectiles[i].life = 0
            }
        }
        // Use the baked blast (already altitude-scaled) — don't clamp back up to full power.
        let radius = max(4, blast)
        let power = Math.clamp(power, MissionConfig.grenadeAirPowerMin * 0.5, 1)
        spawnExplosion(at: p, radius: radius)
        shake = max(shake, 0.45 * (0.55 + 0.45 * power))
        for ui in units.indices where units[ui].alive && units[ui].faction == .enemy {
            let b = unitHitCenter(units[ui])
            // Ground peel — ignore height so tall recyclers / high apples don't under-hit.
            let d = length(SIMD2(b.x - p.x, b.z - p.z))
            if d < radius {
                let falloff = 1 - d / radius
                damageUnit(
                    ui,
                    amount: (MissionConfig.grenadeDamageCore + MissionConfig.grenadeDamageFalloff * falloff) * power,
                    at: b,
                    source: .grenade
                )
            }
        }
    }

    private func firePlayerShot() {
        // Prefer gun aim (scaled with giant) so barrel converge matches the reticle.
        let target = gunAimPoint(distance: 70)
        let names = ["muzzleL", "muzzleR"]
        let shotDamage = MissionConfig.bananaShotDamage * (isGiant ? MissionConfig.giantDamageMult : 1)
        for (i, name) in names.enumerated() {
            let muzzle = tank.childNode(withName: name, recursively: true)
            let origin: SIMD3<Float>
            if let muzzle {
                origin = muzzle.simdWorldPosition
            } else {
                let side: Float = (i == 0 ? -0.78 : 0.78) * giantScale
                origin = tank.simdPosition + SIMD3(side, 1.35 * giantScale, 0)
            }
            // Converge both barrels on the reticle aim point (height matches sight).
            var dir = target - origin
            if length_squared(dir) < 0.001 {
                dir = lookAim()
            } else {
                dir = normalize(dir)
            }
            spawnBanana(
                origin: origin + dir * (0.4 * giantScale),
                dir: dir,
                speed: 110,
                life: 1.5,
                fromPlayer: true,
                scale: 0.9 * giantScale,
                damage: shotDamage
            )

            let flash = SCNNode(geometry: SCNSphere(radius: CGFloat(0.14 * giantScale)))
            flash.geometry?.materials = [Self.glow(NSColor(calibratedRed: 1, green: 0.85, blue: 0.2, alpha: 1))]
            flash.simdPosition = origin
            scene.rootNode.addChildNode(flash)
            flash.runAction(.sequence([
                .group([.scale(to: 0.1, duration: 0.06), .fadeOut(duration: 0.06)]),
                .removeFromParentNode(),
            ]))
        }
        nextGunLeft.toggle()
    }

    private func fireZombieShot() {
        let target = sightAimPoint(distance: 70)
        let muzzle = tank.childNode(withName: "muzzleL", recursively: true)
            ?? tank.childNode(withName: "muzzleR", recursively: true)
        let origin: SIMD3<Float>
        if let muzzle {
            origin = muzzle.simdWorldPosition
        } else {
            origin = tank.simdPosition + SIMD3(0, 1.35, 0)
        }
        var dir = target - origin
        if length_squared(dir) < 0.001 {
            dir = cameraLookDirection()
        } else {
            dir = normalize(dir)
        }
        spawnZombieBolt(
            origin: origin + dir * 0.5,
            dir: dir,
            speed: MissionConfig.zombieSpeed,
            life: MissionConfig.zombieLife
        )
        shake = max(shake, 0.12)
        let flash = SCNNode(geometry: SCNSphere(radius: 0.18))
        flash.geometry?.materials = [Self.glow(NSColor(calibratedRed: 0.35, green: 0.95, blue: 0.3, alpha: 1))]
        flash.simdPosition = origin
        scene.rootNode.addChildNode(flash)
        flash.runAction(.sequence([
            .group([.scale(to: 0.15, duration: 0.1), .fadeOut(duration: 0.1)]),
            .removeFromParentNode(),
        ]))
    }

    /// Sick green convert bolt — hits fruit tanks and flips their faction.
    private func spawnZombieBolt(
        origin: SIMD3<Float>,
        dir: SIMD3<Float>,
        speed: Float,
        life: Float
    ) {
        let root = SCNNode()
        let body = SCNSphere(radius: 0.32)
        body.segmentCount = 12
        let mat = SCNMaterial()
        mat.lightingModel = .physicallyBased
        mat.diffuse.contents = NSColor(calibratedRed: 0.25, green: 0.75, blue: 0.2, alpha: 1)
        mat.emission.contents = NSColor(calibratedRed: 0.45, green: 1.0, blue: 0.35, alpha: 1)
        mat.emission.intensity = 0.85
        mat.metalness.contents = NSNumber(value: 0.15)
        mat.roughness.contents = NSNumber(value: 0.4)
        body.materials = [mat]
        root.addChildNode(SCNNode(geometry: body))

        let trail = SCNBox(width: 0.12, height: 0.12, length: 0.9, chamferRadius: 0)
        let trailMat = SCNMaterial()
        trailMat.lightingModel = .constant
        trailMat.diffuse.contents = NSColor(calibratedRed: 0.3, green: 0.9, blue: 0.25, alpha: 0.7)
        trailMat.emission.contents = NSColor(calibratedRed: 0.3, green: 0.9, blue: 0.25, alpha: 1)
        trailMat.emission.intensity = 0.6
        trail.materials = [trailMat]
        let trailNode = SCNNode(geometry: trail)
        trailNode.position = SCNVector3(0, 0, -0.55)
        root.addChildNode(trailNode)

        root.simdPosition = origin
        root.simdLook(at: origin + dir, up: SIMD3(0, 1, 0), localFront: SIMD3(0, 0, 1))
        scene.rootNode.addChildNode(root)
        projectiles.append(
            ProjectileState(
                node: root,
                velocity: dir * speed,
                life: life,
                fromPlayer: true,
                kind: .zombie,
                gravity: 0,
                blast: 0,
                damage: 0
            )
        )
    }

    private func tickPlayerGunHeat(dt: Float, firing: Bool) {
        if gunOverheated {
            gunHeat = max(0, gunHeat - MissionConfig.gunHeatCoolRate * dt)
            if gunHeat <= 0.02 {
                gunHeat = 0
                gunOverheated = false
            }
            return
        }
        if !firing {
            gunHeat = max(0, gunHeat - MissionConfig.gunHeatIdleDrain * dt)
        }
    }

    private func registerPlayerGunShot() {
        gunHeat = min(1, gunHeat + MissionConfig.gunHeatPerShot)
        if gunHeat >= 0.98 {
            gunHeat = 1
            gunOverheated = true
        }
    }

    private func applyPlayerGunHeatLook() {
        let glow: NSColor
        if gunOverheated {
            glow = NSColor(calibratedRed: 1, green: 0.18, blue: 0.05, alpha: 1)
        } else if gunHeat > 0.55 {
            let t = CGFloat((gunHeat - 0.55) / 0.45)
            glow = NSColor(calibratedRed: 1, green: 0.5 - 0.3 * t, blue: 0.08, alpha: 1)
        } else {
            glow = NSColor.black
        }
        for name in ["gunMount", "muzzleL", "muzzleR"] {
            guard let node = tank.childNode(withName: name, recursively: true) else { continue }
            node.enumerateHierarchy { child, _ in
                guard let mats = child.geometry?.materials else { return }
                for mat in mats {
                    mat.emission.contents = glow
                }
            }
        }
    }

    private func spawnBanana(
        origin: SIMD3<Float>,
        dir: SIMD3<Float>,
        speed: Float,
        life: Float,
        fromPlayer: Bool = true,
        scale: Float = 1,
        damage: Float = MissionConfig.bananaShotDamage
    ) {
        let node = BananaShotLoader.make(scale: scale)
        node.simdPosition = origin
        node.simdLook(at: origin + dir, up: SIMD3(0, 1, 0), localFront: SIMD3(0, 0, 1))
        scene.rootNode.addChildNode(node)
        projectiles.append(
            ProjectileState(
                node: node,
                velocity: dir * speed,
                life: life,
                fromPlayer: fromPlayer,
                kind: .banana,
                gravity: 0,
                blast: 0,
                damage: damage
            )
        )
    }

    private func spawnBolt(
        origin: SIMD3<Float>,
        dir: SIMD3<Float>,
        speed: Float,
        life: Float,
        fromPlayer: Bool,
        color: NSColor,
        damage: Float = MissionConfig.boltDamage
    ) {
        let dash = SCNBox(width: 0.07, height: 0.07, length: 1.6, chamferRadius: 0)
        dash.materials = [Self.glow(color)]
        let node = SCNNode(geometry: dash)
        node.simdPosition = origin
        node.simdLook(at: origin + dir, up: SIMD3(0, 1, 0), localFront: SIMD3(0, 0, 1))
        scene.rootNode.addChildNode(node)
        projectiles.append(
            ProjectileState(
                node: node,
                velocity: dir * speed,
                life: life,
                fromPlayer: fromPlayer,
                kind: .bolt,
                gravity: 0,
                blast: 0,
                damage: damage
            )
        )
    }

    /// Fat neon-green tracer from converted fruit tanks — easy to see they are shooting.
    private func spawnZombieAllyBolt(origin: SIMD3<Float>, dir: SIMD3<Float>) {
        let green = NSColor(calibratedRed: 0.25, green: 1.0, blue: 0.2, alpha: 1)
        let dash = SCNBox(width: 0.22, height: 0.22, length: 2.4, chamferRadius: 0.04)
        dash.materials = [Self.glow(green)]
        let node = SCNNode(geometry: dash)
        node.simdPosition = origin
        node.simdLook(at: origin + dir, up: SIMD3(0, 1, 0), localFront: SIMD3(0, 0, 1))
        scene.rootNode.addChildNode(node)

        let tip = SCNSphere(radius: 0.2)
        tip.segmentCount = 8
        tip.materials = [Self.glow(green)]
        let tipNode = SCNNode(geometry: tip)
        tipNode.position = SCNVector3(0, 0, 1.1)
        node.addChildNode(tipNode)

        projectiles.append(
            ProjectileState(
                node: node,
                velocity: dir * 58,
                life: 3.8,
                fromPlayer: true,
                kind: .bolt,
                gravity: 0,
                blast: 0,
                damage: MissionConfig.boltDamage + 2
            )
        )
    }

    /// Red-hot strawberry escort rounds.
    private func spawnHotBerryBolt(origin: SIMD3<Float>, dir: SIMD3<Float>) {
        let hot = NSColor(calibratedRed: 1.0, green: 0.22, blue: 0.05, alpha: 1)
        let core = NSColor(calibratedRed: 1.0, green: 0.75, blue: 0.2, alpha: 1)
        let dash = SCNBox(width: 0.2, height: 0.2, length: 2.6, chamferRadius: 0.05)
        dash.materials = [Self.glow(hot)]
        let node = SCNNode(geometry: dash)
        node.simdPosition = origin
        node.simdLook(at: origin + dir, up: SIMD3(0, 1, 0), localFront: SIMD3(0, 0, 1))
        scene.rootNode.addChildNode(node)

        let tip = SCNSphere(radius: 0.22)
        tip.segmentCount = 8
        tip.materials = [Self.glow(core)]
        let tipNode = SCNNode(geometry: tip)
        tipNode.position = SCNVector3(0, 0, 1.2)
        node.addChildNode(tipNode)

        projectiles.append(
            ProjectileState(
                node: node,
                velocity: dir * 62,
                life: 3.6,
                fromPlayer: true,
                kind: .bolt,
                gravity: 0,
                blast: 0,
                damage: MissionConfig.boltDamage + 4
            )
        )
    }

    /// World muzzle just past a scrap craft's local +Z nose.
    private func scrapCraftMuzzle(
        _ u: UnitState,
        forward: SIMD3<Float>,
        heightFrac: Float,
        nosePad: Float
    ) -> SIMD3<Float> {
        let node = u.node
        let (minB, maxB) = node.boundingBox
        let local = SIMD3(
            Float(minB.x + maxB.x) * 0.5,
            Float(minB.y) + Float(maxB.y - minB.y) * heightFrac,
            Float(maxB.z)
        )
        return node.simdConvertPosition(local, to: nil) + forward * nosePad
    }

    /// Giant chrome spheres from scrap-yard Bag Bros (nose gun).
    private func spawnMetalCube(origin: SIMD3<Float>, dir: SIMD3<Float>) {
        let r = MissionConfig.metalCubeRadius
        let root = SCNNode()
        root.name = "metalCube"

        let ball = SCNSphere(radius: CGFloat(r))
        ball.segmentCount = 20
        let mat = SCNMaterial()
        mat.lightingModel = .physicallyBased
        mat.diffuse.contents = NSColor(calibratedRed: 0.78, green: 0.8, blue: 0.84, alpha: 1)
        mat.metalness.contents = NSNumber(value: 0.88)
        mat.roughness.contents = NSNumber(value: 0.22)
        // Keep them lit without an IBL — pure chrome goes black under lunar key.
        mat.emission.contents = NSColor(calibratedRed: 0.7, green: 0.72, blue: 0.76, alpha: 1)
        mat.emission.intensity = 0.85
        ball.materials = [mat]
        root.addChildNode(SCNNode(geometry: ball))

        let rim = NSColor(calibratedRed: 0.95, green: 0.96, blue: 0.98, alpha: 1)
        for i in 0..<8 {
            let nub = SCNSphere(radius: CGFloat(r * 0.14))
            nub.segmentCount = 8
            let nm = SCNMaterial()
            nm.lightingModel = .constant
            nm.diffuse.contents = rim
            nm.emission.contents = rim
            nm.emission.intensity = 0.85
            nub.materials = [nm]
            let n = SCNNode(geometry: nub)
            let a = Float(i) / 8 * (.pi * 2)
            n.position = SCNVector3(sin(a) * r * 0.85, cos(a * 1.4) * r * 0.45, cos(a) * r * 0.85)
            root.addChildNode(n)
        }

        var shootDir = dir
        if length_squared(shootDir) < 0.001 {
            shootDir = SIMD3(0, 0, 1)
        } else {
            shootDir = normalize(shootDir)
        }
        // Start a hair past the muzzle so the fat sphere clears the nose.
        root.simdPosition = origin + shootDir * (r + 0.25)
        scene.rootNode.addChildNode(root)
        projectiles.append(
            ProjectileState(
                node: root,
                velocity: shootDir * MissionConfig.metalCubeSpeed,
                life: 3.6,
                fromPlayer: true,
                kind: .metalCube,
                gravity: 0,
                blast: 0,
                damage: MissionConfig.metalCubeDamage,
                ignoreHitsFor: 0.2
            )
        )
    }

    /// Purple jam globs from RASPBERRY BRIGADE warships.
    private func spawnPurpleJamBall(origin: SIMD3<Float>, dir: SIMD3<Float>) {
        spawnJamBall(
            origin: origin,
            dir: dir,
            fromPlayer: true,
            speed: MissionConfig.jamBallSpeed
        )
    }

    /// Direct jam ball — ally pack or enemy Citadel turret.
    private func spawnJamBall(
        origin: SIMD3<Float>,
        dir: SIMD3<Float>,
        fromPlayer: Bool,
        speed: Float
    ) {
        let jam = NSColor(calibratedRed: 0.62, green: 0.08, blue: 0.78, alpha: 1)
        let hot = NSColor(calibratedRed: 0.85, green: 0.25, blue: 0.95, alpha: 1)
        let root = SCNNode()
        root.name = "jamBall"

        let core = SCNSphere(radius: 0.38)
        core.segmentCount = 10
        let mat = SCNMaterial()
        mat.lightingModel = .physicallyBased
        mat.diffuse.contents = jam
        mat.emission.contents = hot
        mat.emission.intensity = 1.25
        mat.metalness.contents = NSNumber(value: 0.05)
        mat.roughness.contents = NSNumber(value: 0.4)
        core.materials = [mat]
        let coreNode = SCNNode(geometry: core)
        coreNode.scale = SCNVector3(1.2, 0.9, 1.15)
        root.addChildNode(coreNode)

        for i in 0..<4 {
            let drop = SCNSphere(radius: 0.12)
            drop.segmentCount = 8
            let dm = SCNMaterial()
            dm.lightingModel = .constant
            dm.diffuse.contents = hot
            dm.emission.contents = jam
            dm.emission.intensity = 1.05
            drop.materials = [dm]
            let n = SCNNode(geometry: drop)
            let a = Float(i) / 4 * (.pi * 2)
            n.position = SCNVector3(sin(a) * 0.34, cos(a * 1.7) * 0.2, cos(a) * 0.3)
            n.scale = SCNVector3(0.9, 1.2, 0.9)
            root.addChildNode(n)
        }

        root.simdPosition = origin
        if length_squared(dir) > 0.001 {
            root.simdLook(at: origin + dir, up: SIMD3(0, 1, 0), localFront: SIMD3(0, 0, 1))
        }
        scene.rootNode.addChildNode(root)
        projectiles.append(
            ProjectileState(
                node: root,
                velocity: dir * speed,
                life: 3.4,
                fromPlayer: fromPlayer,
                kind: .jamBall,
                gravity: 0,
                blast: 0,
                damage: MissionConfig.jamBallDamage
            )
        )
    }

    /// Arcing jam blob from Citadel pads (grape-lob physics, jam look/damage).
    private func spawnJamLob(origin: SIMD3<Float>, target: SIMD3<Float>, fromPlayer: Bool) {
        let to = target - origin
        let horiz = length(SIMD2(to.x, to.z))
        let flight = Math.clamp(horiz / MissionConfig.grapeLobSpeed, 0.85, 2.8)
        let g = MissionConfig.grapeLobGravity
        var vel = SIMD3(to.x / flight, 0, to.z / flight)
        vel.y = (to.y + 0.5 * g * flight * flight) / flight

        let jam = NSColor(calibratedRed: 0.62, green: 0.08, blue: 0.78, alpha: 1)
        let hot = NSColor(calibratedRed: 0.85, green: 0.25, blue: 0.95, alpha: 1)
        let root = SCNNode()
        root.name = "jamLob"
        let body = SCNSphere(radius: 0.55)
        body.segmentCount = 14
        let mat = SCNMaterial()
        mat.lightingModel = .physicallyBased
        mat.diffuse.contents = jam
        mat.emission.contents = hot
        mat.emission.intensity = 1.1
        mat.roughness.contents = NSNumber(value: 0.45)
        body.materials = [mat]
        root.addChildNode(SCNNode(geometry: body))

        for i in 0..<5 {
            let drop = SCNSphere(radius: 0.16)
            drop.segmentCount = 8
            let dm = SCNMaterial()
            dm.lightingModel = .constant
            dm.diffuse.contents = hot
            dm.emission.contents = jam
            dm.emission.intensity = 1.0
            drop.materials = [dm]
            let n = SCNNode(geometry: drop)
            let a = Float(i) / 5 * (.pi * 2)
            n.position = SCNVector3(sin(a) * 0.42, cos(a * 1.4) * 0.25, cos(a) * 0.42)
            root.addChildNode(n)
        }

        root.simdPosition = origin
        scene.rootNode.addChildNode(root)
        projectiles.append(
            ProjectileState(
                node: root,
                velocity: vel,
                life: flight + 1.4,
                fromPlayer: fromPlayer,
                kind: .grapeLob,
                gravity: g,
                blast: MissionConfig.recyclerJamLobBlast,
                damage: MissionConfig.recyclerJamLobDamage
            )
        )
    }

    /// Bob, roll, and a little pitch so the scrap mothership reads as a loose hover.
    private func applyScrapMothershipPose(_ u: inout UnitState, at next: SIMD3<Float>) {
        let phase = u.hoverPhase
        let bob = sin(phase * 2.4) * 1.15 + cos(phase * 1.05) * 0.4
        var placed = next
        placed.y += bob
        u.node.simdPosition = placed
        let roll = sin(phase * 1.65) * 0.22 + cos(phase * 0.7) * 0.06
        let pitch = cos(phase * 1.2) * 0.1
        u.node.eulerAngles = SCNVector3(pitch, u.heading, roll)
    }

    /// Low mothership-style slide. Jet puffs thin out as the charge runs down.
    private func applyTheBombPose(_ u: inout UnitState, at next: SIMD3<Float>) {
        let phase = u.hoverPhase
        let spd = length(u.moveVel)
        let moving = min(1, spd / 6)
        let bob = (sin(phase * 2.2) * 0.32 + cos(phase * 1.05) * 0.1) * moving
        var placed = next
        placed.y += bob
        u.node.simdPosition = placed
        let pitch = cos(phase * 1.15) * 0.05 * moving - min(0.06, spd / 90 * 0.06)
        let roll = sin(phase * 1.4) * 0.07 * moving
        u.node.eulerAngles = SCNVector3(pitch, u.heading, roll)
        let charge = CGFloat(0.25 + 0.75 * u.bombPower)
        u.node.enumerateChildNodes { child, _ in
            guard let systems = child.particleSystems, !systems.isEmpty else { return }
            let base: CGFloat = child.name == "tireFire" ? 55 : 16
            for system in systems {
                system.birthRate = base * charge
            }
        }
    }

    /// Drive-through hits. Each contact is two full tail-peels and nibbles hull life.
    private func updateTheBombRams(dt: Float) {
        for key in theBombRamCool.keys {
            theBombRamCool[key] = max(0, (theBombRamCool[key] ?? 0) - dt)
        }
        let damage = MissionConfig.theBombRamDamage
        for i in units.indices where units[i].alive && units[i].isTheBomb && units[i].health > 0 {
            let bombPos = units[i].node.simdPosition
            let bombR = unitBodyRadius(units[i])
            let bombMidY = bombPos.y + unitBodyHeight(units[i]) * 0.45
            let travel = length(units[i].moveVel) > 0.4
                ? normalize(SIMD3(units[i].moveVel.x, 0, units[i].moveVel.y))
                : Math.forwardXZ(yaw: units[i].heading)
            for ui in units.indices where ui != i && units[ui].alive && units[ui].faction == .enemy {
                guard units[ui].role == .tank || units[ui].role == .hover
                    || units[ui].role == .tower || units[ui].role == .recycler
                else { continue }
                let id = ObjectIdentifier(units[ui].node)
                if (theBombRamCool[id] ?? 0) > 0 { continue }
                let center = unitHitCenter(units[ui])
                let reach = bombR + unitBodyRadius(units[ui]) * 0.8
                let d = length(SIMD2(center.x - bombPos.x, center.z - bombPos.z))
                guard d < reach else { continue }
                let enemyBottom = units[ui].node.simdPosition.y
                let enemyTop = enemyBottom + unitBodyHeight(units[ui])
                guard bombMidY > enemyBottom - 0.6, bombMidY < enemyTop + 1.6 else { continue }
                theBombRamCool[id] = MissionConfig.theBombRamCool
                // Contact point between the two hulls.
                let gap = bombPos + (center - bombPos) * 0.55
                damageUnit(ui, amount: damage, at: center, source: .grenade)
                units[i].health = max(0, units[i].health - MissionConfig.theBombBashLifeCost)
                units[i].bombPower = units[i].health / max(1, units[i].maxHealth)
                units[i].moveVel *= MissionConfig.theBombImpactSpeedFrac
                if units[ui].alive, units[ui].role == .tank || units[ui].role == .hover {
                    var away = SIMD3(center.x - bombPos.x, 0, center.z - bombPos.z)
                    let al = length(away)
                    away = al > 0.01 ? away / al : travel
                    var p = units[ui].node.simdPosition
                    p.x += away.x * MissionConfig.theBombKnockPush
                    p.z += away.z * MissionConfig.theBombKnockPush
                    units[ui].node.simdPosition = p
                    units[ui].moveVel += SIMD2(away.x, away.z) * MissionConfig.theBombKnockSpeed
                }
                spawnBombRamImpact(at: gap, along: travel)
                let near = length(SIMD2(
                    bombPos.x - tank.simdPosition.x,
                    bombPos.z - tank.simdPosition.z
                ))
                if near < 48 { shake = max(shake, 0.55) }
                if units[i].health <= 0 {
                    theBombRamCool.removeAll()
                    killUnit(i)
                    break
                }
            }
        }
    }

    /// Shock ring + sparks so a drive-through reads as a body smash.
    private func spawnBombRamImpact(at center: SIMD3<Float>, along travel: SIMD3<Float>) {
        let orange = NSColor(calibratedRed: 1.0, green: 0.46, blue: 0.08, alpha: 1)
        let yellow = NSColor(calibratedRed: 1.0, green: 0.85, blue: 0.25, alpha: 1)

        let ring = SCNTorus(ringRadius: 0.55, pipeRadius: 0.12)
        let ringMat = SCNMaterial()
        ringMat.lightingModel = .constant
        ringMat.diffuse.contents = orange
        ringMat.emission.contents = orange
        ringMat.emission.intensity = 2.0
        ringMat.blendMode = .add
        ringMat.writesToDepthBuffer = false
        ring.materials = [ringMat]
        let ringNode = SCNNode(geometry: ring)
        ringNode.simdPosition = center
        ringNode.eulerAngles.x = .pi / 2
        ringNode.castsShadow = false
        scene.rootNode.addChildNode(ringNode)
        ringNode.runAction(.sequence([
            .group([
                .scale(to: 3.2, duration: 0.18),
                .fadeOut(duration: 0.22),
            ]),
            .removeFromParentNode(),
        ]))

        let core = SCNNode(geometry: SCNSphere(radius: 0.45))
        let coreMat = SCNMaterial()
        coreMat.lightingModel = .constant
        coreMat.diffuse.contents = yellow
        coreMat.emission.contents = yellow
        coreMat.emission.intensity = 2.2
        coreMat.writesToDepthBuffer = false
        core.geometry?.materials = [coreMat]
        core.simdPosition = center
        core.castsShadow = false
        scene.rootNode.addChildNode(core)
        core.runAction(.sequence([
            .group([.scale(to: 2.6, duration: 0.1), .fadeOut(duration: 0.14)]),
            .removeFromParentNode(),
        ]))

        let fwd = length(travel) > 0.01 ? normalize(travel) : SIMD3(0, 0, 1)
        let side = SIMD3(fwd.z, 0, -fwd.x)
        for k in 0..<5 {
            let spark = SCNNode(geometry: SCNSphere(radius: 0.18))
            spark.geometry?.materials = [Self.glow(k % 2 == 0 ? yellow : orange)]
            spark.simdPosition = center
            spark.castsShadow = false
            scene.rootNode.addChildNode(spark)
            let lateral = Float(k - 2) * 0.55
            let end = center
                + fwd * (1.6 + Float(k) * 0.35)
                + side * lateral
                + SIMD3(0, 0.4 + Float(k % 3) * 0.25, 0)
            spark.runAction(.sequence([
                .group([
                    .move(to: SCNVector3(end.x, end.y, end.z), duration: 0.22),
                    .scale(to: 0.05, duration: 0.22),
                    .fadeOut(duration: 0.22),
                ]),
                .removeFromParentNode(),
            ]))
        }
    }

    /// Fat colored rope from the scrap mothership. Same girth as the mustard hose.
    private func spawnMothershipLaser(origin: SIMD3<Float>, dir: SIMD3<Float>, reach: Float) {
        let palette: [NSColor] = [
            NSColor(calibratedRed: 1.0, green: 0.12, blue: 0.72, alpha: 1),
            NSColor(calibratedRed: 0.15, green: 0.95, blue: 1.0, alpha: 1),
            NSColor(calibratedRed: 1.0, green: 0.92, blue: 0.12, alpha: 1),
            NSColor(calibratedRed: 0.35, green: 1.0, blue: 0.25, alpha: 1),
            NSColor(calibratedRed: 0.62, green: 0.22, blue: 1.0, alpha: 1),
            NSColor(calibratedRed: 1.0, green: 0.42, blue: 0.08, alpha: 1),
        ]
        let color = palette[mothershipLaserColor % palette.count]
        mothershipLaserColor += 1

        let length = min(MissionConfig.mothershipLaserLength, max(12, reach * 0.85))
        let radius = MissionConfig.mothershipLaserRadius
        let root = SCNNode()
        root.name = "mothershipLaser"

        let beam = SCNCylinder(radius: CGFloat(radius), height: CGFloat(length))
        beam.radialSegmentCount = 10
        beam.materials = [Self.laserMat(color)]
        let beamNode = SCNNode(geometry: beam)
        // Cylinder axis is +Y. Rope runs forward from the muzzle along +Z.
        beamNode.eulerAngles.x = .pi / 2
        beamNode.position = SCNVector3(0, 0, CGFloat(length) * 0.5)
        root.addChildNode(beamNode)

        let core = SCNCylinder(radius: CGFloat(radius * 0.38), height: CGFloat(length))
        core.radialSegmentCount = 8
        core.materials = [Self.laserMat(NSColor(calibratedWhite: 1, alpha: 1), intensity: 1.15)]
        let coreNode = SCNNode(geometry: core)
        coreNode.eulerAngles.x = .pi / 2
        coreNode.position = SCNVector3(0, 0, CGFloat(length) * 0.5)
        root.addChildNode(coreNode)

        root.simdPosition = origin
        root.simdLook(at: origin + dir, up: SIMD3(0, 1, 0), localFront: SIMD3(0, 0, 1))
        scene.rootNode.addChildNode(root)
        projectiles.append(
            ProjectileState(
                node: root,
                velocity: dir * MissionConfig.mothershipLaserSpeed,
                life: 2.2,
                fromPlayer: true,
                kind: .laser,
                gravity: 0,
                blast: 0,
                damage: MissionConfig.mothershipLaserDamage,
                ignoreHitsFor: 0.05,
                beamLength: length
            )
        )
    }

    /// Solid hose, same treatment as the mustard rope — volume, not a hairline glow.
    private static func laserMat(_ color: NSColor, intensity: CGFloat = 0.85) -> SCNMaterial {
        let mat = SCNMaterial()
        mat.lightingModel = .constant
        mat.diffuse.contents = color
        mat.emission.contents = color
        mat.emission.intensity = intensity
        mat.writesToDepthBuffer = false
        mat.readsFromDepthBuffer = false
        return mat
    }

    /// Silver mirror ball from mothership turrets — faster / harder than fruit-tank bolts.
    private func spawnDiscoBall(
        origin: SIMD3<Float>,
        dir: SIMD3<Float>,
        speed: Float,
        life: Float,
        fromPlayer: Bool
    ) {
        let root = SCNNode()
        let ball = SCNSphere(radius: 0.38)
        ball.segmentCount = 18
        let mat = SCNMaterial()
        mat.lightingModel = .physicallyBased
        mat.diffuse.contents = NSColor(calibratedWhite: 0.82, alpha: 1)
        mat.metalness.contents = NSNumber(value: 0.95)
        mat.roughness.contents = NSNumber(value: 0.12)
        mat.emission.contents = NSColor(calibratedWhite: 0.35, alpha: 1)
        mat.emission.intensity = 0.25
        ball.materials = [mat]
        root.addChildNode(SCNNode(geometry: ball))

        // Facet sparkles — tiny chrome nubs for disco flash.
        let sparkle = NSColor(calibratedRed: 0.75, green: 0.9, blue: 1.0, alpha: 1)
        for i in 0..<6 {
            let nub = SCNSphere(radius: 0.06)
            let nm = SCNMaterial()
            nm.lightingModel = .constant
            nm.diffuse.contents = sparkle
            nm.emission.contents = sparkle
            nm.emission.intensity = 0.55
            nub.materials = [nm]
            let n = SCNNode(geometry: nub)
            let a = Float(i) / 6 * (.pi * 2)
            n.position = SCNVector3(sin(a) * 0.36, cos(a * 1.3) * 0.2, cos(a) * 0.36)
            root.addChildNode(n)
        }

        root.simdPosition = origin
        scene.rootNode.addChildNode(root)
        projectiles.append(
            ProjectileState(
                node: root,
                velocity: dir * speed,
                life: life,
                fromPlayer: fromPlayer,
                kind: .discoBall,
                gravity: 0,
                blast: 0,
                damage: MissionConfig.discoBallDamage
            )
        )
    }

    /// After every other base falls, drop Sky Sentinel in as the final boss.
    private func maybeUnlockSkySentinel() {
        guard !MissionConfig.sentinel_testing else { return }
        guard !skySentinelUnlocked else { return }
        let othersClear = AssaultPad.startingPads.allSatisfy { pad in
            !enemyRecyclerIndices.contains { units[$0].alive && units[$0].assaultPad == pad }
        }
        guard othersClear else { return }
        skySentinelUnlocked = true
        spawnAssaultPad(.skySentinel)
        recyclersTotal = AssaultPad.startingPads.count + 1
        let liveHostiles = units.filter {
            $0.faction == .enemy && ($0.role == .tank || $0.role == .hover) && $0.alive
        }.count
        let reserveLeft = units
            .filter { $0.faction == .enemy && $0.role == .recycler && $0.alive }
            .reduce(0) { $0 + $1.spawnReserve }
        hostilesAlive = liveHostiles
        hostilesTotal = liveHostiles + reserveLeft
        refreshNearestRecyclerHUD()
        finalBattleTitleBornAt = CACurrentMediaTime()
        bannerOverlay = nil
        bannerTimer = 0
        shake = max(shake, 0.7)
    }

    /// Near-miss scrape when disco balls land close to the tank.
    private func applyDiscoSplash(at point: SIMD3<Float>) {
        guard !isWrecked else { return }
        let tankPos = playerFocusPosition
        let r = MissionConfig.discoBallSplashRadius
        let d2 = distance_squared(point, tankPos)
        guard d2 < r * r, d2 > 0.01 else { return }
        applyPlayerDamage(MissionConfig.discoBallSplashDamage)
        shake = max(shake, 0.22)
    }

    /// Lobbed molten fireball from the Brutalist City mothership.
    private func spawnFireball(origin: SIMD3<Float>, target: SIMD3<Float>) {
        let to = target - origin
        let horiz = length(SIMD2(to.x, to.z))
        let flight = Math.clamp(horiz / MissionConfig.fireballSpeed, 0.7, 2.6)
        let g = MissionConfig.fireballGravity
        var vel = SIMD3(to.x / flight, 0, to.z / flight)
        vel.y = (to.y + 0.5 * g * flight * flight) / flight

        let root = SCNNode()
        root.name = "fireball"

        let coreHot = NSColor(calibratedRed: 1.0, green: 0.92, blue: 0.55, alpha: 1)
        let flame = NSColor(calibratedRed: 1.0, green: 0.42, blue: 0.08, alpha: 1)
        let deep = NSColor(calibratedRed: 0.85, green: 0.12, blue: 0.02, alpha: 1)

        let core = SCNSphere(radius: 0.55)
        core.segmentCount = 16
        let coreMat = SCNMaterial()
        coreMat.lightingModel = .physicallyBased
        coreMat.diffuse.contents = coreHot
        coreMat.emission.contents = flame
        coreMat.emission.intensity = 2.4
        coreMat.metalness.contents = NSNumber(value: 0.05)
        coreMat.roughness.contents = NSNumber(value: 0.25)
        core.materials = [coreMat]
        root.addChildNode(SCNNode(geometry: core))

        let mid = SCNSphere(radius: 0.78)
        mid.segmentCount = 12
        let midMat = SCNMaterial()
        midMat.lightingModel = .constant
        midMat.diffuse.contents = flame.withAlphaComponent(0.55)
        midMat.emission.contents = deep
        midMat.emission.intensity = 1.1
        midMat.transparency = 0.45
        midMat.writesToDepthBuffer = false
        mid.materials = [midMat]
        let midNode = SCNNode(geometry: mid)
        midNode.scale = SCNVector3(1.05, 0.9, 1.15)
        root.addChildNode(midNode)

        let shell = SCNSphere(radius: 1.05)
        shell.segmentCount = 10
        let shellMat = SCNMaterial()
        shellMat.lightingModel = .constant
        shellMat.diffuse.contents = deep.withAlphaComponent(0.22)
        shellMat.emission.contents = flame
        shellMat.emission.intensity = 0.7
        shellMat.transparency = 0.72
        shellMat.writesToDepthBuffer = false
        shell.materials = [shellMat]
        root.addChildNode(SCNNode(geometry: shell))

        for i in 0..<6 {
            let ember = SCNSphere(radius: CGFloat(0.08 + Float(i % 3) * 0.03))
            ember.segmentCount = 6
            let em = SCNMaterial()
            em.lightingModel = .constant
            em.diffuse.contents = coreHot
            em.emission.contents = flame
            em.emission.intensity = 1.6
            ember.materials = [em]
            let n = SCNNode(geometry: ember)
            let a = Float(i) / 6 * (.pi * 2)
            n.position = SCNVector3(sin(a) * 0.55, cos(a * 1.3) * 0.35, cos(a) * 0.5)
            root.addChildNode(n)
        }

        let light = SCNNode()
        light.light = SCNLight()
        light.light?.type = .omni
        light.light?.color = NSColor(calibratedRed: 1.0, green: 0.55, blue: 0.18, alpha: 1)
        light.light?.intensity = 900
        light.light?.attenuationStartDistance = 2
        light.light?.attenuationEndDistance = 28
        light.light?.castsShadow = false
        root.addChildNode(light)

        root.simdPosition = origin
        scene.rootNode.addChildNode(root)
        projectiles.append(
            ProjectileState(
                node: root,
                velocity: vel,
                life: flight + 1.6,
                fromPlayer: false,
                kind: .fireball,
                gravity: g,
                blast: MissionConfig.groundFireRadius,
                damage: MissionConfig.fireballDamage
            )
        )
    }

    private func landFireball(at point: SIMD3<Float>, damage: Float) {
        let groundY = sampler.height(x: point.x, z: point.z)
        let land = SIMD3(point.x, groundY, point.z)
        spawnExplosion(at: land + SIMD3(0, 0.6, 0), radius: 4.2)
        shake = max(shake, 0.5)

        let tankPos = playerFocusPosition + SIMD3(0, 0.55, 0)
        if controlMode != .cave, !isWrecked,
           distance(land, tankPos) < MissionConfig.fireballHitRadius + 1.4
        {
            applyPlayerDamage(damage)
        }

        let blast = MissionConfig.fireballHitRadius + 2.5
        for ui in units.indices where units[ui].alive {
            let role = units[ui].role
            guard role == .tank || role == .hover else { continue }
            let c = unitHitCenter(units[ui])
            let d = length(SIMD2(c.x - land.x, c.z - land.z))
            if d < blast {
                let falloff = 1 - d / blast
                damageUnit(ui, amount: damage * (0.55 + 0.45 * falloff), at: land, source: .gun)
            }
        }

        spawnGroundFire(at: land)
    }

    private func spawnGroundFire(at point: SIMD3<Float>) {
        let root = SCNNode()
        root.name = "groundFire"
        root.simdPosition = point

        let ember = NSColor(calibratedRed: 1.0, green: 0.55, blue: 0.12, alpha: 1)
        let flame = NSColor(calibratedRed: 1.0, green: 0.28, blue: 0.04, alpha: 1)
        let soot = NSColor(calibratedRed: 0.12, green: 0.08, blue: 0.05, alpha: 1)
        let whiteHot = NSColor(calibratedRed: 1.0, green: 0.95, blue: 0.7, alpha: 1)

        let scorched = SCNCylinder(radius: CGFloat(MissionConfig.groundFireRadius * 0.95), height: 0.04)
        scorched.radialSegmentCount = 24
        let scorchedMat = SCNMaterial()
        scorchedMat.lightingModel = .physicallyBased
        scorchedMat.diffuse.contents = soot
        scorchedMat.roughness.contents = NSNumber(value: 0.95)
        scorchedMat.metalness.contents = NSNumber(value: 0.0)
        scorched.materials = [scorchedMat]
        let scorchedNode = SCNNode(geometry: scorched)
        scorchedNode.position = SCNVector3(0, 0.02, 0)
        root.addChildNode(scorchedNode)

        let pool = SCNCylinder(radius: CGFloat(MissionConfig.groundFireRadius * 0.72), height: 0.08)
        pool.radialSegmentCount = 20
        let poolMat = SCNMaterial()
        poolMat.lightingModel = .constant
        poolMat.diffuse.contents = flame
        poolMat.emission.contents = ember
        poolMat.emission.intensity = 1.8
        poolMat.transparency = 0.25
        pool.materials = [poolMat]
        let poolNode = SCNNode(geometry: pool)
        poolNode.name = "firePool"
        poolNode.position = SCNVector3(0, 0.06, 0)
        root.addChildNode(poolNode)

        for i in 0..<7 {
            let tongue = SCNSphere(radius: CGFloat(0.55 + Float(i % 3) * 0.18))
            tongue.segmentCount = 8
            let tm = SCNMaterial()
            tm.lightingModel = .constant
            tm.diffuse.contents = (i % 2 == 0 ? flame : ember).withAlphaComponent(0.7)
            tm.emission.contents = i < 2 ? whiteHot : ember
            tm.emission.intensity = i < 2 ? 2.0 : 1.3
            tm.transparency = 0.35
            tm.writesToDepthBuffer = false
            tongue.materials = [tm]
            let n = SCNNode(geometry: tongue)
            n.name = "flameTongue"
            let a = Float(i) / 7 * (.pi * 2) + debrisRng.nextFloat(in: -0.2 ... 0.2)
            let r = debrisRng.nextFloat(in: 0.4 ... MissionConfig.groundFireRadius * 0.55)
            let h = debrisRng.nextFloat(in: 0.6 ... 1.8)
            n.position = SCNVector3(cos(a) * r, h, sin(a) * r)
            n.scale = SCNVector3(
                CGFloat(debrisRng.nextFloat(in: 0.7 ... 1.2)),
                CGFloat(debrisRng.nextFloat(in: 1.4 ... 2.4)),
                CGFloat(debrisRng.nextFloat(in: 0.7 ... 1.2))
            )
            root.addChildNode(n)

            let rise = SCNAction.sequence([
                .moveBy(x: 0, y: CGFloat(debrisRng.nextFloat(in: 0.25 ... 0.55)), z: 0, duration: 0.35),
                .moveBy(x: 0, y: CGFloat(-debrisRng.nextFloat(in: 0.2 ... 0.45)), z: 0, duration: 0.35),
            ])
            let sway = SCNAction.sequence([
                .scale(to: 1.12, duration: 0.18),
                .scale(to: 0.9, duration: 0.22),
            ])
            n.runAction(.repeatForever(.group([rise, sway])))
        }

        let haze = SCNTorus(ringRadius: CGFloat(MissionConfig.groundFireRadius * 0.55), pipeRadius: 0.22)
        let hazeMat = SCNMaterial()
        hazeMat.lightingModel = .constant
        hazeMat.diffuse.contents = ember.withAlphaComponent(0.3)
        hazeMat.emission.contents = flame
        hazeMat.emission.intensity = 0.6
        hazeMat.transparency = 0.65
        hazeMat.writesToDepthBuffer = false
        haze.materials = [hazeMat]
        let hazeNode = SCNNode(geometry: haze)
        hazeNode.position = SCNVector3(0, 0.35, 0)
        hazeNode.eulerAngles.x = .pi / 2
        root.addChildNode(hazeNode)

        let light = SCNNode()
        light.name = "fireLight"
        light.light = SCNLight()
        light.light?.type = .omni
        light.light?.color = NSColor(calibratedRed: 1.0, green: 0.45, blue: 0.12, alpha: 1)
        light.light?.intensity = 1100
        light.light?.attenuationStartDistance = 1.5
        light.light?.attenuationEndDistance = 22
        light.light?.castsShadow = false
        light.position = SCNVector3(0, 1.4, 0)
        root.addChildNode(light)

        scene.rootNode.addChildNode(root)
        groundFires.append(
            GroundFirePatch(
                node: root,
                xz: SIMD2(point.x, point.z),
                life: MissionConfig.groundFireDuration,
                radius: MissionConfig.groundFireRadius,
                flicker: debrisRng.nextFloat(in: 0 ... 6.28)
            )
        )
    }

    private func clearGroundFires() {
        for fire in groundFires {
            fire.node.removeFromParentNode()
        }
        groundFires.removeAll()
    }

    private func updateGroundFires(dt: Float) {
        guard !groundFires.isEmpty else { return }
        let player = playerFocusPosition
        let playerXZ = SIMD2(player.x, player.z)
        let tick = MissionConfig.groundFireDPS * dt

        for i in groundFires.indices {
            var fire = groundFires[i]
            fire.life -= dt
            fire.flicker += dt * 9

            if let light = fire.node.childNode(withName: "fireLight", recursively: false)?.light {
                let pulse = 0.78 + 0.22 * sin(fire.flicker) + 0.08 * sin(fire.flicker * 2.7)
                light.intensity = CGFloat(1100 * pulse)
            }
            if let pool = fire.node.childNode(withName: "firePool", recursively: false) {
                let s = 1 + 0.04 * sin(fire.flicker * 1.6)
                pool.scale = SCNVector3(s, 1, s)
            }

            if fire.life < 1 {
                let a = max(0, fire.life)
                fire.node.opacity = CGFloat(a)
            }

            if fire.life > 0 {
                if controlMode != .cave, !isWrecked {
                    let d = length(playerXZ - fire.xz)
                    if d < fire.radius + 1.1 {
                        applyPlayerDamage(tick)
                        if Int(fire.flicker * 4) % 7 == 0 {
                            shake = max(shake, 0.12)
                        }
                    }
                }

                let firePos = SIMD3(fire.xz.x, player.y, fire.xz.y)
                for ui in units.indices where units[ui].alive {
                    let role = units[ui].role
                    guard role == .tank || role == .hover else { continue }
                    let c = unitHitCenter(units[ui])
                    let d = length(SIMD2(c.x - fire.xz.x, c.z - fire.xz.y))
                    if d < fire.radius + unitBodyRadius(units[ui]) * 0.5 {
                        damageUnit(ui, amount: tick, at: firePos, source: .gun)
                    }
                }
            }

            groundFires[i] = fire
        }

        for fire in groundFires where fire.life <= 0 {
            fire.node.removeFromParentNode()
        }
        groundFires.removeAll { $0.life <= 0 }
    }

    private func spawnPinkGlob(
        origin: SIMD3<Float>,
        dir: SIMD3<Float>,
        speed: Float,
        life: Float,
        fromPlayer: Bool,
        damage: Float = MissionConfig.pinkGlobDamage
    ) {
        let pink = NSColor(calibratedRed: 1.0, green: 0.12, blue: 0.78, alpha: 1)
        let hot = NSColor(calibratedRed: 1.0, green: 0.45, blue: 0.92, alpha: 1)
        let root = SCNNode()
        root.name = "pinkGlob"

        let core = SCNSphere(radius: 0.42)
        core.segmentCount = 10
        let mat = SCNMaterial()
        mat.lightingModel = .physicallyBased
        mat.diffuse.contents = pink
        mat.emission.contents = hot
        mat.emission.intensity = 1.35
        mat.metalness.contents = NSNumber(value: 0.05)
        mat.roughness.contents = NSNumber(value: 0.35)
        core.materials = [mat]
        let coreNode = SCNNode(geometry: core)
        coreNode.scale = SCNVector3(1.25, 0.85, 1.1)
        root.addChildNode(coreNode)

        // Droplet buds for the funky silhouette.
        for i in 0..<4 {
            let drop = SCNSphere(radius: 0.14)
            drop.segmentCount = 8
            let dm = SCNMaterial()
            dm.lightingModel = .constant
            dm.diffuse.contents = hot
            dm.emission.contents = pink
            dm.emission.intensity = 1.1
            drop.materials = [dm]
            let n = SCNNode(geometry: drop)
            let a = Float(i) / 4 * (.pi * 2)
            n.position = SCNVector3(sin(a) * 0.38, cos(a * 1.7) * 0.22, cos(a) * 0.32)
            n.scale = SCNVector3(0.9, 1.25, 0.9)
            root.addChildNode(n)
        }

        let halo = SCNSphere(radius: 0.58)
        halo.segmentCount = 8
        let hm = SCNMaterial()
        hm.lightingModel = .constant
        hm.diffuse.contents = pink.withAlphaComponent(0.25)
        hm.emission.contents = hot
        hm.emission.intensity = 0.55
        hm.transparency = 0.7
        hm.writesToDepthBuffer = false
        halo.materials = [hm]
        root.addChildNode(SCNNode(geometry: halo))

        root.simdPosition = origin
        if length_squared(dir) > 0.001 {
            root.simdLook(at: origin + dir, up: SIMD3(0, 1, 0), localFront: SIMD3(0, 0, 1))
        }
        scene.rootNode.addChildNode(root)
        projectiles.append(
            ProjectileState(
                node: root,
                velocity: dir * speed,
                life: life,
                fromPlayer: fromPlayer,
                kind: .pinkGlob,
                gravity: 0,
                blast: 0,
                damage: damage
            )
        )
    }

    private func spawnPinkSplat(at point: SIMD3<Float>) {
        let pink = NSColor(calibratedRed: 1.0, green: 0.2, blue: 0.8, alpha: 1)
        let splash = SCNSphere(radius: 0.55)
        splash.segmentCount = 8
        let mat = SCNMaterial()
        mat.lightingModel = .constant
        mat.diffuse.contents = pink
        mat.emission.contents = pink
        mat.emission.intensity = 1.2
        mat.transparency = 0.35
        mat.writesToDepthBuffer = false
        splash.materials = [mat]
        let n = SCNNode(geometry: splash)
        n.simdPosition = point
        scene.rootNode.addChildNode(n)
        n.runAction(.sequence([
            .group([
                .scale(to: 2.2, duration: 0.22),
                .fadeOut(duration: 0.22),
            ]),
            .removeFromParentNode(),
        ]))
    }

    private func spawnJamSplat(at point: SIMD3<Float>) {
        let jam = NSColor(calibratedRed: 0.62, green: 0.1, blue: 0.8, alpha: 1)
        let splash = SCNSphere(radius: 0.5)
        splash.segmentCount = 8
        let mat = SCNMaterial()
        mat.lightingModel = .constant
        mat.diffuse.contents = jam
        mat.emission.contents = jam
        mat.emission.intensity = 1.15
        mat.transparency = 0.35
        mat.writesToDepthBuffer = false
        splash.materials = [mat]
        let n = SCNNode(geometry: splash)
        n.simdPosition = point
        scene.rootNode.addChildNode(n)
        n.runAction(.sequence([
            .group([
                .scale(to: 2.0, duration: 0.2),
                .fadeOut(duration: 0.2),
            ]),
            .removeFromParentNode(),
        ]))
    }

    /// Slow arcing grape from the lobber — telegraphed, painful.
    private func spawnGrapeLob(
        origin: SIMD3<Float>,
        target: SIMD3<Float>,
        fromPlayer: Bool
    ) {
        let to = target - origin
        let horiz = length(SIMD2(to.x, to.z))
        let flight = Math.clamp(horiz / MissionConfig.grapeLobSpeed, 0.85, 2.8)
        let g = MissionConfig.grapeLobGravity
        var vel = SIMD3(to.x / flight, 0, to.z / flight)
        vel.y = (to.y + 0.5 * g * flight * flight) / flight

        let purple = NSColor(calibratedRed: 0.55, green: 0.18, blue: 0.72, alpha: 1)
        let flesh = NSColor(calibratedRed: 0.72, green: 0.35, blue: 0.85, alpha: 1)
        let root = SCNNode()
        let body = SCNSphere(radius: 0.42)
        body.segmentCount = 14
        let mat = SCNMaterial()
        mat.lightingModel = .physicallyBased
        mat.diffuse.contents = purple
        mat.emission.contents = flesh.withAlphaComponent(0.35)
        mat.emission.intensity = 0.4
        mat.roughness.contents = NSNumber(value: 0.55)
        body.materials = [mat]
        root.addChildNode(SCNNode(geometry: body))
        // Stem nub
        let stem = SCNSphere(radius: 0.1)
        let stemMat = SCNMaterial()
        stemMat.lightingModel = .constant
        stemMat.diffuse.contents = NSColor(calibratedRed: 0.25, green: 0.45, blue: 0.15, alpha: 1)
        stem.materials = [stemMat]
        let stemNode = SCNNode(geometry: stem)
        stemNode.position = SCNVector3(0, 0.38, 0)
        root.addChildNode(stemNode)

        root.simdPosition = origin
        scene.rootNode.addChildNode(root)
        projectiles.append(
            ProjectileState(
                node: root,
                velocity: vel,
                life: flight + 1.4,
                fromPlayer: fromPlayer,
                kind: .grapeLob,
                gravity: g,
                blast: 4.5,
                damage: MissionConfig.grapeLobDamage
            )
        )
    }

    /// Durian protector shell — peel-bomb punch, grape lob arc, spiky olive rind.
    private func spawnDurianShell(
        origin: SIMD3<Float>,
        target: SIMD3<Float>,
        fromPlayer: Bool
    ) {
        let to = target - origin
        let horiz = length(SIMD2(to.x, to.z))
        let flight = Math.clamp(horiz / (MissionConfig.grapeLobSpeed * 0.85), 1.0, 3.2)
        let g = MissionConfig.grapeLobGravity
        var vel = SIMD3(to.x / flight, 0, to.z / flight)
        vel.y = (to.y + 0.5 * g * flight * flight) / flight

        let rind = NSColor(calibratedRed: 0.52, green: 0.55, blue: 0.2, alpha: 1)
        let flesh = NSColor(calibratedRed: 0.95, green: 0.82, blue: 0.32, alpha: 1)
        let r = MissionConfig.durianShellVisualRadius
        let root = SCNNode()
        root.name = "durianShell"
        let body = SCNSphere(radius: CGFloat(r))
        body.segmentCount = 14
        let mat = SCNMaterial()
        mat.lightingModel = .physicallyBased
        mat.diffuse.contents = rind
        mat.emission.contents = flesh
        mat.emission.intensity = 0.55
        mat.roughness.contents = NSNumber(value: 0.65)
        body.materials = [mat]
        root.addChildNode(SCNNode(geometry: body))
        // Thorn nubs so the shell reads as a big durian cannonball.
        for i in 0..<8 {
            let spike = SCNCone(
                topRadius: CGFloat(r * 0.04),
                bottomRadius: CGFloat(r * 0.18),
                height: CGFloat(r * 0.55)
            )
            let sm = SCNMaterial()
            sm.lightingModel = .constant
            sm.diffuse.contents = rind
            sm.emission.contents = flesh.withAlphaComponent(0.35)
            sm.emission.intensity = 0.3
            spike.materials = [sm]
            let n = SCNNode(geometry: spike)
            let a = Float(i) / 8 * (.pi * 2)
            let ring = r * 0.78
            n.position = SCNVector3(sin(a) * ring, cos(a * 0.7) * r * 0.35, cos(a) * ring)
            n.eulerAngles.x = .pi / 2
            root.addChildNode(n)
        }

        root.simdPosition = origin
        scene.rootNode.addChildNode(root)
        projectiles.append(
            ProjectileState(
                node: root,
                velocity: vel,
                life: flight + 1.8,
                fromPlayer: fromPlayer,
                kind: .durianShell,
                gravity: g,
                blast: MissionConfig.durianShellBlast,
                damage: MissionConfig.durianShellDamage
            )
        )
    }

    /// Watermelon Tank seed burst — black seeds with red glow.
    private func spawnMelonSeedBurst(
        origin: SIMD3<Float>,
        dir: SIMD3<Float>,
        damage: Float,
        fromPlayer: Bool = false
    ) {
        let count = max(1, MissionConfig.melonSeedBurstCount)
        let spread = MissionConfig.melonSeedBurstSpread
        let base = length_squared(dir) > 0.001 ? normalize(dir) : SIMD3(0, 0, 1)
        for i in 0..<count {
            let t = count == 1 ? 0 : (Float(i) / Float(count - 1) - 0.5)
            let yawOff = t * spread
            let c = cos(yawOff)
            let s = sin(yawOff)
            var shotDir = SIMD3(base.x * c - base.z * s, base.y * 0.05, base.x * s + base.z * c)
            shotDir = normalize(shotDir)
            spawnMelonSeed(
                origin: origin + shotDir * Float(i) * 0.06,
                dir: shotDir,
                damage: damage,
                fromPlayer: fromPlayer
            )
        }
    }

    private func spawnMelonSeed(
        origin: SIMD3<Float>,
        dir: SIMD3<Float>,
        damage: Float,
        fromPlayer: Bool = false
    ) {
        let black = NSColor(calibratedRed: 0.06, green: 0.04, blue: 0.05, alpha: 1)
        let redGlow = NSColor(calibratedRed: 1.0, green: 0.12, blue: 0.18, alpha: 1)
        let root = SCNNode()
        root.name = "melonSeed"

        let seed = SCNSphere(radius: 0.16)
        seed.segmentCount = 8
        let mat = SCNMaterial()
        mat.lightingModel = .physicallyBased
        mat.diffuse.contents = black
        mat.emission.contents = redGlow
        mat.emission.intensity = 1.55
        mat.metalness.contents = NSNumber(value: 0.05)
        mat.roughness.contents = NSNumber(value: 0.45)
        seed.materials = [mat]
        let seedNode = SCNNode(geometry: seed)
        seedNode.scale = SCNVector3(0.7, 1.15, 0.55)
        root.addChildNode(seedNode)

        let halo = SCNSphere(radius: 0.28)
        halo.segmentCount = 6
        let hm = SCNMaterial()
        hm.lightingModel = .constant
        hm.diffuse.contents = redGlow.withAlphaComponent(0.3)
        hm.emission.contents = redGlow
        hm.emission.intensity = 0.8
        hm.transparency = 0.65
        hm.writesToDepthBuffer = false
        halo.materials = [hm]
        root.addChildNode(SCNNode(geometry: halo))

        root.simdPosition = origin
        if length_squared(dir) > 0.001 {
            root.simdLook(at: origin + dir, up: SIMD3(0, 1, 0), localFront: SIMD3(0, 0, 1))
        }
        scene.rootNode.addChildNode(root)
        projectiles.append(
            ProjectileState(
                node: root,
                velocity: dir * MissionConfig.melonSeedSpeed,
                life: 2.2,
                fromPlayer: fromPlayer,
                kind: .melonSeed,
                gravity: 0,
                blast: 0,
                damage: damage
            )
        )
    }

    private func detonateGrapeLob(
        at p: SIMD3<Float>,
        blast: Float,
        damage: Float,
        fromPlayer: Bool,
        durianShell: Bool = false
    ) {
        let boomR = max(3, blast)
        spawnExplosion(at: p, radius: boomR)
        spawnJuiceSplat(
            at: p,
            color: durianShell
                ? NSColor(calibratedRed: 0.85, green: 0.72, blue: 0.22, alpha: 1)
                : NSColor(calibratedRed: 0.55, green: 0.18, blue: 0.72, alpha: 1),
            scale: durianShell ? 2.6 : 1.8
        )
        shake = max(shake, durianShell ? 0.85 : 0.55)
        if fromPlayer {
            for ui in units.indices where units[ui].alive && units[ui].faction == .enemy {
                let b = unitHitCenter(units[ui])
                let d = distance(p, b)
                if d < blast {
                    let falloff = 1 - d / blast
                    damageUnit(ui, amount: damage * (0.55 + 0.45 * falloff), at: b)
                }
            }
        } else {
            let tankPos = playerFocusPosition + SIMD3(0, 0.55, 0)
            let playerHitR = durianShell
                ? MissionConfig.durianShellBlast * 0.55 + 1.5
                : MissionConfig.grapeLobHitRadius + 1.2
            if controlMode != .cave, !isWrecked {
                let dPlayer = durianShell
                    ? length(SIMD2(tankPos.x - p.x, tankPos.z - p.z))
                    : distance(p, tankPos)
                if dPlayer < playerHitR {
                    let falloff = durianShell ? max(0.35, 1 - dPlayer / playerHitR) : 1
                    applyPlayerDamage(damage * falloff)
                }
            }
            for ui in units.indices where units[ui].alive && units[ui].faction == .friendly {
                let c = unitHitCenter(units[ui])
                let d = durianShell
                    ? length(SIMD2(c.x - p.x, c.z - p.z))
                    : distance(p, c)
                if d < blast {
                    if units[ui].isTheBomb {
                        spawnHitSpark(at: c)
                        continue
                    }
                    let falloff = 1 - d / blast
                    units[ui].health -= damage * (0.4 + 0.4 * falloff) * (units[ui].role == .recycler ? 0.7 : 1)
                    noteWingPeonHit(units[ui])
                    spawnHitSpark(at: c)
                    if units[ui].health <= 0 {
                        killUnit(ui)
                    }
                }
            }
        }
    }

    private func spawnExplosion(at p: SIMD3<Float>, radius: Float) {
        let peel = NSColor(calibratedRed: 1.0, green: 0.7, blue: 0.15, alpha: 1)
        let ball = SCNNode(geometry: SCNSphere(radius: CGFloat(radius * 0.18)))
        ball.geometry?.materials = [Self.glow(peel)]
        ball.simdPosition = p + SIMD3(0, 0.4, 0)
        scene.rootNode.addChildNode(ball)
        ball.runAction(.sequence([
            .group([
                .scale(to: 5.2, duration: 0.22),
                .fadeOut(duration: 0.28),
            ]),
            .removeFromParentNode(),
        ]))

        let ring = SCNTorus(ringRadius: 0.4, pipeRadius: 0.08)
        ring.materials = [Self.glow(peel)]
        let ringNode = SCNNode(geometry: ring)
        ringNode.simdPosition = p + SIMD3(0, 0.15, 0)
        scene.rootNode.addChildNode(ringNode)
        ringNode.runAction(.sequence([
            .group([
                .scale(to: CGFloat(radius * 0.9), duration: 0.3),
                .fadeOut(duration: 0.3),
            ]),
            .removeFromParentNode(),
        ]))
    }

    private func spawnHitSpark(at p: SIMD3<Float>) {
        let spark = SCNNode(geometry: SCNSphere(radius: 0.55))
        spark.geometry?.materials = [Self.glow(NSColor(calibratedRed: 1, green: 0.7, blue: 0.25, alpha: 1))]
        spark.simdPosition = p
        scene.rootNode.addChildNode(spark)
        spark.runAction(.sequence([
            .group([.scale(to: 0.05, duration: 0.18), .fadeOut(duration: 0.18)]),
            .removeFromParentNode(),
        ]))
    }


    // MARK: - Eject / on-foot / caves / sniper

    private func ensureSpaceman() -> SCNNode {
        if let spaceman { return spaceman }
        let s = SpacemanLoader.make()
        s.isHidden = true
        scene.rootNode.addChildNode(s)
        spaceman = s
        return s
    }

    private func toggleEjectOrBoard() {
        switch controlMode {
        case .tank:
            ejectFromTank()
        case .onFoot:
            tryBoardTank()
        case .cave:
            break
        }
    }

    private func ejectFromTank() {
        guard controlMode == .tank, !isWrecked else { return }
        clearHotDogMode()
        if pilotedUnitIndex != nil {
            exitVehicle(force: false)
        }
        parkedTankPos = tank.simdPosition
        parkedTankYaw = yaw
        let s = ensureSpaceman()
        s.isHidden = false
        let side = Math.forwardXZ(yaw: yaw)
        let right = SIMD3(side.z, 0, -side.x)
        let land = parkedTankPos + right * 2.2 + side * 0.5
        let ground = sampler.height(x: land.x, z: land.z)
        s.simdPosition = parkedTankPos + SIMD3(0, 2.2, 0)
        s.simdLook(at: land + side, up: SIMD3(0, 1, 0), localFront: SIMD3(0, 0, 1))
        SCNTransaction.begin()
        SCNTransaction.animationDuration = 0.35
        s.simdPosition = SIMD3(land.x, ground, land.z)
        SCNTransaction.commit()
        controlMode = .onFoot
        vehicleName = "SPACEMAN"
        sprinting = false
        verticalVelocity = 0
        onGround = true
        cameraMode = .chase
        gunPitch = 0
        velocityXZ = .zero
        speed = 0
        grenadeCharge = 0
        grenadeMarker.isHidden = true
        sniperZoomed = false
        sniperAmmo = MissionConfig.sniperAmmoMax
        shake = max(shake, 0.18)
    }

    private func tryBoardTank() {
        guard controlMode == .onFoot, let s = spaceman else { return }
        let d = length(SIMD2(s.simdPosition.x - parkedTankPos.x, s.simdPosition.z - parkedTankPos.z))
        guard d < MissionConfig.boardRange else {
            interactionPrompt = "BOARD (E)  ·  NEAR TANK"
            return
        }
        boardTank()
    }

    private func boardTank() {
        guard let s = spaceman else { return }
        let hop = parkedTankPos + SIMD3(0, 1.6, 0)
        SCNTransaction.begin()
        SCNTransaction.animationDuration = 0.28
        s.simdPosition = hop
        SCNTransaction.commit()
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) { [weak self] in
            guard let self else { return }
            s.isHidden = true
            self.tank.simdPosition = self.parkedTankPos
            self.yaw = self.parkedTankYaw
            self.heading = self.parkedTankYaw
            let y = self.sampler.height(x: self.parkedTankPos.x, z: self.parkedTankPos.z)
            self.tank.simdPosition = SIMD3(self.parkedTankPos.x, y, self.parkedTankPos.z)
            self.controlMode = .tank
            self.vehicleName = "TANK"
            self.sniperZoomed = false
            self.gunPitch = 0
            self.sprinting = false
            self.verticalVelocity = 0
            self.onGround = true
            self.shake = max(self.shake, 0.12)
        }
    }

    private func updateOnFoot(dt: Float, input: GameInputState) {
        let s = ensureSpaceman()
        s.isHidden = false
        sniperCool = max(0, sniperCool - dt)

        // Hitman-style: slower scoped look, wider pitch.
        let lookScale: Float = sniperZoomed ? MissionConfig.sniperLookScale : 1
        yaw -= input.mouseDelta.x * 0.0045 * lookScale
        yaw = Math.wrapAngle(yaw)
        heading = yaw
        gunPitch += input.mouseDelta.y * 0.0036 * lookScale
        gunPitch = Math.clamp(gunPitch, sniperZoomed ? -0.55 : -0.35, sniperZoomed ? 0.62 : 0.45)

        // Double-tap W to run (same as tank sprint).
        noteThrottleTap(forwardHeld: input.forward && !sniperZoomed)

        let strafe: Float = (input.steerRight ? 1 : 0) - (input.steerLeft ? 1 : 0)
        let throttle: Float = (input.forward ? 1 : 0) - (input.reverse ? 1 : 0)
        // While scoped, stay planted — walk is tiny creep only.
        let moveScale: Float = sniperZoomed ? 0.2 : 1
        let forward = Math.forwardXZ(yaw: yaw)
        let right = SIMD3(forward.z, 0, -forward.x)
        var wish = forward * throttle - right * strafe
        let wishLen = length(SIMD2(wish.x, wish.z))
        if wishLen > 1 {
            wish.x /= wishLen
            wish.z /= wishLen
        }
        let baseSpeed = sprinting ? MissionConfig.footSprintSpeed : MissionConfig.footSpeed
        let maxSpeed = baseSpeed * moveScale
        let wishVel = wish * maxSpeed
        let rate: Float = wishLen > 0.01 ? 55 : 80
        velocityXZ = Math.approach(velocityXZ, wishVel, maxDelta: rate * dt)
        if length(velocityXZ) < 0.05, wishLen < 0.01 {
            velocityXZ = .zero
        }
        speed = length(velocityXZ)

        var pos = s.simdPosition
        pos.x += velocityXZ.x * dt
        pos.z += velocityXZ.z * dt
        _ = pushOutOfRocks(&pos, radius: 0.55, height: 1.5, cancelVelocity: true)
        _ = pushOutOfUnits(&pos, radius: 0.55, height: 1.5, cancelVelocity: true, skipUnitIndex: nil)
        let half = worldSize * 0.5 - 8
        pos.x = Math.clamp(pos.x, -half, half)
        pos.z = Math.clamp(pos.z, -half, half)
        let ground = sampler.height(x: pos.x, z: pos.z)

        // Shift — low-G space leap (Space stays fire / laser).
        if onGround, !sniperZoomed, input.jump {
            verticalVelocity = MissionConfig.footJumpImpulse
            onGround = false
            let horiz = length(velocityXZ)
            if horiz > 0.05 {
                velocityXZ *= MissionConfig.footLeapHorizontalBoost
            } else if wishLen > 0.01 {
                velocityXZ = SIMD3(wish.x, 0, wish.z) * MissionConfig.footSpeed * 0.9
            } else {
                velocityXZ = SIMD3(forward.x, 0, forward.z) * MissionConfig.footSpeed * 0.65
            }
        }

        if onGround {
            pos.y = ground
            verticalVelocity = 0
        } else {
            verticalVelocity -= MissionConfig.footGravity * dt
            pos.y += verticalVelocity * dt
            if pos.y <= ground {
                pos.y = ground
                verticalVelocity = 0
                onGround = true
            }
        }

        s.simdPosition = pos
        s.simdLook(at: pos + forward, up: SIMD3(0, 1, 0), localFront: SIMD3(0, 0, 1))

        let moving = speed > 0.35
        let gaitScale = Math.clamp(speed / max(0.1, baseSpeed), 0.55, 1.45)
        SpacemanLoader.setWalking(s, walking: moving && !sniperZoomed && onGround, speedScale: gaitScale)

        let boardDist = length(SIMD2(pos.x - parkedTankPos.x, pos.z - parkedTankPos.z))
        if boardDist < MissionConfig.boardRange {
            interactionPrompt = "BOARD (E)"
        } else if let near = nearestCaveMouth(to: pos), near.d < MissionConfig.caveEnterRadius + 1.5 {
            interactionPrompt = near.looted ? "CAVE EMPTY" : "ENTER CAVE (E)"
        }
    }

    private func nearestCaveMouth(to pos: SIMD3<Float>) -> (index: Int, d: Float, looted: Bool)? {
        var best: (Int, Float, Bool)?
        for (i, c) in caves.enumerated() {
            let m = c.mouth.simdPosition
            let d = length(SIMD2(pos.x - m.x, pos.z - m.z))
            if best == nil || d < best!.1 {
                best = (i, d, c.looted)
            }
        }
        return best.map { (index: $0.0, d: $0.1, looted: $0.2) }
    }

    private func tryEnterNearbyCave(input: GameInputState) {
        guard controlMode == .onFoot, let s = spaceman else { return }
        guard let near = nearestCaveMouth(to: s.simdPosition), near.d < MissionConfig.caveEnterRadius else { return }
        guard !near.looted else { return }
        // Explicit search — don't auto-walk into the pile (clips the camera).
        guard input.takePressed else { return }
        enterCave(near.index)
    }

    private func spawnCaves() {
        caves.removeAll()
        for site in CaveSite.allCases {
            let y = sampler.height(x: site.mouthXZ.x, z: site.mouthXZ.y)
            let mouth = CaveBuilder.makeMouth(site: site, groundY: y)
            scene.rootNode.addChildNode(mouth)
            solids.append(CaveBuilder.mouthSolid(site: site, groundY: y))
            caves.append(CaveRuntime(site: site, mouth: mouth, looted: false))
        }
    }

    private func enterCave(_ index: Int) {
        guard caves.indices.contains(index), controlMode == .onFoot else { return }
        let site = caves[index].site
        if let s = spaceman {
            caveEnterPos = s.simdPosition
            caveEnterYaw = yaw
        } else {
            let m = caves[index].mouth.simdPosition
            caveEnterPos = m + SIMD3(0, 0, 4)
            caveEnterYaw = yaw
        }
        // Freeze the overworld camera — do not teleport into a 3D interior.
        caveCamPos = camPos
        activeCaveIndex = index
        cavePrizeKind = site.loot
        cavePrizeLooted = caves[index].looted

        if let s = spaceman {
            s.isHidden = true
        }
        velocityXZ = .zero
        speed = 0
        sniperZoomed = false
        gunPitch = 0
        controlMode = .cave
        vehicleName = "CAVE"
        bannerOverlay = nil
        bannerTimer = 0
        interactionPrompt = caves[index].looted ? "LEAVE (L)" : "TAKE (E)  ·  LEAVE (L)"
        if !caves[index].looted {
            presentCaveShopPrize(site.loot)
        }
    }

    private func presentCaveShopPrize(_ kind: CaveLootKind) {
        clearCaveShopPrize()
        guard CaveBuilder.usesFloatingShopPrize(kind) else { return }

        // HUD hole should show prize on pure black — hide shrine / sky / pads.
        caveShopHiddenWorld.removeAll()
        for child in scene.rootNode.childNodes where child !== cameraNode {
            guard !child.isHidden else { continue }
            child.isHidden = true
            caveShopHiddenWorld.append(child)
        }
        for name in ["sky", "skyNear", "planet", "moon"] {
            if let n = cameraNode.childNode(withName: name, recursively: false), !n.isHidden {
                n.isHidden = true
                caveShopHiddenWorld.append(n)
            }
        }
        scene.background.contents = NSColor.black
        // Dark void + one lit mesh makes HDR exposure climb — lock it for a steady look.
        if let cam = cameraNode.camera, caveShopSavedExposure == nil {
            caveShopSavedExposure = (
                adapt: cam.wantsExposureAdaptation,
                minE: cam.minimumExposure,
                maxE: cam.maximumExposure,
                offset: cam.exposureOffset,
                hdr: cam.wantsHDR
            )
            cam.wantsExposureAdaptation = false
            cam.minimumExposure = 0
            cam.maximumExposure = 0
            cam.exposureOffset = 0
        }

        let root = SCNNode()
        root.name = "caveShopPrizeRoot"

        // Full-frustum black card just behind the prize (world already hidden).
        let card = SCNPlane(width: 40, height: 30)
        let cardMat = SCNMaterial()
        cardMat.lightingModel = .constant
        cardMat.diffuse.contents = NSColor.black
        cardMat.isDoubleSided = true
        card.materials = [cardMat]
        let cardNode = SCNNode(geometry: card)
        cardNode.position = SCNVector3(0, 0, -3.2)
        cardNode.categoryBitMask = 0
        root.addChildNode(cardNode)

        let prize = CaveBuilder.makeShopPrize(kind)
        CaveBuilder.tagShopPrizeLighting(prize)
        switch kind {
        case .nukeToken:
            prize.eulerAngles.x = 0.35
            prize.eulerAngles.z = 0.4
        case .lemon, .raspberryBrigade:
            prize.eulerAngles.y = 0.55
        case .peelPack, .zombiePack:
            break
        }

        let holder = SCNNode()
        holder.addChildNode(prize)
        let (minB, maxB) = holder.boundingBox
        holder.pivot = SCNMatrix4MakeTranslation(
            (minB.x + maxB.x) * 0.5,
            (minB.y + maxB.y) * 0.5,
            (minB.z + maxB.z) * 0.5
        )
        holder.position = SCNVector3(0, 0, -2.4)
        CaveBuilder.tagShopPrizeLighting(holder)
        root.addChildNode(holder)

        // Fixed key + fill in camera space — direction never drifts with the overworld sun.
        let mask = CaveBuilder.shopPrizeLightCategory
        let key = SCNNode()
        key.name = "caveShopKey"
        key.light = SCNLight()
        key.light?.type = .directional
        key.light?.intensity = 720
        key.light?.color = NSColor(calibratedRed: 1.0, green: 0.96, blue: 0.88, alpha: 1)
        key.light?.categoryBitMask = mask
        key.eulerAngles = SCNVector3(-0.85, 0.55, 0)
        root.addChildNode(key)

        let fill = SCNNode()
        fill.name = "caveShopFill"
        fill.light = SCNLight()
        fill.light?.type = .ambient
        fill.light?.intensity = 180
        fill.light?.color = NSColor(calibratedRed: 0.55, green: 0.55, blue: 0.58, alpha: 1)
        fill.light?.categoryBitMask = mask
        root.addChildNode(fill)

        cameraNode.addChildNode(root)
        caveShopPrize = root
    }

    private func clearCaveShopPrize() {
        caveShopPrize?.removeFromParentNode()
        caveShopPrize = nil
        for n in caveShopHiddenWorld {
            n.isHidden = false
        }
        caveShopHiddenWorld.removeAll()
        if let saved = caveShopSavedExposure, let cam = cameraNode.camera {
            cam.wantsExposureAdaptation = saved.adapt
            cam.minimumExposure = saved.minE
            cam.maximumExposure = saved.maxE
            cam.exposureOffset = saved.offset
            cam.wantsHDR = saved.hdr
        }
        caveShopSavedExposure = nil
    }

    private func updateCaveInterior(dt: Float, input: GameInputState) {
        guard let idx = activeCaveIndex, caves.indices.contains(idx) else { return }
        sniperCool = max(0, sniperCool - dt)
        sniperZoomed = false
        velocityXZ = .zero
        speed = 0
        cavePrizeKind = caves[idx].site.loot
        cavePrizeLooted = caves[idx].looted

        let looted = caves[idx].looted
        if looted {
            interactionPrompt = "LEAVE (L)"
            if input.leavePressed || input.takePressed {
                exitCave(tookLoot: false)
            }
        } else {
            interactionPrompt = "TAKE (E)  ·  LEAVE (L)"
            if input.takePressed {
                takeCaveLoot(idx)
            } else if input.leavePressed {
                exitCave(tookLoot: false)
            }
        }
    }

    private func takeCaveLoot(_ index: Int) {
        guard caves.indices.contains(index), !caves[index].looted else { return }
        caves[index].looted = true
        cavePrizeLooted = true
        let site = caves[index].site
        switch site.loot {
        case .zombiePack:
            zombieCharges += CaveBuilder.zombiePackReward
        case .lemon:
            let mouth = caves[index].mouth.simdPosition
            spawnTank(
                kind: .lemon,
                faction: .friendly,
                at: SIMD2(mouth.x + 4, mouth.z + 2),
                home: SIMD2(mouth.x, mouth.z),
                scale: 1.65,
                menace: 0
            )
        case .nukeToken:
            airstrikeTokens += 1
        case .peelPack:
            grenadeAmmo += MissionConfig.grenadeAmmoCaveReward
        case .raspberryBrigade:
            let live = liveCount(for: .raspberry)
            let slots = max(0, MissionConfig.raspberryLiveCap - live)
            let n = min(CaveBuilder.raspberryBrigadeReward, slots)
            if n > 0 {
                spawnRaspberryBrigade(count: n)
            }
        }
        bannerOverlay = site.takeBanner
        bannerTimer = 2.4
        exitCave(tookLoot: true)
    }

    private func exitCave(tookLoot: Bool) {
        guard activeCaveIndex != nil else { return }
        activeCaveIndex = nil
        cavePrizeKind = nil
        cavePrizeLooted = false
        clearCaveShopPrize()
        let s = ensureSpaceman()
        let ground = sampler.height(x: caveEnterPos.x, z: caveEnterPos.z)
        s.isHidden = false
        s.simdPosition = SIMD3(caveEnterPos.x, ground, caveEnterPos.z)
        yaw = caveEnterYaw
        heading = caveEnterYaw
        velocityXZ = .zero
        speed = 0
        controlMode = .onFoot
        vehicleName = "SPACEMAN"
        let forward = Math.forwardXZ(yaw: yaw)
        camPos = s.simdPosition - forward * 4.2 + SIMD3(0, 2.2, 0)
        cameraNode.simdPosition = camPos
        cameraNode.camera?.zFar = CGFloat(MissionConfig.viewDistance)
        if !tookLoot, bannerTimer <= 0 {
            bannerOverlay = "LEFT CAVE"
            bannerTimer = 1.0
        }
    }

    private func updateSniper(dt: Float, input: GameInputState) {
        guard controlMode == .onFoot else {
            sniperZoomed = false
            sniperReticleHot = false
            sniperScopeReadout = ""
            return
        }
        sniperCool = max(0, sniperCool - dt)

        if input.sniperTogglePressed {
            sniperZoomed.toggle()
            if sniperZoomed {
                bannerOverlay = sniperAmmo > 0 ? "SNIPER  \(sniperAmmo)" : "SNIPER  EMPTY"
                bannerTimer = 1.2
            } else {
                bannerOverlay = "SNIPER  OFF"
                bannerTimer = 0.8
                sniperReticleHot = false
            }
        }

        if sniperZoomed {
            if let lock = sniperOrbUnderReticle() {
                sniperReticleHot = true
                let live = BaseBuilder.liveSniperOrbs(on: units[lock.unitIndex].node).count
                sniperScopeReadout = "ON TARGET  \(4 - live)/4"
            } else {
                sniperReticleHot = false
                let d = nearestSniperOrbDistance()
                if d <= MissionConfig.sniperMaxRange {
                    sniperScopeReadout = String(format: "RANGE  %.0f", d)
                } else {
                    sniperScopeReadout = "NO TARGET"
                }
            }
        } else {
            sniperReticleHot = false
            sniperScopeReadout = ""
        }

        guard sniperZoomed else { return }
        guard input.fire, sniperCool <= 0 else { return }
        if sniperAmmo <= 0 {
            bannerOverlay = "LASER EMPTY"
            bannerTimer = 1.0
            sniperCool = 0.5
            return
        }
        sniperCool = MissionConfig.sniperCool
        sniperAmmo -= 1
        fireSniperShot()
    }

    /// Camera look ray — matches the scoped view (eye sits in front of the face).
    private func sniperAimRay() -> (origin: SIMD3<Float>, dir: SIMD3<Float>) {
        let dir = lookAim()
        if sniperZoomed, let s = spaceman {
            let origin = s.simdPosition + SIMD3(0, 1.58, 0) + dir * 1.35
            return (origin, dir)
        }
        if let s = spaceman, !s.isHidden {
            return (s.simdPosition + SIMD3(0, 1.55, 0), dir)
        }
        let m = cameraNode.simdWorldTransform
        let origin = SIMD3(m.columns.3.x, m.columns.3.y, m.columns.3.z)
        return (origin, dir)
    }

    /// Nearest live disco-orb distance — for range readout.
    private func nearestSniperOrbDistance() -> Float {
        let origin: SIMD3<Float>
        if let s = spaceman {
            origin = s.simdPosition + SIMD3(0, 1.4, 0)
        } else {
            origin = cameraNode.simdWorldPosition
        }
        var best = Float.greatestFiniteMagnitude
        for ui in units.indices where units[ui].alive && units[ui].faction == .enemy && units[ui].role == .recycler {
            for orb in BaseBuilder.liveSniperOrbs(on: units[ui].node) {
                best = min(best, distance(origin, orb.simdWorldPosition))
            }
        }
        return best
    }

    /// Live disco orb under the reticle — only if the crosshair is actually on the ball.
    private func sniperOrbUnderReticle() -> (unitIndex: Int, orb: SCNNode, position: SIMD3<Float>, distance: Float)? {
        let (origin, dir) = sniperAimRay()
        var best: (Int, SCNNode, SIMD3<Float>, Float)?
        let hitR = MissionConfig.sniperOrbHitRadius
        for ui in units.indices where units[ui].alive && units[ui].faction == .enemy && units[ui].role == .recycler {
            for orb in BaseBuilder.liveSniperOrbs(on: units[ui].node) {
                let c = orb.simdWorldPosition
                let to = c - origin
                let along = dot(to, dir)
                guard along > 2, along <= MissionConfig.sniperMaxRange else { continue }
                let closest = origin + dir * along
                let miss = length(closest - c)
                // Strict: must be on the glowing ball, not anywhere on the mothership.
                guard miss <= hitR else { continue }
                if best == nil || along < best!.3 {
                    best = (ui, orb, c, along)
                }
            }
        }
        return best.map { (unitIndex: $0.0, orb: $0.1, position: $0.2, distance: $0.3) }
    }

    private func fireSniperShot() {
        let (origin, dir) = sniperAimRay()
        let lock = sniperOrbUnderReticle()
        var end: SIMD3<Float>
        if let lock {
            end = lock.position
        } else {
            end = origin + dir * MissionConfig.sniperMaxRange
            let ground = sampler.height(x: end.x, z: end.z)
            if end.y < ground {
                end = sniperGroundImpact(origin: origin, dir: dir) ?? SIMD3(end.x, ground + 0.3, end.z)
            }
        }

        spawnSniperTracer(from: origin, to: end)

        if let lock, units.indices.contains(lock.unitIndex), units[lock.unitIndex].alive {
            resolveSniperOrbHit(unitIndex: lock.unitIndex, orb: lock.orb, at: end)
        } else {
            spawnSniperImpact(at: end, cracked: false)
            shake = max(shake, 0.12)
        }
    }

    /// Instant red beam. No camera follow — the view stays on the spaceman.
    private func spawnSniperTracer(from origin: SIMD3<Float>, to end: SIMD3<Float>) {
        let delta = end - origin
        let len = length(delta)
        guard len > 0.4, len.isFinite else { return }
        let dir = delta / len
        let beam = SCNCylinder(radius: 0.045, height: CGFloat(len))
        let mat = SCNMaterial()
        mat.lightingModel = .constant
        let laser = NSColor(calibratedRed: 1.0, green: 0.22, blue: 0.12, alpha: 1)
        mat.diffuse.contents = laser
        mat.emission.contents = laser
        mat.emission.intensity = 2.0
        beam.materials = [mat]
        let node = SCNNode(geometry: beam)
        node.name = "sniperTracer"
        node.simdPosition = (origin + end) * 0.5
        // Cylinder axis is +Y. `simd_quatf(from:to:)` stays valid when the shot is straight down.
        node.simdOrientation = simd_quatf(from: SIMD3(0, 1, 0), to: dir)
        scene.rootNode.addChildNode(node)
        node.runAction(.sequence([
            .fadeOut(duration: 0.12),
            .removeFromParentNode(),
        ]))
    }

    private func resolveSniperOrbHit(unitIndex ui: Int, orb: SCNNode, at point: SIMD3<Float>) {
        BaseBuilder.destroySniperOrb(orb)
        let hitPos = orb.simdWorldPosition
        spawnExplosion(at: hitPos, radius: 3.2)
        spawnSniperImpact(at: hitPos, cracked: true)
        spawnHitSpark(at: hitPos)
        orb.removeFromParentNode()
        shake = max(shake, 0.45)

        let dmg = units[ui].maxHealth * MissionConfig.sniperOrbDamageFrac
        units[ui].health = max(1, units[ui].health - dmg)

        let remaining = BaseBuilder.liveSniperOrbs(on: units[ui].node).count
        if remaining == 0 {
            bannerOverlay = "ORBS DOWN — RECYCLER WEAKENED"
            bannerTimer = 2.2
            shake = max(shake, 0.7)
            spawnExplosion(at: units[ui].node.simdPosition + SIMD3(0, 3, 0), radius: 5.5)
        } else {
            bannerOverlay = "ORB HIT  \(4 - remaining)/4"
            bannerTimer = 1.4
        }
        refreshNearestRecyclerHUD()
    }

    private func sniperGroundImpact(origin: SIMD3<Float>, dir: SIMD3<Float>) -> SIMD3<Float>? {
        let steps = 40
        let stepLen = MissionConfig.sniperMaxRange / Float(steps)
        var prev = origin
        for i in 1...steps {
            let p = origin + dir * (stepLen * Float(i))
            let g = sampler.height(x: p.x, z: p.z)
            if p.y <= g + 0.2 {
                let dy = p.y - prev.y
                let t = abs(dy) > 0.0001 ? Math.clamp((g + 0.2 - prev.y) / dy, 0, 1) : 1
                return prev + (p - prev) * t
            }
            prev = p
        }
        return nil
    }

    private func spawnSniperImpact(at p: SIMD3<Float>, cracked: Bool) {
        let color = cracked
            ? NSColor(calibratedRed: 1, green: 0.35, blue: 0.1, alpha: 1)
            : NSColor(calibratedRed: 1, green: 0.55, blue: 0.2, alpha: 1)
        let flash = SCNNode(geometry: SCNSphere(radius: cracked ? 1.1 : 0.55))
        flash.geometry?.materials = [Self.glow(color)]
        flash.simdPosition = p
        scene.rootNode.addChildNode(flash)
        flash.runAction(.sequence([
            .group([
                .scale(to: cracked ? 2.2 : 1.4, duration: 0.16),
                .fadeOut(duration: 0.22),
            ]),
            .removeFromParentNode(),
        ]))
        if cracked {
            spawnExplosion(at: p, radius: 2.8)
            spawnHitSpark(at: p)
        } else {
            spawnHitSpark(at: p)
        }
    }

    private func syncPilotBody() {
        guard let idx = pilotedUnitIndex, units.indices.contains(idx), units[idx].alive else { return }
        units[idx].node.simdPosition = tank.simdPosition
        let fwd = Math.forwardXZ(yaw: yaw)
        units[idx].node.simdLook(at: tank.simdPosition + fwd, up: SIMD3(0, 1, 0), localFront: SIMD3(0, 0, 1))
        units[idx].heading = yaw
    }

    private func toggleEnterVehicle() {
        toggleEjectOrBoard()
    }

    private func enterVehicle(_ idx: Int) {
        guard units.indices.contains(idx), units[idx].alive, units[idx].enterable else { return }
        parkedTankPos = tank.simdPosition
        parkedTankYaw = yaw
        bananaHull = tankVisual
        tankVisual?.isHidden = true
        let p = units[idx].node.simdPosition
        tank.simdPosition = p
        yaw = units[idx].heading
        heading = yaw
        pilotedUnitIndex = idx
        vehicleName = units[idx].displayName
        verticalVelocity = 0
        onGround = false
        cameraMode = .chase
        shake = max(shake, 0.15)
    }

    private func exitVehicle(force: Bool) {
        guard let idx = pilotedUnitIndex else { return }
        let landerPos = tank.simdPosition
        if units.indices.contains(idx), units[idx].alive {
            units[idx].node.simdPosition = landerPos
            units[idx].heading = yaw
        }
        let drop = force ? landerPos : landerPos + Math.forwardXZ(yaw: yaw) * -4
        let y = sampler.height(x: drop.x, z: drop.z)
        tank.simdPosition = SIMD3(drop.x, y, drop.z)
        tankVisual?.isHidden = cameraMode == .cockpit
        pilotedUnitIndex = nil
        vehicleName = "TANK"
        verticalVelocity = 0
        onGround = true
        jetFuel = min(1, jetFuel + 0.25)
    }

    private static func glow(_ color: NSColor) -> SCNMaterial {
        let mat = SCNMaterial()
        mat.lightingModel = .constant
        mat.diffuse.contents = color
        mat.emission.contents = color
        mat.fillMode = .fill
        return mat
    }

    private func explodeFruit(_ kind: FruitKind, at origin: SIMD3<Float>, heavy: Bool) {
        spawnExplosion(at: origin, radius: heavy ? 5.5 : 3.6)
        spawnJuiceSplat(at: origin, color: kind.fleshColor, scale: heavy ? 2.4 : 1.6)

        let peel = chunkMaterial(kind.peelColor)
        let flesh = chunkMaterial(kind.fleshColor)
        let metal = chunkMaterial(NSColor(calibratedWhite: 0.12, alpha: 1), metalness: 0.55)
        let count = heavy ? 22 : 16
        for i in 0..<count {
            let usePeel = i % 3 != 1
            let size = debrisRng.nextFloat(in: 0.12 ... (heavy ? 0.42 : 0.3))
            let geo: SCNGeometry
            if i % 4 == 0 {
                geo = SCNSphere(radius: CGFloat(size * 0.55))
            } else {
                geo = SCNBox(
                    width: CGFloat(size),
                    height: CGFloat(size * debrisRng.nextFloat(in: 0.45 ... 1.1)),
                    length: CGFloat(size * debrisRng.nextFloat(in: 0.5 ... 1.2)),
                    chamferRadius: 0.02
                )
            }
            geo.materials = [i % 5 == 0 ? metal : (usePeel ? peel : flesh)]
            let node = SCNNode(geometry: geo)
            node.simdPosition = origin + SIMD3(
                debrisRng.nextFloat(in: -0.35 ... 0.35),
                debrisRng.nextFloat(in: 0 ... 0.5),
                debrisRng.nextFloat(in: -0.35 ... 0.35)
            )
            scene.rootNode.addChildNode(node)
            let burst: Float = heavy ? 18 : 13
            debris.append(DebrisState(
                node: node,
                velocity: SIMD3(
                    debrisRng.nextFloat(in: -burst ... burst),
                    debrisRng.nextFloat(in: 6 ... (heavy ? 16 : 12)),
                    debrisRng.nextFloat(in: -burst ... burst)
                ),
                life: debrisRng.nextFloat(in: 0.9 ... 1.45),
                spin: SIMD3(
                    debrisRng.nextFloat(in: -10 ... 10),
                    debrisRng.nextFloat(in: -10 ... 10),
                    debrisRng.nextFloat(in: -8 ... 8)
                )
            ))
        }
    }

    private func chunkMaterial(_ color: NSColor, metalness: Float = 0.04) -> SCNMaterial {
        let m = SCNMaterial()
        m.lightingModel = .physicallyBased
        m.diffuse.contents = color
        m.roughness.contents = NSNumber(value: 0.62)
        m.metalness.contents = NSNumber(value: metalness)
        return m
    }

    private func spawnJuiceSplat(at p: SIMD3<Float>, color: NSColor, scale: Float) {
        let ground = sampler.height(x: p.x, z: p.z)
        let disc = SCNCylinder(radius: 0.55, height: 0.04)
        let mat = SCNMaterial()
        mat.lightingModel = .constant
        mat.diffuse.contents = color.withAlphaComponent(0.85)
        mat.emission.contents = color.withAlphaComponent(0.25)
        disc.materials = [mat]
        let node = SCNNode(geometry: disc)
        node.simdPosition = SIMD3(p.x, ground + 0.03, p.z)
        scene.rootNode.addChildNode(node)
        node.runAction(.sequence([
            .group([
                .scale(to: CGFloat(scale), duration: 0.16),
                .fadeOut(duration: 0.85),
            ]),
            .removeFromParentNode(),
        ]))
    }

    private func updateDebris(dt: Float) {
        for i in debris.indices {
            var d = debris[i]
            d.velocity.y -= 28 * dt
            var p = d.node.simdPosition + d.velocity * dt
            let ground = sampler.height(x: p.x, z: p.z)
            if p.y < ground + 0.04 {
                p.y = ground + 0.04
                d.velocity.y *= -0.22
                d.velocity.x *= 0.62
                d.velocity.z *= 0.62
            }
            d.node.simdPosition = p
            d.node.eulerAngles.x += CGFloat(d.spin.x * dt)
            d.node.eulerAngles.y += CGFloat(d.spin.y * dt)
            d.node.eulerAngles.z += CGFloat(d.spin.z * dt)
            d.life -= dt
            d.node.opacity = CGFloat(Math.clamp(d.life / 0.28, 0, 1))
            debris[i] = d
        }
        for d in debris where d.life <= 0 {
            d.node.removeFromParentNode()
        }
        debris.removeAll { $0.life <= 0 }
    }

    @discardableResult
    private func pushOutOfRocks(
        _ pos: inout SIMD3<Float>,
        radius: Float,
        height: Float,
        cancelVelocity: Bool
    ) -> Bool {
        var hit = false
        for rock in solids {
            if pos.y > rock.top - 0.1 { continue }
            if pos.y + height < rock.bottom { continue }
            let dx = pos.x - rock.x
            let dz = pos.z - rock.z
            let c = cos(rock.yaw)
            let s = sin(rock.yaw)
            let lx = dx * c + dz * s
            let lz = -dx * s + dz * c
            let hx = rock.halfW + radius
            let hz = rock.halfD + radius
            guard abs(lx) < hx, abs(lz) < hz else { continue }
            hit = true
            let ox = hx - abs(lx)
            let oz = hz - abs(lz)
            var nlx = lx
            var nlz = lz
            if ox < oz {
                nlx = lx >= 0 ? hx : -hx
            } else {
                nlz = lz >= 0 ? hz : -hz
            }
            pos.x = rock.x + nlx * c - nlz * s
            pos.z = rock.z + nlx * s + nlz * c
            if cancelVelocity {
                let out = SIMD3(pos.x - rock.x, 0, pos.z - rock.z)
                let n = length(out) > 0.001 ? normalize(out) : SIMD3(0, 0, 1)
                let vn = simd_dot(velocityXZ, n)
                if vn < 0 {
                    velocityXZ -= n * vn
                }
                velocityXZ *= 0.82
            }
        }
        return hit
    }

    /// Cylinder push so the player can't drive/walk through tanks, towers, recyclers.
    @discardableResult
    private func pushOutOfUnits(
        _ pos: inout SIMD3<Float>,
        radius: Float,
        height: Float,
        cancelVelocity: Bool,
        skipUnitIndex: Int?
    ) -> Bool {
        var hit = false
        let playerBottom = pos.y
        let playerTop = pos.y + height
        for i in units.indices where units[i].alive {
            if let skip = skipUnitIndex, i == skip { continue }
            let u = units[i]
            // CLOBBERIN' TIME: smash through enemy tanks/hovers (damage handles the rest).
            if isClobbering,
               u.faction == .enemy,
               u.role == .tank || u.role == .hover
            {
                continue
            }
            // Friendly tanks / escorts yield — player isn't blocked; they get shoved aside in AI.
            if u.faction == .friendly, u.role == .tank || u.role == .hover {
                continue
            }
            let bodyR = driveFootprints.indices.contains(i)
                ? max(unitBodyRadius(u), driveFootprints[i])
                : unitBodyRadius(u)
            let bodyH = unitBodyHeight(u)
            let c = u.node.simdPosition
            let unitBottom = c.y
            let unitTop = unitBottom + bodyH
            if playerBottom > unitTop - 0.1 { continue }
            if playerTop < unitBottom + 0.1 { continue }
            var delta = SIMD3(pos.x - c.x, 0, pos.z - c.z)
            let dist = length(delta)
            let minDist = radius + bodyR
            guard dist < minDist else { continue }
            hit = true
            if dist > 0.01 {
                delta = (delta / dist) * minDist
            } else {
                delta = SIMD3(minDist, 0, 0)
            }
            pos.x = c.x + delta.x
            pos.z = c.z + delta.z
            if cancelVelocity {
                let n = length(delta) > 0.001 ? normalize(delta) : SIMD3(1, 0, 0)
                let vn = simd_dot(velocityXZ, n)
                if vn < 0 {
                    velocityXZ -= n * vn
                }
                velocityXZ *= 0.78
            }
        }
        return hit
    }

    private func hitsRock(_ p: SIMD3<Float>, radius: Float) -> Bool {
        for rock in solids {
            if p.y > rock.top + radius { continue }
            if p.y < rock.bottom - radius { continue }
            let dx = p.x - rock.x
            let dz = p.z - rock.z
            let c = cos(rock.yaw)
            let s = sin(rock.yaw)
            let lx = dx * c + dz * s
            let lz = -dx * s + dz * c
            if abs(lx) < rock.halfW + radius, abs(lz) < rock.halfD + radius {
                return true
            }
        }
        return false
    }

    private func clampToMap() {
        let half = worldSize * 0.5 - 8
        var p = tank.simdPosition
        var hit = false
        if p.x > half { p.x = half; hit = true }
        if p.x < -half { p.x = -half; hit = true }
        if p.z > half { p.z = half; hit = true }
        if p.z < -half { p.z = -half; hit = true }
        if hit {
            tank.simdPosition = p
            if abs(velocityXZ.x) > 0, (p.x >= half - 0.01 || p.x <= -half + 0.01) {
                velocityXZ.x = 0
            }
            if abs(velocityXZ.z) > 0, (p.z >= half - 0.01 || p.z <= -half + 0.01) {
                velocityXZ.z = 0
            }
            speed = length(velocityXZ)
        }
    }

    private func refreshReadoutsIfDue(dt: Float) {
        // Every sim frame, before the HUD timer can sample the flag.
        refreshMothershipYardUnlock()
        hudReadoutWait += dt
        let period = Float(1.0 / max(1.0, MissionConfig.powerSaverHUDHz))
        guard hudReadoutWait >= period else { return }
        hudReadoutWait = 0
        refreshBlips()
        refreshTargetReadout()
        refreshNearestRecyclerHUD()
    }

    private func refreshBlips() {
        let origin: SIMD3<Float>
        if controlMode == .onFoot, let s = spaceman {
            origin = s.simdPosition
        } else {
            origin = tank.simdPosition
        }
        let tx = origin.x
        let tz = origin.z
        // Enemy recyclers → baseRadarMarks. Banana Palace → homeRadarMark (yellow).
        radarBlips = units.compactMap { u in
            guard u.alive else { return nil }
            if u.role == .recycler { return nil }
            let kind: BlipKind
            switch u.role {
            case .recycler: kind = .recycler
            case .tower: kind = .tower
            case .tank, .hover: kind = .tank
            }
            return RadarBlip(
                x: Float(u.node.position.x) - tx,
                z: Float(u.node.position.z) - tz,
                friendly: u.faction == .friendly,
                kind: kind
            )
        }
        for cave in caves where !cave.looted {
            let m = cave.mouth.simdPosition
            let dx = m.x - tx
            let dz = m.z - tz
            guard (dx * dx + dz * dz) <= MissionConfig.caveRadarRange * MissionConfig.caveRadarRange else { continue }
            radarBlips.append(RadarBlip(
                x: dx,
                z: dz,
                friendly: false,
                kind: .cave
            ))
        }

        let range = MissionConfig.radarRange
        func rimClamp(_ dx: Float, _ dz: Float) -> (Float, Float) {
            let dist = hypot(dx, dz)
            guard dist > range, dist > 0.001 else { return (dx, dz) }
            let s = range / dist
            return (dx * s, dz * s)
        }

        if let homeUnit = homeRecyclerUnit(), homeUnit.alive {
            let h = homeUnit.node.simdPosition
            let clamped = rimClamp(h.x - tx, h.z - tz)
            homeRadarMark = (clamped.0, clamped.1)
        } else {
            homeRadarMark = nil
        }

        var marks: [BaseRadarMark] = []
        for idx in enemyRecyclerIndices where units.indices.contains(idx) && units[idx].alive {
            guard let pad = units[idx].assaultPad else { continue }
            let e = units[idx].node.simdPosition
            let dx = e.x - tx
            let dz = e.z - tz
            let dist = hypot(dx, dz)
            let onRim = dist > range
            let clamped = rimClamp(dx, dz)
            marks.append(BaseRadarMark(
                x: clamped.0,
                z: clamped.1,
                campaignIndex: pad.campaignIndex,
                color: pad.mothershipTheme.pipColor,
                onRim: onRim,
                showDigit: true
            ))
        }
        baseRadarMarks = marks

        // Nearest base for any leftover nav consumers; rim ticks come from base marks.
        var bestNav: (x: Float, z: Float, d: Float)?
        for idx in enemyRecyclerIndices where units[idx].alive {
            let e = units[idx].node.simdPosition
            let dx = e.x - tx
            let dz = e.z - tz
            let d = dx * dx + dz * dz
            if bestNav == nil || d < bestNav!.d {
                bestNav = (dx, dz, d)
            }
        }
        if let bestNav {
            navToEnemyBase = (bestNav.x, bestNav.z)
        } else {
            navToEnemyBase = nil
        }
    }

    private func refreshNearestRecyclerHUD() {
        let tx = Float(tank.position.x)
        let tz = Float(tank.position.z)
        var best: (i: Int, d: Float)?
        for idx in enemyRecyclerIndices where units[idx].alive {
            let p = units[idx].node.simdPosition
            let d = (p.x - tx) * (p.x - tx) + (p.z - tz) * (p.z - tz)
            if best == nil || d < best!.d {
                best = (idx, d)
            }
        }
        recyclersAlive = enemyRecyclerIndices.filter { units[$0].alive }.count
        if let best {
            let u = units[best.i]
            enemyBaseHealth = u.health
            enemyBaseMaxHealth = u.maxHealth
        } else {
            enemyBaseHealth = 0
            enemyBaseMaxHealth = 1
        }
        for pad in AssaultPad.allCases {
            let alive = enemyRecyclerIndices.contains { units[$0].alive && units[$0].assaultPad == pad }
            recyclerPips[pad.rawValue] = alive
        }
    }

    private func refreshTargetReadout() {
        let aim = aimPoint(distance: 70)
        var best: (i: Int, d: Float)?
        for (i, u) in units.enumerated() where u.alive && u.faction == .enemy {
            let c = unitHitCenter(u)
            let d = distance(aim, c)
            let maxD: Float
            switch u.role {
            case .recycler:
                maxD = max(18, meshHitRadius(u.node) * 0.9)
            case .tower:
                // Large disco / rosechrome meshes need a wide lock window.
                maxD = u.towerWeapon == .discoBall ? 22 : 14
            default:
                if u.fruit == .marauder {
                    maxD = max(12, meshHitRadius(u.node) * 0.85)
                } else {
                    maxD = 5 * max(1, u.baseScale)
                }
            }
            if d < maxD, best == nil || d < best!.d {
                best = (i, d)
            }
        }
        if let best {
            let u = units[best.i]
            targetReadout = TargetReadout(name: u.displayName, healthFrac: max(0, u.health / u.maxHealth))
        } else {
            targetReadout = nil
        }
    }
}

private func mix(_ a: SIMD3<Float>, _ b: SIMD3<Float>, t: Float) -> SIMD3<Float> {
    a + (b - a) * t
}

/// Bilinear luminance samples from an equirect moon map (v = 0 at north pole).
private struct MoonHeightSampler {
    private let width: Int
    private let height: Int
    private let bytesPerRow: Int
    private let pixels: [UInt8]

    init(image: NSImage) {
        guard let cg = image.cgImage(forProposedRect: nil, context: nil, hints: nil) else {
            width = 1
            height = 1
            bytesPerRow = 4
            pixels = [0, 0, 0, 255]
            return
        }
        width = cg.width
        height = cg.height
        bytesPerRow = width * 4
        var buf = [UInt8](repeating: 0, count: bytesPerRow * height)
        let cs = CGColorSpaceCreateDeviceRGB()
        if let ctx = CGContext(
            data: &buf,
            width: width,
            height: height,
            bitsPerComponent: 8,
            bytesPerRow: bytesPerRow,
            space: cs,
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ) {
            // Match NSImage top-left (north) to buffer row 0.
            ctx.translateBy(x: 0, y: CGFloat(height))
            ctx.scaleBy(x: 1, y: -1)
            ctx.draw(cg, in: CGRect(x: 0, y: 0, width: width, height: height))
        }
        pixels = buf
    }

    func luminance(u: Float, v: Float) -> Float {
        let uf = (u - floor(u)) * Float(width)
        let vf = min(1, max(0, v)) * Float(max(height - 1, 0))
        let x0 = Int(uf) % width
        let x1 = (x0 + 1) % width
        let y0 = min(height - 1, max(0, Int(vf)))
        let y1 = min(height - 1, y0 + 1)
        let tx = uf - floor(uf)
        let ty = vf - Float(y0)

        func lum(_ x: Int, _ y: Int) -> Float {
            let i = y * bytesPerRow + x * 4
            let r = Float(pixels[i])
            let g = Float(pixels[i + 1])
            let b = Float(pixels[i + 2])
            return (0.2126 * r + 0.7152 * g + 0.0722 * b) / 255
        }

        let a = lum(x0, y0) * (1 - tx) + lum(x1, y0) * tx
        let b = lum(x0, y1) * (1 - tx) + lum(x1, y1) * tx
        return a * (1 - ty) + b * ty
    }
}
