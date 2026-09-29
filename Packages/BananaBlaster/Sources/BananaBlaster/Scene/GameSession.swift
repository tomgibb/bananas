import AppKit
import Foundation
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
    private(set) var heading: Float = 0
    private(set) var radarBlips: [RadarBlip] = []
    private(set) var score: Int = 0
    private(set) var grenadeCharge: Float = 0
    /// Zombie convert charges left this Instant Action.
    private(set) var zombieCharges: Int = MissionConfig.zombieChargesStart
    /// Seconds until the next zombie round can fire.
    private(set) var zombieCool: Float = 0
    /// Remaining forcefield time in seconds (0 = none). Max 30.
    private(set) var shieldTime: Float = 0
    private(set) var missionState: MissionState = .title
    private(set) var enemyBaseHealth: Float = AssaultPad.orangeGrove.recyclerHP
    private(set) var enemyBaseMaxHealth: Float = AssaultPad.orangeGrove.recyclerHP
    private(set) var recyclersAlive: Int = 6
    private(set) var recyclersTotal: Int = 6
    private(set) var recyclerPips: [Bool] = Array(repeating: true, count: 6)
    private(set) var recyclerPipColors: [NSColor] = AssaultPad.allCases.map(\.mothershipTheme.pipColor)
    private(set) var hostilesAlive: Int = 0
    private(set) var hostilesTotal: Int = MissionConfig.enemyGarrison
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
    private(set) var airstrikeTokens: Int = 0
    /// On-foot sniper targeting (T toggle).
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
    /// Blocky 3D prize hung on the camera while shopping (zombie / big banana).
    private var caveShopPrize: SCNNode?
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
    private var skyMaterial: SCNMaterial?
    private var shake: Float = 0
    private var camPos = SIMD3<Float>(0, 8, 20)
    private var velocityXZ = SIMD3<Float>.zero
    private var bodyPitch: Float = 0
    private var bodyRoll: Float = 0
    private var units: [UnitState] = []
    private var projectiles: [ProjectileState] = []
    private var debris: [DebrisState] = []
    private var scrapPickups: [ScrapPickup] = []
    private var solids: [TerrainSolid] = []
    private var debrisRng = SeededRNG(seed: 77)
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
        /// Converted by zombie round — bodyguards the player tank.
        var isZombie: Bool = false
        /// Pad gun weapon — pink rosechrome vs tall disco beacon.
        var towerWeapon: TowerWeapon = .pinkGlob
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
        case zombie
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
        view.isPlaying = true
        view.loops = true
        view.antialiasingMode = .multisampling4X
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
        heading = 0
        radarBlips = []
        score = 0
        grenadeCharge = 0
        zombieCharges = MissionConfig.zombieChargesStart
        zombieCool = 0
        shieldTime = 0
        missionState = .playing
        enemyBaseHealth = AssaultPad.orangeGrove.recyclerHP
        enemyBaseMaxHealth = AssaultPad.orangeGrove.recyclerHP
        recyclersAlive = AssaultPad.allCases.count
        recyclersTotal = AssaultPad.allCases.count
        recyclerPips = Array(repeating: true, count: AssaultPad.allCases.count)
        recyclerPipColors = AssaultPad.allCases.map(\.mothershipTheme.pipColor)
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
        bananaHull = nil
        spaceman?.removeFromParentNode()
        spaceman = nil
        sniperCool = 0
        sniperZoomed = false
        sniperAmmo = MissionConfig.sniperAmmoMax
        sniperReticleHot = false
        missionClock = 0
        controlMode = .tank
        airstrikeTokens = 0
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
    }

    func renderer(_ renderer: SCNSceneRenderer, updateAtTime time: TimeInterval) {
        let dt: Float
        if let lastTime {
            dt = Float(min(0.05, max(1.0 / 120.0, time - lastTime)))
        } else {
            dt = 1.0 / 60.0
        }
        lastTime = time

        let frame = input.beginFrame()
        if frame.paused && !paused {
            input.clearHeld()
            velocityXZ = .zero
            speed = 0
            grenadeCharge = 0
            grenadeMarker.isHidden = true
        }
        paused = frame.paused
        updateHorizonLight()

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

        guard !paused else {
            setWalkerGait(0)
            return
        }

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
            if respawnTimer <= 0 {
                respawnPlayer()
            }
            refreshBlips()
            refreshTargetReadout()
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
        updateShield(dt: dt)
        serviceAtHome(dt: dt)
        clampToMap()
        }

        refreshBlips()
        refreshTargetReadout()
        refreshNearestRecyclerHUD()
        if bannerTimer > 0 {
            bannerTimer -= dt
            if bannerTimer <= 0 { bannerOverlay = nil }
        }
        if airstrikeBannerLife > 0 {
            airstrikeBannerLife -= dt
            if airstrikeBannerLife <= 0 { airstrikeCallsign = nil }
        }
        damageFX.update(health: health, tank: tank, visual: tankVisual, dt: dt)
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

        if cameraNode.parent == nil {
            cameraNode.camera = SCNCamera()
            cameraNode.camera?.zNear = 0.2
            cameraNode.camera?.zFar = CGFloat(MissionConfig.viewDistance)
            cameraNode.camera?.fieldOfView = 52
            cameraNode.camera?.wantsHDR = true
            cameraNode.camera?.bloomIntensity = 0
        }
        for child in cameraNode.childNodes {
            child.removeFromParentNode()
        }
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
        warmMothership()
        warmSignalCannon()
        deployGarrison()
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
            warmMothership()
            warmSignalCannon()
            deployGarrison()
            bannerOverlay = "BANANA BLASTER"
            bannerTimer = 2.2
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
            bannerOverlay = "BANANA BLASTER"
            bannerTimer = 2.2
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
        let built = TerrainBuilder.make(worldSize: worldSize, resolution: 180)
        sampler = built.sampler
        solids = built.solids
        scene.rootNode.addChildNode(built.node)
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

    private func warmMothership() {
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
        let x: Float = 10
        let z = BaseBuilder.homeXZ.y + 16
        return SIMD3(x, sampler.height(x: x, z: z), z)
    }

    private func spawnMission() {
        units.removeAll()
        enemyRecyclerIndices = []
        recyclerPips = Array(repeating: true, count: AssaultPad.allCases.count)
        recyclerPipColors = AssaultPad.allCases.map(\.mothershipTheme.pipColor)
        recyclersAlive = AssaultPad.allCases.count
        recyclersTotal = AssaultPad.allCases.count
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
            displayName: "BANANA MOTHERSHIP",
            alerted: false,
            assaultPad: nil,
            enterable: false,
            spawnCool: 0,
            spawnReserve: 0,
            moveVel: .zero
        ))

        for pad in AssaultPad.allCases {
            spawnAssaultPad(pad)
        }

        spawnCaves()

        // Allied lemon scouts at home
        let allySpots: [SIMD2<Float>] = [
            SIMD2(BaseBuilder.homeXZ.x - 24, BaseBuilder.homeXZ.y + 10),
            SIMD2(BaseBuilder.homeXZ.x + 26, BaseBuilder.homeXZ.y - 6),
            SIMD2(BaseBuilder.homeXZ.x - 8, BaseBuilder.homeXZ.y + 22),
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

        let liveHostiles = units.filter {
            $0.faction == .enemy && ($0.role == .tank || $0.role == .hover)
        }.count
        let reserveLeft = units
            .filter { $0.faction == .enemy && $0.role == .recycler }
            .reduce(0) { $0 + $1.spawnReserve }
        hostilesAlive = liveHostiles
        hostilesTotal = liveHostiles + reserveLeft
        refreshNearestRecyclerHUD()
    }

    private func spawnAssaultPad(_ pad: AssaultPad) {
        let enemyNode = BaseBuilder.makeRecycler(faction: .enemy, theme: pad.mothershipTheme)
        placeBuilding(enemyNode, at: pad.xz)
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

        for i in 0..<pad.towerCount {
            let ang = Float(i) / Float(max(1, pad.towerCount)) * (.pi * 2) + 0.3
            let ring = MissionConfig.towerRingRadius + Float(pad.menace) * 3
            let spot = SIMD2(pad.xz.x + cos(ang) * ring, pad.xz.y + sin(ang) * (ring * 0.92))
            let tower = BaseBuilder.makeGunTower(faction: .enemy, theme: pad.mothershipTheme)
            placeBuilding(tower, at: spot)
            units.append(UnitState(
                node: tower,
                fruit: nil,
                role: .tower,
                faction: .enemy,
                health: MissionConfig.towerHP + Float(pad.menace) * 55,
                maxHealth: MissionConfig.towerHP + Float(pad.menace) * 55,
                alive: true,
                heading: .pi,
                fireCool: Float(i) * 0.7,
                isSuper: false,
                baseScale: 1,
                isWalker: false,
                hoverPhase: 0,
                homeXZ: pad.xz,
                displayName: "GUN TOWER",
                alerted: false,
                assaultPad: pad,
                enterable: false,
                spawnCool: 0,
                spawnReserve: 0,
                moveVel: .zero,
                towerWeapon: .pinkGlob
            ))
        }

        // Tall disco-beacon ring — same count, offset angles, farther out.
        let discoCount = max(1, pad.towerCount)
        for i in 0..<discoCount {
            let ang = Float(i) / Float(discoCount) * (.pi * 2) + 0.3 + (.pi / Float(discoCount))
            let ring = MissionConfig.discoTowerRingRadius + Float(pad.menace) * 3.5
            let spot = SIMD2(pad.xz.x + cos(ang) * ring, pad.xz.y + sin(ang) * (ring * 0.92))
            let tower = BaseBuilder.makeDiscoBeaconTower(theme: pad.mothershipTheme)
            placeBuilding(tower, at: spot)
            units.append(UnitState(
                node: tower,
                fruit: nil,
                role: .tower,
                faction: .enemy,
                health: pad.recyclerHP,
                maxHealth: pad.recyclerHP,
                alive: true,
                heading: .pi,
                fireCool: Float(i) * 0.85 + 0.4,
                isSuper: false,
                baseScale: 1,
                isWalker: false,
                hoverPhase: 0,
                homeXZ: pad.xz,
                displayName: "DISCO BEACON",
                alerted: false,
                assaultPad: pad,
                enterable: false,
                spawnCool: 0,
                spawnReserve: 0,
                moveVel: .zero,
                towerWeapon: .discoBall
            ))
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
    }

    private func placeBuilding(_ node: SCNNode, at xz: SIMD2<Float>) {
        let y = sampler.height(x: xz.x, z: xz.y)
        node.position = SCNVector3(xz.x, y, xz.y)
        scene.rootNode.addChildNode(node)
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
        node.scale = SCNVector3(scale, scale, scale)
        let hovers = kind == .apple
        let hoverAlt: Float = MissionConfig.appleHoverAltitude * scale
        let ground = sampler.height(x: xz.x, z: xz.y)
        node.position = SCNVector3(xz.x, ground + (hovers ? hoverAlt : 0), xz.y)
        let toHome = home - xz
        let heading = atan2(toHome.x, toHome.y) + .pi
        scene.rootNode.addChildNode(node)
        let hpMult: Float = 1 + Float(menace) * 0.45
        let baseHP = kind.isHeavy ? MissionConfig.heavyHP : MissionConfig.tankHP
        let pad = AssaultPad.allCases.first { length($0.xz - home) < 1 }
        // Deterministic bob phase from spawn position (no RNG jitter).
        let phase = (xz.x * 0.17 + xz.y * 0.13)
        units.append(UnitState(
            node: node,
            fruit: kind,
            role: hovers ? .hover : .tank,
            faction: faction,
            health: baseHP * hpMult,
            maxHealth: baseHP * hpMult,
            alive: true,
            heading: heading,
            fireCool: 0.6 + abs(sin(phase)) * 0.8,
            isSuper: kind.isHeavy || menace >= 2,
            baseScale: scale,
            isWalker: hovers,
            hoverPhase: phase,
            homeXZ: home,
            displayName: kind.displayName,
            alerted: false,
            assaultPad: pad,
            enterable: false,
            spawnCool: 0,
            spawnReserve: 0,
            moveVel: .zero
        ))
    }

    private func addSky(to camera: SCNNode) {
        let dome = SCNSphere(radius: 60)
        dome.segmentCount = 24
        let skyMat = SCNMaterial()
        skyMat.lightingModel = .constant
        skyMat.diffuse.contents = TextureFactory.stars()
        skyMat.isDoubleSided = true
        skyMat.cullMode = .front
        skyMat.writesToDepthBuffer = false
        skyMat.readsFromDepthBuffer = false
        skyMat.emission.contents = NSColor.black
        skyMat.emission.intensity = 0
        dome.materials = [skyMat]
        skyMaterial = skyMat
        let sky = SCNNode(geometry: dome)
        sky.name = "sky"
        sky.renderingOrder = -20
        sky.castsShadow = false
        camera.addChildNode(sky)

        let planetGeo = SCNSphere(radius: 18)
        planetGeo.segmentCount = 32
        let pMat = SCNMaterial()
        pMat.lightingModel = .constant
        pMat.diffuse.contents = TextureFactory.gasGiant()
        pMat.writesToDepthBuffer = false
        pMat.readsFromDepthBuffer = false
        planetGeo.materials = [pMat]
        let planet = SCNNode(geometry: planetGeo)
        planet.name = "planet"
        planet.position = SCNVector3(8, 16, -42)
        planet.renderingOrder = -19
        camera.addChildNode(planet)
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

        ambientLight?.color = color(mix3(SIMD3(0.18, 0.20, 0.32), SIMD3(0.72, 0.42, 0.24), dusk))
        ambientLight?.intensity = CGFloat(Math.lerp(140, 280, dusk))

        sunNode?.light?.color = color(mix3(SIMD3(0.55, 0.62, 0.90), SIMD3(1.0, 0.55, 0.28), dusk))
        sunNode?.light?.intensity = CGFloat(Math.lerp(420, 1450, dusk))
        sunNode?.eulerAngles = SCNVector3(
            CGFloat(Math.lerp(-1.15, -0.32, dusk)),
            CGFloat(Math.lerp(-0.9, 1.15, dusk)),
            0
        )

        fillNode?.light?.color = color(mix3(SIMD3(0.28, 0.32, 0.48), SIMD3(0.90, 0.48, 0.28), dusk))
        fillNode?.light?.intensity = CGFloat(Math.lerp(180, 360, dusk))

        scene.fogColor = color(mix3(SIMD3(0.04, 0.05, 0.09), SIMD3(0.42, 0.20, 0.10), dusk))
        scene.fogStartDistance = CGFloat(Math.lerp(160, 300, dusk))
        scene.fogEndDistance = CGFloat(Math.lerp(420, 760, dusk))
        scene.background.contents = color(mix3(SIMD3(0.01, 0.015, 0.04), SIMD3(0.16, 0.06, 0.03), dusk))

        skyMaterial?.emission.contents = color(mix3(SIMD3(0, 0, 0.02), SIMD3(0.55, 0.22, 0.08), dusk))
        skyMaterial?.emission.intensity = CGFloat(Math.lerp(0.04, 0.5, dusk))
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
            return sprinting ? MissionConfig.tankSprintSpeed : MissionConfig.tankSpeed
        case .onFoot, .cave:
            return max(speed, MissionConfig.footSpeed * 0.85)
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

        let maxSpeed = playerDriveSpeed + (boostTimer > 0 ? 6 : 0)
        let forward = Math.forwardXZ(yaw: yaw)
        let right = SIMD3(forward.z, 0, -forward.x)
        var wish = forward * throttle - right * strafe
        let wishLen = length(SIMD2(wish.x, wish.z))
        if wishLen > 1 {
            wish.x /= wishLen
            wish.z /= wishLen
        }

        let wishVel = wish * maxSpeed
        let rate: Float = wishLen > 0.01 ? 70 : 95
        velocityXZ = Math.approach(velocityXZ, wishVel, maxDelta: rate * dt)
        if length(velocityXZ) < 0.08, wishLen < 0.01 {
            velocityXZ = .zero
        }
        speed = length(velocityXZ)

        var pos = SIMD3<Float>(Float(tank.position.x), Float(tank.position.y), Float(tank.position.z))
        pos.x += velocityXZ.x * dt
        pos.z += velocityXZ.z * dt
        if pushOutOfRocks(&pos, radius: 1.45, height: 1.8, cancelVelocity: true) {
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
        let ceiling = sit.y + MissionConfig.jetCeiling
        let inLander = pilotedUnitIndex != nil

        if !inLander, input.jumpHeld, jetFuel > 0, pos.y < ceiling {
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

        let gravity: Float = hoverTimer > 0 ? 10 : 26
        if inLander {
            // No lander vehicle right now — treat like grounded if somehow set.
            pos.y = sit.y
            verticalVelocity = 0
            onGround = true
            pilotedUnitIndex = nil
        } else {
            verticalVelocity -= gravity * dt
            pos.y += verticalVelocity * dt
            if pos.y > ceiling {
                pos.y = ceiling
                verticalVelocity = min(0, verticalVelocity)
            }
            if pos.y <= sit.y {
                pos.y = sit.y
                if !onGround, verticalVelocity < -4 {
                    shake = max(shake, 0.2)
                }
                verticalVelocity = 0
                onGround = true
            } else {
                onGround = false
            }
        }

        let pitchTarget: Float = onGround ? sit.pitch : 0
        let rollTarget: Float = onGround ? sit.roll : 0
        bodyPitch = Math.lerp(bodyPitch, pitchTarget, min(1, dt * 10))
        bodyRoll = Math.lerp(bodyRoll, rollTarget, min(1, dt * 10))

        tank.simdPosition = pos
        let qYaw = simd_quatf(angle: yaw, axis: SIMD3(0, 1, 0))
        let qPitch = simd_quatf(angle: bodyPitch, axis: SIMD3(1, 0, 0))
        let qRoll = simd_quatf(angle: bodyRoll, axis: SIMD3(0, 0, 1))
        tank.simdOrientation = qYaw * qPitch * qRoll
        heading = yaw
        poseWheels()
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

    private func serviceAtHome(dt: Float) {
        guard homeRecyclerIndex >= 0, units[homeRecyclerIndex].alive else { return }
        let home = units[homeRecyclerIndex].node.simdPosition
        let p = tank.simdPosition
        let d = length(SIMD2(p.x - home.x, p.z - home.z))
        if d < MissionConfig.serviceRadius, health < 100 {
            health = min(100, health + MissionConfig.serviceRate * dt)
        }
    }

    // MARK: - AI

    private func updateUnits(dt: Float) {
        let player = playerFocusPosition
        for i in units.indices {
            guard units[i].alive else { continue }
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
            units[i] = u
        }
    }

    /// Tank hull when piloting; spaceman when on foot / in a cave.
    private var playerFocusPosition: SIMD3<Float> {
        if controlMode != .tank, let s = spaceman {
            return s.simdPosition
        }
        return tank.simdPosition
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
        guard let turret = u.node.childNode(withName: "recyclerTurret", recursively: true) else { return }
        aimTurretYaw(
            node: turret,
            heading: &u.heading,
            toward: player,
            turnRate: 1.6,
            dt: dt
        )

        // Only enemy recycler shoots the player slowly.
        guard u.faction == .enemy else { return }
        tickTurretHeat(&u, dt: dt)
        let origin = turret.simdWorldPosition
        let to = player - origin
        let dist = length(SIMD2(to.x, to.z))
        let desired = atan2(to.x, to.z)
        let menace = u.assaultPad?.menace ?? 0
        let fireInterval: Float = 2.2 - Float(menace) * 0.35
        let heatPer: Float = 0.45 - Float(menace) * 0.08
        if !u.overheated,
           dist > 20,
           dist < MissionConfig.recyclerFireMax + Float(menace) * 12,
           abs(Math.wrapAngle(desired - u.heading)) < 0.45,
           u.fireCool <= 0
        {
            u.fireCool = max(1.1, fireInterval)
            registerTurretShot(&u, heatPerShot: heatPer)
            let muzzle: SIMD3<Float>
            if let gun = turret.childNode(withName: "towerGun", recursively: true) {
                muzzle = gun.simdWorldPosition
            } else {
                let dirFallback = normalize(player + SIMD3(0, 0.55, 0) - origin)
                muzzle = origin + dirFallback * 1.4
            }
            let dir = normalize(player + SIMD3(0, 0.55, 0) - muzzle)
            spawnDiscoBall(
                origin: muzzle + dir * 0.35,
                dir: dir,
                speed: MissionConfig.discoBallSpeed + Float(menace) * 3,
                life: 3.8,
                fromPlayer: false
            )
        }
        applyTurretHeatLook(to: turret, overheated: u.overheated, heat: u.heat)
    }

    private func updateTower(_ u: inout UnitState, dt: Float, player: SIMD3<Float>) {
        let pos = u.node.simdPosition
        let to = player - pos
        let dist = length(SIMD2(to.x, to.z))
        let desired = atan2(to.x, to.z)

        // Prefer the yaw pivot; fall back to the whole tower so it always tracks.
        if let head = u.node.childNode(withName: "towerHead", recursively: true) {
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
        let fireInterval = (pad?.towerFireInterval ?? 1.6) * (u.towerWeapon == .discoBall ? 1.15 : 1)
        let heatPer = pad?.towerHeatPerShot ?? 0.3
        if !u.overheated,
           dist > 18,
           dist < fireMax,
           abs(Math.wrapAngle(desired - u.heading)) < 0.5,
           u.fireCool <= 0
        {
            u.fireCool = fireInterval
            registerTurretShot(&u, heatPerShot: heatPer)
            let muzzle: SIMD3<Float>
            if let gun = u.node.childNode(withName: "towerGun", recursively: true) {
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
                let shotSpeed = MissionConfig.pinkGlobSpeed + Float(pad?.menace ?? 0) * 3
                spawnPinkGlob(
                    origin: muzzle + dir * 0.25,
                    dir: dir,
                    speed: shotSpeed,
                    life: 3.6,
                    fromPlayer: false
                )
            case .discoBall:
                // Tall beacon fires down onto the player on the ground.
                let aim = player + SIMD3(0, 0.7, 0)
                var dir = aim - muzzle
                if length_squared(dir) < 0.001 {
                    dir = Math.forwardXZ(yaw: u.heading) + SIMD3(0, -0.35, 0)
                    dir = normalize(dir)
                } else {
                    dir = normalize(dir)
                }
                let shotSpeed = MissionConfig.discoBallSpeed + Float(pad?.menace ?? 0) * 3
                spawnDiscoBall(
                    origin: muzzle + dir * 0.3,
                    dir: dir,
                    speed: shotSpeed,
                    life: 3.8,
                    fromPlayer: false
                )
            }
        }
        if let head = u.node.childNode(withName: "towerHead", recursively: true) {
            applyTurretHeatLook(to: head, overheated: u.overheated, heat: u.heat)
        }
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
        let glow: NSColor
        if overheated {
            glow = NSColor(calibratedRed: 1, green: 0.2, blue: 0.05, alpha: 1)
        } else if heat > 0.55 {
            let t = CGFloat((heat - 0.55) / 0.45)
            glow = NSColor(
                calibratedRed: 1,
                green: 0.45 - 0.25 * t,
                blue: 0.1,
                alpha: 1
            )
        } else {
            glow = NSColor.black
        }
        node.enumerateHierarchy { child, _ in
            guard let mats = child.geometry?.materials else { return }
            for mat in mats {
                mat.emission.contents = glow
            }
        }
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

        // Zombies bodyguard the banana; home allies / enemies keep pad logic.
        if zombie {
            u.homeXZ = SIMD2(player.x, player.z)
        }

        var shootAt = player
        var threatDist = distPlayer
        var hasHostile = false
        if zombie {
            // Only engage hostiles near the player pack — stay a sentry, don't map-chase.
            let sentryFire: Float = 95
            if let threat = nearestHostile(near: player, radius: sentryFire) {
                shootAt = threat
                threatDist = length(SIMD2(threat.x - pos.x, threat.z - pos.z))
                u.alerted = true
                hasHostile = true
            }
        } else if allied {
            if let threat = nearestHostile(near: pos, radius: 120) {
                shootAt = threat
                threatDist = length(SIMD2(threat.x - pos.x, threat.z - pos.z))
                u.alerted = true
                hasHostile = true
            }
        } else if distPlayer < MissionConfig.defenseRadius || distPlayerToHome < MissionConfig.defenseRadius {
            u.alerted = true
        }

        let leash: Float = u.alerted
            ? MissionConfig.chaseLeash + Float(u.assaultPad?.menace ?? 0) * 20
            : MissionConfig.defenseRadius + Float(u.assaultPad?.menace ?? 0) * 12
        let engaged: Bool
        if zombie {
            engaged = hasHostile && distPlayer < 42
        } else if allied {
            engaged = hasHostile
        } else {
            engaged = distPlayer < leash
                && distHome < leash + 25
                && distPlayerToHome < leash + 40
        }

        if !allied, isWrecked || distPlayer > MissionConfig.fireMax {
            if homeRecyclerIndex >= 0, units[homeRecyclerIndex].alive {
                let rec = units[homeRecyclerIndex].node.simdPosition
                let dRec = length(SIMD2(pos.x - rec.x, pos.z - rec.z))
                if dRec < 110 {
                    shootAt = rec + SIMD3(0, 2, 0)
                    threatDist = dRec
                }
            }
        }

        let aimTarget: SIMD3<Float>
        if zombie {
            // Face hostiles when shooting; otherwise face travel toward the banana.
        if engaged {
                aimTarget = shootAt
            } else if distPlayer > 14 {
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
        let turnRate = MissionConfig.enemyTurnRate
            * (u.alerted || allied ? 1.25 : 0.9)
            * (isOrange ? MissionConfig.orangeTurnMult : 1)

        let hovers = u.role == .hover || u.fruit == .apple
        var cruise: Float
        if hovers {
            cruise = MissionConfig.hoverCruiseSpeed
        } else if isOrange {
            cruise = MissionConfig.orangeCruiseSpeed
        } else if u.isSuper {
            cruise = MissionConfig.heavyCruiseSpeed
        } else {
            cruise = MissionConfig.cruiseSpeed
        }
        if allied {
            let gap = max(0, distPlayer - 14)
            cruise = max(cruise, playerDriveSpeed + min(10, gap * 0.5))
        }

        var delta = Math.wrapAngle(desired - u.heading)
        let turn = turnRate * dt
        if delta > turn { delta = turn }
        if delta < -turn { delta = -turn }
        u.heading = Math.wrapAngle(u.heading + delta)

        let hull = Math.forwardXZ(yaw: u.heading)
        let right = SIMD3(hull.z, 0, -hull.x)
        var wish = SIMD3<Float>.zero
        let rangeRef = allied ? threatDist : distPlayer

        if zombie {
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
        } else if engaged {
            let holdMin: Float = allied ? 22 : (hovers ? 40 : (isOrange ? 36 : 42))
            let holdMax: Float = allied ? 55 : (hovers ? 72 : (isOrange ? 82 : 78))
            if rangeRef < holdMin {
                wish -= hull * cruise
            } else if rangeRef > holdMax {
                wish += hull * cruise * (allied ? 1.35 : 1)
            } else {
                u.hoverPhase += dt
                let weaveRate: Float = isOrange ? 1.15 : 0.35
                let strafe: Float = isOrange
                    ? cruise * 0.28 * MissionConfig.orangeStrafeMult
                    : cruise * (allied ? 0.08 : 0.28)
                let circle = sin(u.hoverPhase * weaveRate)
                let juke = isOrange ? cos(u.hoverPhase * 0.55) * 0.35 : 0
                wish += right * strafe * (circle + juke)
                wish += hull * cruise * (allied ? 0.08 : (isOrange ? 0.18 : 0.12))
            }
        } else if allied {
            if distPlayer > 22 {
                let toP = normalize(SIMD3(player.x - pos.x, 0, player.z - pos.z))
                wish += toP * cruise * 0.9
            }
        } else if distHome > 14 {
            wish += hull * cruise * 0.85
        }

        let wishXZ = SIMD2(wish.x, wish.z)
        let accel: Float = allied ? 8 : (isOrange ? MissionConfig.orangeAccel : 3.4)
        u.moveVel += (wishXZ - u.moveVel) * min(1, dt * accel)
        if length(wishXZ) < 0.5 {
            u.moveVel *= max(0, 1 - dt * (isOrange ? 3.2 : 4.5))
        }
        let speedCap = allied ? cruise : cruise * (isOrange ? 1.28 : 1.15)
        let speed = length(u.moveVel)
        if speed > speedCap {
            u.moveVel *= speedCap / speed
        }

        next.x = pos.x + u.moveVel.x * dt
        next.z = pos.z + u.moveVel.y * dt

        for j in units.indices where j != index && units[j].alive
            && (units[j].role == .tank || units[j].role == .hover)
        {
            let other = units[j].node.simdPosition
            var push = SIMD3(next.x - other.x, 0, next.z - other.z)
            let gap = length(push)
            let scaleGap = max(u.baseScale, units[j].baseScale)
            let gapMin: Float = (hovers ? 8 : 7) * scaleGap
            if gap < gapMin, gap > 0.01 {
                push = (push / gap) * (gapMin - gap) * 0.25
                next.x += push.x
                next.z += push.z
                u.moveVel.x += push.x / max(dt, 0.001) * 0.15
                u.moveVel.y += push.z / max(dt, 0.001) * 0.15
            }
        }

        // Keep zombies from drifting through the banana hull.
        if zombie {
            var fromPlayer = SIMD3(next.x - player.x, 0, next.z - player.z)
            let dP = length(fromPlayer)
            if dP < 7, dP > 0.01 {
                fromPlayer = (fromPlayer / dP) * (7 - dP)
                next.x += fromPlayer.x
                next.z += fromPlayer.z
            }
            // Soft ceiling if they somehow get far — yank back.
            if dP > 38 {
                let pull = normalize(SIMD3(player.x - next.x, 0, player.z - next.z))
                next.x += pull.x * cruise * dt * 2
                next.z += pull.z * cruise * dt * 2
            }
        }

        let rockR: Float = (hovers ? 0.9 : 0.7) * u.baseScale
        next.y = sampler.height(x: next.x, z: next.z)
        _ = pushOutOfRocks(&next, radius: rockR, height: (hovers ? 1.4 : 1.0) * u.baseScale, cancelVelocity: false)

        let groundY = sampler.height(x: next.x, z: next.z)
        if hovers {
            next.y = groundY + MissionConfig.appleHoverAltitude * u.baseScale
        } else {
            next.y = groundY
        }

        let half = worldSize * 0.5 - 12
        next.x = Math.clamp(next.x, -half, half)
        next.z = Math.clamp(next.z, -half, half)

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
        } else {
            u.node.simdPosition = next
            u.node.simdLook(at: next + fwd, up: SIMD3(0, 1, 0), localFront: SIMD3(0, 0, 1))
        }

        guard engaged else { return }
        let isGrape = u.fruit == .grape
        let toShot = shootAt - next
        let shotDist = length(SIMD2(toShot.x, toShot.z))
        let fireMax = MissionConfig.fireMax + (isGrape ? 35 : 25) + (zombie ? 50 : (allied ? 40 : 0))
        let fireMin: Float = (zombie || allied) ? 6 : MissionConfig.fireMin
        let canShoot = shotDist > fireMin && shotDist < fireMax
        let shotFacing = atan2(toShot.x, toShot.z)
        let faceLimit: Float = (zombie || allied) ? .pi : (isOrange ? 0.55 : (isGrape ? 0.5 : 0.45))
        if zombie || allied {
            var dh = Math.wrapAngle(shotFacing - u.heading)
            let snap = min(1, 6 * dt)
            if abs(dh) <= snap {
                u.heading = shotFacing
            } else {
                u.heading = Math.wrapAngle(u.heading + (dh > 0 ? snap : -snap))
            }
            if isOrange {
                u.node.eulerAngles.y = CGFloat(u.heading)
            } else {
                let snapFwd = Math.forwardXZ(yaw: u.heading)
                u.node.simdLook(at: next + snapFwd, up: SIMD3(0, 1, 0), localFront: SIMD3(0, 0, 1))
            }
        }
        if canShoot, abs(Math.wrapAngle(shotFacing - u.heading)) < faceLimit, u.fireCool <= 0 {
            let menace = Float(u.assaultPad?.menace ?? 0)
            if isGrape, !allied {
                u.fireCool = MissionConfig.grapeLobCooldown - menace * 0.15
                let muzzleH: Float = 0.85 * u.baseScale
                let origin = next + SIMD3(0, muzzleH, 0) + fwd * (1.1 * u.baseScale)
                spawnGrapeLob(origin: origin, target: shootAt + SIMD3(0, 0.4, 0), fromPlayer: false)
            } else {
                let baseCool: Float = zombie ? 0.4 : (allied ? 0.45 : (u.isSuper ? 1.05 : 1.45))
                u.fireCool = max(0.32, baseCool - menace * 0.12)
                let muzzleH: Float = (hovers ? 0.35 : 0.5) * u.baseScale
                let shotFwd = Math.forwardXZ(yaw: u.heading)
                let origin = next + SIMD3(0, muzzleH + (zombie || allied ? 0.35 : 0), 0) + shotFwd * (0.85 * u.baseScale)
                let aimPos = shootAt + SIMD3(0, 0.55, 0)
                if zombie || allied {
                    spawnZombieAllyBolt(
                        origin: origin,
                        dir: normalize(aimPos - origin)
                    )
                } else {
                spawnBolt(
                    origin: origin,
                    dir: normalize(aimPos - origin),
                        speed: (isOrange ? 44 : (u.isSuper ? 48 : 38)) + menace * 3,
                    life: 3.6,
                        fromPlayer: false,
                        color: hovers
                            ? NSColor(calibratedRed: 0.95, green: 0.45, blue: 0.35, alpha: 1)
                            : (u.isSuper
                                ? NSColor(calibratedRed: 1.0, green: 0.4, blue: 0.15, alpha: 1)
                                : NSColor(calibratedRed: 0.3, green: 0.95, blue: 0.4, alpha: 1))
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
        var best: (SIMD3<Float>, Float)?
        for u in units where u.alive && u.faction == .enemy
            && (u.role == .tank || u.role == .hover || u.role == .tower || u.role == .recycler)
        {
            let p = u.node.simdPosition
            let d = length(SIMD2(p.x - origin.x, p.z - origin.z))
            guard d < radius else { continue }
            if best == nil || d < best!.1 {
                best = (unitHitCenter(u), d)
            }
        }
        return best?.0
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
        let pivot = tank.simdPosition + SIMD3(0, 1.05, 0)
        let fwd = Math.forwardXZ(yaw: yaw)
        let dist: Float = 8
        let ahead = pivot + fwd * dist
        let floorY = sampler.height(x: ahead.x, z: ahead.z) + 0.12
        return Math.clamp(atan2(floorY - pivot.y, dist), -0.32, -0.12)
    }

    /// Gun-based aim point used to point the camera (reticle sits on this).
    private func gunAimPoint(distance: Float = 70) -> SIMD3<Float> {
        let pivot = tank.simdPosition + SIMD3(0, 1.15, 0)
        let dir = lookAim()
        var p = pivot
        var prev = p
        var travelled: Float = 0
        let step: Float = 0.45
        let minDist: Float = 6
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
        let pivot = tank.simdPosition + SIMD3(0, 1.28, 0)
        let look = aimPoint(distance: 36)

        switch cameraMode {
        case .chase:
            let desired = pivot - forward * 14.5 + SIMD3(0, 4.8, 0)
            camPos = mix(camPos, desired, t: min(1, dt * 8))
            var eye = camPos
            if shake > 0 {
                eye.x += sin(shake * 40) * shake * 0.1
                eye.y += cos(shake * 33) * shake * 0.06
            }
            cameraNode.simdPosition = eye
            cameraNode.simdLook(at: look, up: SIMD3(0, 1, 0), localFront: SIMD3(0, 0, -1))
            cameraNode.camera?.fieldOfView = CGFloat(52 + min(abs(speed), MissionConfig.tankSprintSpeed) * 0.15)
        case .cockpit:
            if let eyeNode = tank.childNode(withName: "cockpitEye", recursively: true) {
                let wp = eyeNode.simdWorldPosition
                cameraNode.simdPosition = wp
                camPos = wp
            } else {
                let eye = pivot + SIMD3(0, 0.55, 0)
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
        } else {
            fireCooldown = max(0, fireCooldown - dt)
            zombieCool = max(0, zombieCool - dt)
            grenadeCharge = 0
            grenadeMarker.isHidden = true
        }

        for i in projectiles.indices {
            var p = projectiles[i]
            if p.gravity > 0 {
                p.velocity.y -= p.gravity * dt
            }
            let pos = p.node.simdPosition
            let next = pos + p.velocity * dt
            p.node.simdPosition = next
            if hitsRock(next, radius: p.kind == .grenade || p.kind == .grapeLob || p.kind == .discoBall || p.kind == .pinkGlob ? 0.45 : 0.18) {
                if p.kind == .grenade {
                    detonateGrenade(at: next, blast: p.blast)
                } else if p.kind == .grapeLob {
                    detonateGrapeLob(at: next, blast: p.blast, damage: p.damage, fromPlayer: p.fromPlayer)
                } else if p.kind == .pinkGlob {
                    spawnPinkSplat(at: next)
                    spawnHitSpark(at: next)
                } else {
                    spawnHitSpark(at: next)
                }
                p.life = 0
                projectiles[i] = p
                continue
            }
            if p.kind == .grenade {
                // Whole banana tumbles toward the target.
                p.node.eulerAngles.x += CGFloat(dt * 14)
                p.node.eulerAngles.y += CGFloat(dt * 11)
                p.node.eulerAngles.z += CGFloat(dt * 7)
                let ground = sampler.height(x: next.x, z: next.z)
                if next.y <= ground + 0.12 {
                    p.node.simdPosition = SIMD3(next.x, ground, next.z)
                    detonateGrenade(at: p.node.simdPosition, blast: p.blast)
                    p.life = 0
                }
            } else if p.kind == .grapeLob {
                p.node.eulerAngles.x += CGFloat(dt * 8)
                p.node.eulerAngles.z += CGFloat(dt * 6)
                let ground = sampler.height(x: next.x, z: next.z)
                if next.y <= ground + 0.2 {
                    p.node.simdPosition = SIMD3(next.x, ground, next.z)
                    detonateGrapeLob(
                        at: p.node.simdPosition,
                        blast: p.blast,
                        damage: p.damage,
                        fromPlayer: p.fromPlayer
                    )
                    p.life = 0
                }
            } else if p.kind == .discoBall {
                // Mirror ball keeps spinning on the way in.
                p.node.eulerAngles.y += CGFloat(dt * 16)
                p.node.eulerAngles.x += CGFloat(dt * 9)
            } else if p.kind == .pinkGlob {
                // Funky wobble — stretchy neon blob.
                p.node.eulerAngles.y += CGFloat(dt * 7)
                p.node.eulerAngles.z += CGFloat(dt * 11)
                let wobble = 1 + 0.12 * sin(p.life * 14)
                p.node.scale = SCNVector3(wobble * 1.15, 1 / wobble, wobble)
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
                let a = projectiles[pi].node.simdPosition
                let hitCenter = unitHitCenter(units[ui])
                let hitR = unitHitRadius(units[ui], grenade: projectiles[pi].kind == .grenade)
                if distance_squared(a, hitCenter) < hitR * hitR {
                    if projectiles[pi].kind == .grenade {
                        detonateGrenade(at: a, blast: projectiles[pi].blast)
                    } else if projectiles[pi].kind == .zombie {
                        if units[ui].faction == .enemy,
                           units[ui].role == .tank || units[ui].role == .hover
                        {
                            convertUnit(ui)
                        } else {
                            spawnHitSpark(at: a)
                        }
                    } else {
                        damageUnit(ui, amount: 20, at: a)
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
            case .discoBall: hitR = MissionConfig.discoBallHitRadius + 1.0
            case .pinkGlob: hitR = MissionConfig.pinkGlobHitRadius + 1.1
            default: hitR = 1.4 * playerHitR
            }
            if !isWrecked, distance_squared(bolt, tankPos) < hitR * hitR {
                let dmg = projectiles[pi].damage > 0 ? projectiles[pi].damage : MissionConfig.boltDamage
                if projectiles[pi].kind == .grapeLob {
                    detonateGrapeLob(
                        at: bolt,
                        blast: projectiles[pi].blast,
                        damage: dmg,
                        fromPlayer: false
                    )
                } else {
                    applyPlayerDamage(dmg)
                    if projectiles[pi].kind == .discoBall || projectiles[pi].kind == .pinkGlob {
                        spawnHitSpark(at: bolt)
                        if projectiles[pi].kind == .pinkGlob {
                            spawnPinkSplat(at: bolt)
                        }
                        shake = max(shake, projectiles[pi].kind == .pinkGlob ? 0.4 : 0.35)
                    }
                }
                projectiles[pi].life = 0
                continue
            }
            // Enemy bolts / lobs can chip the friendly recycler (and allies).
            for ui in units.indices where units[ui].alive && units[ui].faction == .friendly {
                let c = unitHitCenter(units[ui])
                let r = unitHitRadius(units[ui], grenade: projectiles[pi].kind == .grapeLob)
                if distance_squared(bolt, c) < r * r {
                    let dmg = projectiles[pi].damage > 0 ? projectiles[pi].damage : MissionConfig.boltDamage
                    if projectiles[pi].kind == .grapeLob {
                        detonateGrapeLob(
                            at: bolt,
                            blast: projectiles[pi].blast,
                            damage: dmg,
                            fromPlayer: false
                        )
                    } else {
                        units[ui].health -= dmg * (units[ui].role == .recycler ? 0.85 : 1)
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
        let s = max(1, u.baseScale)
        switch u.role {
        case .recycler:
            return u.node.simdPosition + SIMD3(0, 3.2, 0)
        case .tower:
            // Midpoint of the whole mesh so the full turret is shootable.
            let (minB, maxB) = u.node.boundingBox
            let mid = SIMD3(
                Float(minB.x + maxB.x) * 0.5,
                Float(minB.y + maxB.y) * 0.5,
                Float(minB.z + maxB.z) * 0.5
            )
            return u.node.simdConvertPosition(mid, to: nil)
        case .hover:
            return u.node.simdPosition + SIMD3(0, 0.45 * s, 0)
        case .tank:
            return u.node.simdPosition + SIMD3(0, 0.7 * s, 0)
        }
    }

    private func unitHitRadius(_ u: UnitState, grenade: Bool) -> Float {
        let s = max(1, u.baseScale)
        switch u.role {
        case .recycler:
            return grenade ? 11.0 : 9.5
        case .tower:
            // Cover the full AABB (pink + disco are both huge scaled Meshy guns).
            let (minB, maxB) = u.node.boundingBox
            let sx = max(0.01, Float(u.node.scale.x))
            let dx = Float(maxB.x - minB.x) * sx
            let dy = Float(maxB.y - minB.y) * sx
            let dz = Float(maxB.z - minB.z) * sx
            let halfDiag = 0.5 * sqrt(dx * dx + dy * dy + dz * dz)
            let r = max(3.5, halfDiag * 0.95)
            return grenade ? r * 1.12 : r
        case .hover:
            return (grenade ? 1.4 : 1.1) * s
        case .tank:
            return (grenade ? 1.1 : 0.85) * s
        }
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
            || (units[ui].role == .tower && units[ui].towerWeapon == .discoBall)
        {
            switch source {
            case .gun:
                amount *= MissionConfig.recyclerDamageScale
            case .grenade:
                amount *= MissionConfig.recyclerGrenadeDamageScale
            case .airstrike:
                amount *= MissionConfig.recyclerAirstrikeDamageScale
            }
        }
        units[ui].health -= amount
        spawnHitSpark(at: impact)
        if units[ui].faction == .enemy {
            alertPadGarrison(home: units[ui].homeXZ)
            if units[ui].role == .recycler {
                refreshNearestRecyclerHUD()
            }
        }
        if units[ui].health <= 0 {
            killUnit(ui)
        }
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
        applyZombieWash(to: units[ui].node)
        spawnHitSpark(at: unitHitCenter(units[ui]))
        shake = max(shake, 0.25)
        bannerOverlay = "UNIT CONVERTED"
        bannerTimer = 1.6
        score += 15
    }

    /// Unique materials per node — Meshy clones share mats; mutating them greens the whole fleet.
    private func applyZombieWash(to root: SCNNode) {
        let sick = NSColor(calibratedRed: 0.35, green: 0.85, blue: 0.28, alpha: 1)
        let multiply = NSColor(calibratedRed: 0.55, green: 0.95, blue: 0.45, alpha: 1)
        root.enumerateHierarchy { node, _ in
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
        units[ui].node.isHidden = true

        switch role {
        case .tank, .hover:
            if let fruit {
                explodeFruit(fruit, at: origin, heavy: units[ui].isSuper)
            } else {
                spawnExplosion(at: origin, radius: 3.6 * units[ui].baseScale)
            }
            dropScrap(at: origin, value: units[ui].isSuper ? 40 : 25, count: units[ui].isSuper ? 5 : 3)
            if units[ui].faction == .enemy {
                hostilesAlive = max(0, hostilesAlive - 1)
            }
        case .tower:
            spawnExplosion(at: origin, radius: 4.5)
            dropScrap(at: origin, value: 20, count: 2)
        case .recycler:
            spawnExplosion(at: origin, radius: 12)
            dropScrap(at: origin, value: 100, count: 8)
            if units[ui].faction == .enemy {
                if let pad = units[ui].assaultPad {
                    recyclerPips[pad.rawValue] = false
                    bannerOverlay = pad.destroyedBanner
                    bannerTimer = 2.4
                }
                recyclersAlive = enemyRecyclerIndices.filter { units[$0].alive }.count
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
        if homeRecyclerIndex < 0 || !units[homeRecyclerIndex].alive {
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
        isWrecked = false
        gunHeat = 0
        gunOverheated = false
        damageFX.reset(tank: tank, visual: tankVisual)
        camPos = spawn + SIMD3(0, 6, 12)
        tank.isHidden = false
        tank.opacity = 1
        tank.eulerAngles.z = 0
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
                score += s.value
                applyScrapPickup(heal: Float(s.value))
                s.node.removeFromParentNode()
                scrapPickups.remove(at: i)
                shake = max(shake, 0.08)
            }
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
        if shieldNode == nil {
            let sphere = SCNSphere(radius: 2.6)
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
        if input.grenadeHeld {
            if grenadeCharge <= 0 { grenadeCharge = 0.18 }
            grenadeCharge = min(1, grenadeCharge + dt / 1.2)
            if let land = predictGrenadeLanding() {
                grenadeMarker.isHidden = false
                grenadeMarker.simdPosition = land + SIMD3(0, 0.07, 0)
                let s = 0.8 + grenadeCharge * 0.85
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
        airstrikeCool = max(0, airstrikeCool - dt)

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

        let canPaint = airstrikeDropsLeft <= 0 && (airstrikeCool <= 0 || airstrikeTokens > 0)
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
        // Cave tokens skip the 60s lock; otherwise start cooldown.
        if airstrikeCool > 0 {
            airstrikeTokens = max(0, airstrikeTokens - 1)
        } else {
        airstrikeCool = MissionConfig.airstrikeCooldown
        }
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
            airstrikeCallsign = "BASEPLATE TO BANANA ONE. COMING IN HOT"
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

    private func grenadeMaxRange() -> Float {
        Math.lerp(12, 66, grenadeCharge * grenadeCharge * 0.35 + grenadeCharge * 0.65)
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

    private func fireGrenade() {
        guard let land = predictGrenadeLanding() else { return }
        let origin: SIMD3<Float>
        if let tail = tank.childNode(withName: "tailMuzzle", recursively: true) {
            origin = tail.simdWorldPosition + SIMD3(0, 0.15, 0)
        } else {
            origin = tank.simdPosition + SIMD3(0, 1.1, 0) - Math.forwardXZ(yaw: yaw) * 1.9
        }

        let to = land - origin
        let horiz = length(SIMD2(to.x, to.z))
        let flight = Math.clamp(horiz / 24, 0.42, 1.85)
        let g: Float = 36
        // Five Meshy bananas lobbed together, tumbling at the target.
        for i in 0..<5 {
            let spread = Float(i) - 2
            var vel = SIMD3(to.x / flight, 0, to.z / flight)
            vel.y = (to.y + 0.5 * g * flight * flight) / flight
            let right = normalize(SIMD3(vel.z, 0, -vel.x))
            vel += right * spread * 1.15
            vel.y += abs(spread) * 0.35
            let node = BananaShotLoader.make(scale: 1.35)
            node.simdPosition = origin + right * spread * 0.12 + SIMD3(0, Float(i) * 0.04, 0)
            scene.rootNode.addChildNode(node)
            projectiles.append(
                ProjectileState(
                    node: node,
                    velocity: vel,
                    life: flight + 1.2,
                    fromPlayer: true,
                    kind: .grenade,
                    gravity: g,
                    blast: MissionConfig.grenadeBlast,
                    damage: 0
                )
            )
        }
        shake = max(shake, 0.18)
    }

    private func detonateGrenade(at p: SIMD3<Float>, blast: Float) {
        // Collapse the rest of a peel volley so we don't chain-detonate.
        for i in projectiles.indices where projectiles[i].life > 0 && projectiles[i].kind == .grenade {
            if distance_squared(projectiles[i].node.simdPosition, p) < 100 {
                projectiles[i].life = 0
            }
        }
        let radius = max(blast, MissionConfig.grenadeBlast)
        spawnExplosion(at: p, radius: radius)
        shake = max(shake, 0.45)
        for ui in units.indices where units[ui].alive && units[ui].faction == .enemy {
            let b = unitHitCenter(units[ui])
            // Ground peel — ignore height so tall recyclers / high apples don't under-hit.
            let d = length(SIMD2(b.x - p.x, b.z - p.z))
            if d < radius {
                let falloff = 1 - d / radius
                damageUnit(
                    ui,
                    amount: MissionConfig.grenadeDamageCore + MissionConfig.grenadeDamageFalloff * falloff,
                    at: b,
                    source: .grenade
                )
            }
        }
    }

    private func firePlayerShot() {
        let target = sightAimPoint(distance: 70)
        let names = ["muzzleL", "muzzleR"]
        for (i, name) in names.enumerated() {
            let muzzle = tank.childNode(withName: name, recursively: true)
            let origin: SIMD3<Float>
            if let muzzle {
                origin = muzzle.simdWorldPosition
            } else {
                let side: Float = i == 0 ? -0.78 : 0.78
                origin = tank.simdPosition + SIMD3(side, 1.35, 0)
            }
            // Converge both barrels on the reticle aim point (height matches sight).
            var dir = target - origin
            if length_squared(dir) < 0.001 {
                dir = cameraLookDirection()
            } else {
                dir = normalize(dir)
            }
            spawnBanana(origin: origin + dir * 0.4, dir: dir, speed: 110, life: 1.5, fromPlayer: true, scale: 0.9)

            let flash = SCNNode(geometry: SCNSphere(radius: 0.14))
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
        scale: Float = 1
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
                damage: 20
            )
        )
    }

    private func spawnBolt(
        origin: SIMD3<Float>,
        dir: SIMD3<Float>,
        speed: Float,
        life: Float,
        fromPlayer: Bool,
        color: NSColor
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
                damage: MissionConfig.boltDamage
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

    /// Neon pink funky globs from Rosechrome pad turrets.
    private func spawnPinkGlob(
        origin: SIMD3<Float>,
        dir: SIMD3<Float>,
        speed: Float,
        life: Float,
        fromPlayer: Bool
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
                damage: MissionConfig.pinkGlobDamage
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

    private func detonateGrapeLob(at p: SIMD3<Float>, blast: Float, damage: Float, fromPlayer: Bool) {
        spawnExplosion(at: p, radius: max(3, blast))
        spawnJuiceSplat(
            at: p,
            color: NSColor(calibratedRed: 0.55, green: 0.18, blue: 0.72, alpha: 1),
            scale: 1.8
        )
        shake = max(shake, 0.55)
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
            if controlMode != .cave, !isWrecked, distance(p, tankPos) < MissionConfig.grapeLobHitRadius + 1.2 {
                applyPlayerDamage(damage)
            }
            for ui in units.indices where units[ui].alive && units[ui].faction == .friendly {
                let c = unitHitCenter(units[ui])
                let d = distance(p, c)
                if d < blast {
                    let falloff = 1 - d / blast
                    units[ui].health -= damage * (0.4 + 0.4 * falloff) * (units[ui].role == .recycler ? 0.7 : 1)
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
        cameraMode = .chase
        gunPitch = 0
        velocityXZ = .zero
        speed = 0
        grenadeCharge = 0
        grenadeMarker.isHidden = true
        sniperZoomed = false
        sniperAmmo = MissionConfig.sniperAmmoMax
        shake = max(shake, 0.18)
        bannerOverlay = "EJECT"
        bannerTimer = 1.2
    }

    private func tryBoardTank() {
        guard controlMode == .onFoot, let s = spaceman else { return }
        let d = length(SIMD2(s.simdPosition.x - parkedTankPos.x, s.simdPosition.z - parkedTankPos.z))
        guard d < MissionConfig.boardRange else {
            interactionPrompt = "E  BOARD  (NEAR TANK)"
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
            self.shake = max(self.shake, 0.12)
            self.bannerOverlay = "BOARD"
            self.bannerTimer = 1.0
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
        let maxSpeed = MissionConfig.footSpeed * moveScale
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
        let half = worldSize * 0.5 - 8
        pos.x = Math.clamp(pos.x, -half, half)
        pos.z = Math.clamp(pos.z, -half, half)
        let ground = sampler.height(x: pos.x, z: pos.z)
        pos.y = ground
        s.simdPosition = pos
        s.simdLook(at: pos + forward, up: SIMD3(0, 1, 0), localFront: SIMD3(0, 0, 1))

        let moving = speed > 0.35
        let gaitScale = Math.clamp(speed / max(0.1, MissionConfig.footSpeed), 0.55, 1.35)
        SpacemanLoader.setWalking(s, walking: moving && !sniperZoomed, speedScale: gaitScale)

        let boardDist = length(SIMD2(pos.x - parkedTankPos.x, pos.z - parkedTankPos.z))
        if boardDist < MissionConfig.boardRange {
            interactionPrompt = "E  BOARD"
        } else if let near = nearestCaveMouth(to: pos), near.d < MissionConfig.caveEnterRadius + 1.5 {
            interactionPrompt = near.looted ? "CAVE  EMPTY" : "E  ENTER CAVE"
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
        interactionPrompt = caves[index].looted ? "L  LEAVE" : "E  TAKE   ·   L  LEAVE"
        if !caves[index].looted {
            presentCaveShopPrize(site.loot)
        }
    }

    private func presentCaveShopPrize(_ kind: CaveLootKind) {
        clearCaveShopPrize()
        guard CaveBuilder.usesFloatingShopPrize(kind) else { return }

        let root = SCNNode()
        root.name = "caveShopPrizeRoot"

        // Full black plate behind the prop — no ring, no overworld bleed.
        let card = SCNPlane(width: 12, height: 9)
        let cardMat = SCNMaterial()
        cardMat.lightingModel = .constant
        cardMat.diffuse.contents = NSColor.black
        cardMat.isDoubleSided = true
        card.materials = [cardMat]
        let cardNode = SCNNode(geometry: card)
        cardNode.position = SCNVector3(0, 0, -3.6)
        root.addChildNode(cardNode)

        let prize = CaveBuilder.makeShopPrize(kind)
        prize.position = SCNVector3(0, 0, -2.2)
        // Still facing the camera; banana tip reads clearly.
        if kind == .nukeToken {
            prize.eulerAngles.x = 0.35
            prize.eulerAngles.z = 0.4
        }
        root.addChildNode(prize)

        let key = SCNNode()
        key.light = SCNLight()
        key.light?.type = .omni
        key.light?.intensity = 520
        key.light?.color = NSColor(calibratedWhite: 1, alpha: 1)
        key.light?.attenuationEndDistance = 10
        key.position = SCNVector3(0.4, 0.6, -1.0)
        root.addChildNode(key)

        cameraNode.addChildNode(root)
        caveShopPrize = root
    }

    private func clearCaveShopPrize() {
        caveShopPrize?.removeFromParentNode()
        caveShopPrize = nil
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
            interactionPrompt = "L  LEAVE"
            if input.leavePressed || input.takePressed {
                exitCave(tookLoot: false)
            }
        } else {
            interactionPrompt = "E  TAKE   ·   L  LEAVE"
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

    private func refreshBlips() {
        let origin: SIMD3<Float>
        if controlMode == .onFoot, let s = spaceman {
            origin = s.simdPosition
        } else {
            origin = tank.simdPosition
        }
        let tx = origin.x
        let tz = origin.z
        radarBlips = units.compactMap { u in
            guard u.alive else { return nil }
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
            case .recycler: maxD = 22
            case .tower:
                // Large disco / rosechrome meshes need a wide lock window.
                maxD = u.towerWeapon == .discoBall ? 22 : 14
            default:
                maxD = 5 * max(1, u.baseScale)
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
