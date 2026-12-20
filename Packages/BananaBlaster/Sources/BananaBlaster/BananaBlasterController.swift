import AppKit
import AppPlugins
import ChatCore
import GameController
import QuartzCore
import SceneKit

public final class BananaBlasterController: NSViewController, PluginContentControlling {
    private var appearance: Appearance
    private let defaults: PluginDefaults

    private var scnView: SCNView?
    private var hud: HUDView?
    private var session: GameSession?
    private var downloadView: ModelDownloadView?
    private var downloadObserverID: UUID?
    private var keyMonitor: Any?
    private var mouseMonitor: Any?
    private var hudTimer: Timer?
    private var lastHUDPicture: HUDPicture?
    private var powerObservers: [NSObjectProtocol] = []

    public init(appearance: Appearance, defaults: PluginDefaults) {
        self.appearance = appearance
        self.defaults = defaults
        super.init(nibName: nil, bundle: nil)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    deinit {
        tearDown()
    }

    public override func loadView() {
        view = NSView(frame: NSRect(x: 0, y: 0, width: 800, height: 600))
        view.wantsLayer = true
        view.layer?.backgroundColor = NSColor.black.cgColor
    }

    public override func viewDidLoad() {
        super.viewDidLoad()
        // Hold Option while opening Banana Blaster, or set
        // BANANABLASTER_FORCE_MODEL_DOWNLOAD=1, to run the download again.
        let forceDownload = NSEvent.modifierFlags.contains(.option)
            || ProcessInfo.processInfo.environment["BANANABLASTER_FORCE_MODEL_DOWNLOAD"] == "1"
        if forceDownload {
            ModelAssetStore.discardInstalledCopy()
        }
        if ModelAssetStore.isInstalled {
            buildGame()
        } else {
            beginModelDownload()
        }
    }

    public override func viewDidAppear() {
        super.viewDidAppear()
        if session != nil {
            installMonitors()
            installPowerObservers()
            syncPlayback()
            view.window?.makeFirstResponder(scnView)
        }
    }

    public override func viewWillDisappear() {
        super.viewWillDisappear()
        removeMonitors()
        removePowerObservers()
        stopPlayback()
    }

    public func applyAppearance(_ appearance: Appearance) {
        self.appearance = appearance
    }

    func tearDown() {
        stopModelDownloadObserver()
        downloadView?.removeFromSuperview()
        downloadView = nil
        removeMonitors()
        removePowerObservers()
        hudTimer?.invalidate()
        hudTimer = nil
        session?.tearDown()
        scnView?.delegate = nil
        scnView?.scene = nil
        scnView?.removeFromSuperview()
        hud?.removeFromSuperview()
        scnView = nil
        hud = nil
        session = nil
    }

    private func beginModelDownload() {
        let overlay = ModelDownloadView(frame: view.bounds)
        overlay.autoresizingMask = [.width, .height]
        overlay.onRetry = {
            ModelAssetStore.shared.retryDownload()
        }
        view.addSubview(overlay)
        downloadView = overlay

        downloadObserverID = ModelAssetStore.shared.addObserver { [weak self] state in
            guard let self else { return }
            self.downloadView?.update(state: state)
            if case .ready = state {
                self.finishModelDownloadAndStartGame()
            }
        }
        ModelAssetStore.shared.ensureInstalled()
    }

    private func stopModelDownloadObserver() {
        if let id = downloadObserverID {
            ModelAssetStore.shared.removeObserver(id)
            downloadObserverID = nil
        }
    }

    private func finishModelDownloadAndStartGame() {
        guard session == nil else { return }
        stopModelDownloadObserver()
        downloadView?.removeFromSuperview()
        downloadView = nil

        buildGame()
        if view.window != nil {
            installMonitors()
            installPowerObservers()
            syncPlayback()
            view.window?.makeFirstResponder(scnView)
        }
    }

    private func buildGame() {
        let session = GameSession()
        self.session = session

        let scn = SCNView(frame: view.bounds)
        scn.autoresizingMask = [.width, .height]
        scn.wantsLayer = true
        session.attach(to: scn)
        view.addSubview(scn)
        scnView = scn

        let hud = HUDView(frame: view.bounds)
        hud.autoresizingMask = [.width, .height]
        view.addSubview(hud)
        self.hud = hud

        let click = NSClickGestureRecognizer(target: self, action: #selector(handleClick))
        scn.addGestureRecognizer(click)
    }

    @objc private func handleClick() {
        guard session?.showIntro != true else { return }
        session?.input.captureMouse()
        hud?.showClickHint = false
        hud?.needsDisplay = true
        view.window?.makeFirstResponder(scnView)
    }

    /// SceneKit keeps a display link alive for as long as `isPlaying` is true.
    /// Stop it when the window is covered, miniaturized, or the app is in the background.
    private func installPowerObservers() {
        removePowerObservers()
        let center = NotificationCenter.default
        if let window = view.window {
            for name in [
                NSWindow.didChangeOcclusionStateNotification,
                NSWindow.didBecomeKeyNotification,
                NSWindow.didResignKeyNotification,
            ] {
                powerObservers.append(center.addObserver(forName: name, object: window, queue: .main) { [weak self] _ in
                    self?.syncPlayback()
                })
            }
        }
        for name in [NSApplication.didBecomeActiveNotification, NSApplication.didResignActiveNotification] {
            powerObservers.append(center.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
                self?.syncPlayback()
            })
        }
    }

    private func removePowerObservers() {
        for token in powerObservers {
            NotificationCenter.default.removeObserver(token)
        }
        powerObservers.removeAll()
    }

    private func syncPlayback() {
        let onScreen = view.window?.occlusionState.contains(.visible) == true
        let focused = view.window?.isKeyWindow == true
        let run = onScreen && NSApp.isActive && (focused || !MissionConfig.powerSaverPauseWhenUnfocused)
        if run {
            scnView?.preferredFramesPerSecond = max(1, MissionConfig.powerSaverFPS)
            scnView?.isPlaying = true
            if hudTimer == nil { startHUDTimer() }
        } else {
            stopPlayback()
        }
    }

    private func stopPlayback() {
        scnView?.isPlaying = false
        hudTimer?.invalidate()
        hudTimer = nil
        session?.input.clearHeld()
        if session?.input.state.mouseCaptured == true {
            session?.input.releaseMouse()
        }
    }

    private func startHUDTimer() {
        hudTimer?.invalidate()
        let hz = max(1.0, MissionConfig.powerSaverHUDHz)
        hudTimer = Timer.scheduledTimer(withTimeInterval: 1.0 / hz, repeats: true) { [weak self] _ in
            self?.refreshHUD()
        }
    }

    private func refreshHUD() {
        guard let session, let hud else { return }
        hud.health = session.health
        hud.jumpReady = session.jetFuel
        hud.shieldFrac = MissionConfig.shieldDuration > 0
            ? session.shieldTime / MissionConfig.shieldDuration
            : 0
        hud.speed = session.speed
        hud.nextGunLeft = session.nextGunLeft
        hud.gunHeat = session.gunHeat
        hud.gunOverheated = session.gunOverheated
        hud.paused = session.paused
        hud.showHelp = session.showHelp
        hud.showIntro = session.showIntro
        hud.introStep = session.introStep
        hud.wingMenuOpen = session.wingMenuOpen
        hud.wingMenuCursor = session.wingMenuCursor
        hud.wingOrder = session.wingOrder
        hud.showClickHint = !session.input.state.mouseCaptured
            && !session.paused
            && !session.showIntro
            && session.missionState == .playing
        hud.cockpit = session.cameraMode == .cockpit
        hud.heading = session.heading
        hud.score = session.score
        hud.allyUnitCount = session.allyUnitCount
        hud.blips = session.radarBlips
        hud.baseRadarMarks = session.baseRadarMarks
        hud.homeRadarMark = session.homeRadarMark
        hud.sitRep = session.sitRep
        hud.grenadeCharge = session.grenadeCharge
        hud.grenadeAmmo = session.grenadeAmmo
        hud.zombieCharges = session.zombieCharges
        hud.zombieCool = session.zombieCool
        hud.enemyBaseFrac = session.enemyBaseMaxHealth > 0
            ? session.enemyBaseHealth / session.enemyBaseMaxHealth
            : 0
        hud.recyclersAlive = session.recyclersAlive
        hud.recyclersTotal = session.recyclersTotal
        hud.recyclerPips = session.recyclerPips
        hud.recyclerPipColors = session.recyclerPipColors
        hud.livesRemaining = session.livesRemaining
        hud.livesMax = MissionConfig.maxLives
        hud.hostilesAlive = session.hostilesAlive
        hud.hostilesTotal = session.hostilesTotal
        hud.navToBase = session.navToEnemyBase
        hud.targetName = session.targetReadout?.name
        hud.targetHealthFrac = session.targetReadout?.healthFrac
        hud.vehicleName = session.vehicleName
        hud.bannerOverlay = session.bannerOverlay
        hud.airstrikeCharge = session.airstrikeCharge
        hud.airstrikeCool = session.airstrikeCool
        hud.airstrikeCallsign = session.airstrikeCallsign
        hud.airstrikeTokens = session.airstrikeTokens
        hud.forceFieldAbortLine = session.forceFieldAbortLine
        hud.sniperZoomed = session.sniperZoomed
        hud.sniperAmmo = session.sniperAmmo
        hud.sniperAmmoMax = MissionConfig.sniperAmmoMax
        hud.sniperReticleHot = session.sniperReticleHot
        hud.sniperScopeReadout = session.sniperScopeReadout
        hud.interactionPrompt = session.interactionPrompt
        hud.cavePrizeKind = session.cavePrizeKind
        hud.cavePrizeLooted = session.cavePrizeLooted
        hud.buildMenuOpen = session.buildMenuOpen
        let yardOfferings = session.scrapYardOfferings()
        hud.buildMenuSelectedIndex = yardOfferings.firstIndex(of: session.buildMenuCraft) ?? 0
        hud.buildMenuColumns = yardOfferings.map { craft in
            let lockLine = craft == .mothership && !session.mothershipYardUnlocked
                ? MissionConfig.mothershipLockLine
                : nil
            return (craft.displayName, craft.scrapCost, Int(craft.buildSeconds.rounded()), lockLine)
        }
        hud.buildMenuScrap = session.score
        hud.buildMenuFlash = session.buildMenuFlash
        hud.scrapBuildProgress = session.scrapBuildProgress
        hud.scrapBuildLabel = session.scrapBuildLabel
        hud.bananaHQHealthFrac = session.bananaHQHealthFrac
        hud.bananaHQUnderAttack = session.bananaHQUnderAttack
        hud.scrapReadyLine = session.scrapReadyLine
        hud.scrapReadyVisible = session.scrapReadyVisible
        hud.pillStatusLine = session.pillStatusLine
        hud.clobberTitleAge = session.clobberTitleAge
        hud.finalBattleTitleAge = session.finalBattleTitleAge
        hud.clobberComicFadeSeconds = MissionConfig.clobberComicFadeSeconds
        hud.clobberComicMaxWidth = MissionConfig.clobberComicMaxWidth
        hud.clobberComicEdgeInset = MissionConfig.clobberComicEdgeInset
        if let scn = scnView {
            session.hudViewSize = SIMD2(Float(scn.bounds.width), Float(scn.bounds.height))
        }
        let now = CACurrentMediaTime()
        hud.clobberComics = session.clobberComicBursts.map { burst in
            (
                name: burst.resourceName,
                nx: burst.nx,
                ny: burst.ny,
                age: Float(now - burst.bornMedia)
            )
        }
        if let world = session.pillStatusWorldPosition, let scn = scnView {
            let projected = scn.projectPoint(SCNVector3(world.x, world.y, world.z))
            // SceneKit Y is bottom-up in view coords; NSView draw is also bottom-up.
            if projected.z > 0, projected.z < 1 {
                hud.pillStatusScreenPoint = NSPoint(x: CGFloat(projected.x), y: CGFloat(projected.y))
            } else {
                hud.pillStatusScreenPoint = nil
                hud.pillStatusLine = nil
            }
        } else {
            hud.pillStatusScreenPoint = nil
        }
        switch session.controlMode {
        case .tank: hud.controlModeName = "tank"
        case .onFoot: hud.controlModeName = "onFoot"
        case .cave: hud.controlModeName = "cave"
        }
        hud.loadingLine = session.loadingLine
        hud.loadingFrac = session.loadingFrac
        hud.loadingDoneSteps = session.loadingDoneSteps
        hud.titleBlinkPhase += 1.0 / max(1.0, MissionConfig.powerSaverHUDHz)
        switch session.missionState {
        case .title:
            hud.showTitle = true
            hud.showLoading = false
            hud.missionOverlay = nil
            hud.missionHint = nil
            hud.deathOverlay = nil
        case .loading:
            hud.showTitle = false
            hud.showLoading = true
            hud.missionOverlay = nil
            hud.missionHint = nil
            hud.deathOverlay = nil
        case .playing:
            hud.showTitle = false
            hud.showLoading = false
            hud.missionOverlay = nil
            hud.missionHint = nil
            hud.deathOverlay = session.isWrecked ? MissionConfig.playerDeathMessage : nil
        case .won:
            hud.showTitle = false
            hud.showLoading = false
            hud.deathOverlay = MissionConfig.playerWinMessage
            hud.missionOverlay = nil
            hud.missionHint = "RESTART? PRESS R"
        case .lost:
            hud.showTitle = false
            hud.showLoading = false
            hud.deathOverlay = session.loseMessage
            hud.missionOverlay = nil
            hud.missionHint = "RESTART? PRESS R"
        }
        let picture = HUDPicture(hud)
        if picture != lastHUDPicture {
            lastHUDPicture = picture
            hud.needsDisplay = true
        }
        if view.window?.isKeyWindow != true {
            session.input.clearHeld()
        }
    }

    private func installMonitors() {
        removeMonitors()
        keyMonitor = NSEvent.addLocalMonitorForEvents(matching: [.keyDown, .keyUp, .flagsChanged]) { [weak self] event in
            guard let self, let session = self.session else { return event }
            let code = event.keyCode
            let flags = event.modifierFlags.intersection(.deviceIndependentFlagsMask)
            // ⌘W / ⌘Q / etc. must reach the menu — W is also throttle (keycode 13).
            if flags.contains(.command) || flags.contains(.control) {
                return event
            }
            switch event.type {
            case .keyDown:
                // Avoid key-repeat floods filling edge set for toggles.
                if !event.isARepeat {
                    session.input.noteKeyDown(code)
                } else {
                    // Still keep held keys latched.
                    session.input.noteKeyDown(code)
                }
                // Always swallow gameplay keys while our window is key.
                if self.view.window?.isKeyWindow == true {
                    // W S A D R T F X Z C B H V E L Space Shift Esc Return
                    // arrows + main 1–5 + numpad 2/8 (wing menu; arrows drive until it opens).
                    let gameplay: Set<UInt16> = [
                        13, 1, 0, 2, 3, 5, 6, 7, 9, 15, 17, 49, 56, 8, 36, 53, 76,
                        18, 19, 20, 21, 23, 84, 91,
                        123, 124, 125, 126,
                    ]
                    if gameplay.contains(code) || session.input.state.mouseCaptured {
                        return nil
                    }
                }
            case .keyUp:
                session.input.noteKeyUp(code)
                if self.view.window?.isKeyWindow == true {
                    return nil
                }
            case .flagsChanged:
                if event.modifierFlags.contains(.shift) {
                    session.input.noteKeyDown(56)
                } else {
                    session.input.noteKeyUp(56)
                }
            default:
                break
            }
            return event
        }

        mouseMonitor = NSEvent.addLocalMonitorForEvents(
            matching: [.mouseMoved, .leftMouseDragged, .leftMouseDown, .leftMouseUp]
        ) { [weak self] event in
            guard let self, let session = self.session else { return event }
            switch event.type {
            case .leftMouseDown:
                if session.input.state.mouseCaptured {
                    session.input.noteMouseFire(true)
                    return nil
                }
            case .leftMouseUp:
                session.input.noteMouseFire(false)
            case .mouseMoved, .leftMouseDragged:
                // GCMouse already delivers deltas when present — don't double them.
                if session.input.state.mouseCaptured, GCMouse.current == nil {
                    session.input.addMouseDelta(dx: Float(event.deltaX), dy: Float(event.deltaY))
                    return nil
                }
                if session.input.state.mouseCaptured {
                    return nil
                }
            default:
                break
            }
            return event
        }
    }

    private func removeMonitors() {
        if let keyMonitor {
            NSEvent.removeMonitor(keyMonitor)
            self.keyMonitor = nil
        }
        if let mouseMonitor {
            NSEvent.removeMonitor(mouseMonitor)
            self.mouseMonitor = nil
        }
    }
}

/// Quantized cockpit picture. Identical frames skip the AppKit redraw.
private struct HUDPicture: Equatable {
    var token: String

    init(_ hud: HUDView) {
        var parts: [String] = []
        func add(_ value: String) { parts.append(value) }
        add("h\(Int(hud.health.rounded()))")
        add("j\(Int((hud.jumpReady * 20).rounded()))")
        add("sh\(Int((hud.shieldFrac * 20).rounded()))")
        add("sp\(Int(hud.speed.rounded()))")
        add(hud.nextGunLeft ? "L" : "R")
        add("heat\(Int((hud.gunHeat * 100).rounded()))")
        add(hud.gunOverheated ? "hot" : "cool")
        add(hud.paused ? "pause" : "run")
        add(hud.showHelp ? "help" : "")
        add(hud.showIntro ? "intro\(hud.introStep)" : "")
        add(hud.wingMenuOpen ? "wing" : "")
        add("wc\(hud.wingMenuCursor.rawValue)")
        add("wo\(hud.wingOrder.rawValue)")
        add(hud.showClickHint ? "click" : "")
        add(hud.cockpit ? "pit" : "chase")
        add("hdg\(Int((hud.heading * 180 / .pi).rounded()))")
        add("sc\(hud.score)")
        add("au\(hud.allyUnitCount)")
        for b in hud.blips {
            let kind: String
            switch b.kind {
            case .tank: kind = "t"
            case .recycler: kind = "r"
            case .tower: kind = "w"
            case .cave: kind = "c"
            }
            add("b\(Int(b.x.rounded())),\(Int(b.z.rounded())),\(b.friendly ? 1 : 0),\(kind)")
        }
        for m in hud.baseRadarMarks {
            add("m\(Int(m.x.rounded())),\(Int(m.z.rounded())),\(m.campaignIndex),\(m.onRim ? 1 : 0),\(m.showDigit ? 1 : 0)")
        }
        if let home = hud.homeRadarMark {
            add("home\(Int(home.x.rounded())),\(Int(home.z.rounded()))")
        }
        if let sit = hud.sitRep {
            let towers = sit.powerTowers.map { "\($0.label)\(Int(($0.frac * 10).rounded()))" }.joined()
            add("sit\(sit.shortName)\(sit.campaignIndex)\(Int((sit.baseFrac * 20).rounded()))\(sit.protected)\(sit.enemies)\(towers)")
        }
        add("g\(Int((hud.grenadeCharge * 20).rounded()))\(hud.grenadeAmmo)")
        add("z\(hud.zombieCharges)\(Int(hud.zombieCool.rounded()))")
        add("eb\(Int((hud.enemyBaseFrac * 20).rounded()))")
        add("ra\(hud.recyclersAlive)/\(hud.recyclersTotal)")
        add(hud.recyclerPips.map { $0 ? "1" : "0" }.joined())
        add("lv\(hud.livesRemaining)")
        add("ho\(hud.hostilesAlive)")
        if let nav = hud.navToBase {
            add("nav\(Int(nav.x.rounded())),\(Int(nav.z.rounded()))")
        }
        add(hud.targetName ?? "")
        add("th\(Int(((hud.targetHealthFrac ?? -1) * 20).rounded()))")
        add(hud.vehicleName)
        add(hud.bannerOverlay ?? "")
        add("as\(Int((hud.airstrikeCharge * 20).rounded()))\(Int(hud.airstrikeCool.rounded()))\(hud.airstrikeCallsign ?? "")\(hud.airstrikeTokens)")
        add(hud.forceFieldAbortLine ?? "")
        add(hud.sniperZoomed ? "zoom" : "")
        add("sa\(hud.sniperAmmo)\(hud.sniperReticleHot ? 1 : 0)\(hud.sniperScopeReadout)")
        add(hud.interactionPrompt ?? "")
        add("\(hud.cavePrizeKind.map { "\($0)" } ?? "")\(hud.cavePrizeLooted ? 1 : 0)")
        add(hud.buildMenuOpen ? "build\(hud.buildMenuSelectedIndex)\(hud.buildMenuScrap)\(hud.buildMenuFlash ?? "")" : "")
        add("bp\(Int(((hud.scrapBuildProgress ?? -1) * 20).rounded()))\(hud.scrapBuildLabel ?? "")")
        add("hq\(Int((hud.bananaHQHealthFrac * 20).rounded()))")
        add("\(hud.scrapReadyLine ?? "")\(hud.scrapReadyVisible ? 1 : 0)")
        add(hud.pillStatusLine ?? "")
        if let p = hud.pillStatusScreenPoint {
            add("pp\(Int(p.x / 2))\(Int(p.y / 2))")
        }
        add("ct\(Int(((hud.clobberTitleAge ?? -1) * 10).rounded()))")
        add("ft\(Int(((hud.finalBattleTitleAge ?? -1) * 10).rounded()))")
        for comic in hud.clobberComics {
            add("co\(comic.name)\(Int(comic.nx * 20))\(Int(comic.ny * 20))\(Int((comic.age * 10).rounded()))")
        }
        add(hud.controlModeName)
        add(hud.loadingLine)
        add("lf\(Int((hud.loadingFrac * 20).rounded()))\(hud.loadingDoneSteps.joined(separator: ","))")
        add(hud.showTitle ? "title" : "")
        add(hud.showLoading ? "load" : "")
        add(hud.deathOverlay ?? "")
        add(hud.missionHint ?? "")
        add(hud.missionOverlay ?? "")
        if hud.showTitle {
            add("blink\(Int((hud.titleBlinkPhase * 8).rounded()))")
        }
        token = parts.joined(separator: "|")
    }
}
