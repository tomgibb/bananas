import AppKit
import Carbon.HIToolbox
import Foundation
import GameController
import simd

struct GameInputState {
    var forward = false
    var reverse = false
    var steerLeft = false
    var steerRight = false
    var fire = false
    var jump = false
    var jumpHeld = false
    var recover = false
    var toggleCamera = false
    var enterVehicle = false
    var grenadeHeld = false
    var grenadeReleased = false
    var airstrikeHeld = false
    var zombiePressed = false
    var startPressed = false
    /// T — toggle on-foot sniper targeting.
    var sniperTogglePressed = false
    /// E — take cave loot / search rubble.
    var takePressed = false
    /// L — leave cave without taking.
    var leavePressed = false
    /// Space key edge (not mouse click) — menu confirm; on-foot uses Shift to leap.
    var spacePressed = false
    /// B — toggle scrap-yard build menu.
    var buildMenuPressed = false
    /// Scrap-yard selection (edge).
    var menuLeftPressed = false
    var menuRightPressed = false
    var menuUpPressed = false
    var menuDownPressed = false
    /// H — toggle full-screen command help (works while paused).
    var helpPressed = false
    /// Esc edge — intro skip (pause still toggles in `noteKeyDown`).
    var escapePressed = false
    /// V — toggle wing command menu (works while paused).
    var wingMenuPressed = false
    /// Wing menu navigation (edge).
    var wingMenuUpPressed = false
    var wingMenuDownPressed = false
    /// Return / keypad Enter — confirm highlighted wing order.
    var wingMenuConfirmPressed = false
    /// Number keys 1–5 while the wing menu is open (edge).
    var wingOrder1Pressed = false
    var wingOrder2Pressed = false
    var wingOrder3Pressed = false
    var wingOrder4Pressed = false
    var wingOrder5Pressed = false
    var mouseDelta = SIMD2<Float>.zero
    var paused = false
    var mouseCaptured = false
}

/// Relative mouse/keyboard polling for tank heading. Prefers GCKeyboard / GCMouse.
final class GameInput {
    private(set) var state = GameInputState()
    private var keys = Set<UInt16>()
    private var edgeKeys = Set<UInt16>()
    private var pendingMouse = SIMD2<Float>.zero
    private var jumpHeldLatch = false
    private var grenadeWasHeld = false
    private var mouseFire = false
    private var observers: [NSObjectProtocol] = []
    private var hookedMice = Set<ObjectIdentifier>()
    /// GCMouse handlers can fire off the main thread; protect shared input state.
    private let lock = NSLock()

    init() {
        observeDevices()
        hookMouse(GCMouse.current)
    }

    deinit {
        observers.forEach { NotificationCenter.default.removeObserver($0) }
    }

    func noteKeyDown(_ keyCode: UInt16) {
        var shouldReleaseMouse = false
        lock.lock()
        if !keys.contains(keyCode) {
            edgeKeys.insert(keyCode)
        }
        keys.insert(keyCode)
        if keyCode == UInt16(kVK_Escape) {
            shouldReleaseMouse = state.mouseCaptured
            if shouldReleaseMouse {
                state.mouseCaptured = false
                mouseFire = false
            }
            state.paused.toggle()
        }
        lock.unlock()
        if shouldReleaseMouse {
            NSCursor.unhide()
            CGAssociateMouseAndMouseCursorPosition(boolean_t(1))
        }
    }

    func noteKeyUp(_ keyCode: UInt16) {
        lock.lock()
        keys.remove(keyCode)
        lock.unlock()
    }

    func addMouseDelta(dx: Float, dy: Float) {
        lock.lock()
        defer { lock.unlock() }
        guard state.mouseCaptured, !state.paused else { return }
        pendingMouse.x += dx
        pendingMouse.y += dy
    }

    func noteMouseFire(_ down: Bool) {
        lock.lock()
        mouseFire = down
        lock.unlock()
    }

    func captureMouse() {
        lock.lock()
        state.mouseCaptured = true
        state.paused = false
        lock.unlock()
        NSCursor.hide()
        CGAssociateMouseAndMouseCursorPosition(boolean_t(0))
        hookMouse(GCMouse.current)
    }

    func releaseMouse() {
        lock.lock()
        state.mouseCaptured = false
        mouseFire = false
        lock.unlock()
        NSCursor.unhide()
        CGAssociateMouseAndMouseCursorPosition(boolean_t(1))
    }

    /// `arrowsForWingMenu` hands up/down to the wing list. W/S and left/right still drive.
    func beginFrame(arrowsForWingMenu: Bool = false) -> GameInputState {
        lock.lock()
        defer { lock.unlock() }

        func held(_ hid: UInt16) -> Bool {
            keys.contains(hid)
        }

        state.forward = held(UInt16(kVK_ANSI_W)) || (!arrowsForWingMenu && held(UInt16(kVK_UpArrow)))
        state.reverse = held(UInt16(kVK_ANSI_S)) || (!arrowsForWingMenu && held(UInt16(kVK_DownArrow)))
        state.steerLeft = held(UInt16(kVK_ANSI_A)) || held(UInt16(kVK_LeftArrow))
        state.steerRight = held(UInt16(kVK_ANSI_D)) || held(UInt16(kVK_RightArrow))

        let space = held(UInt16(kVK_Space))
        let click = mouseFire && state.mouseCaptured
        let grenade = held(UInt16(kVK_ANSI_F)) && !state.paused
        state.grenadeHeld = grenade
        state.grenadeReleased = grenadeWasHeld && !grenade
        grenadeWasHeld = grenade
        state.fire = (space || click) && !state.paused && !grenade

        let jumpNow = held(UInt16(kVK_Shift)) && !state.paused
        state.jumpHeld = jumpNow
        state.jump = jumpNow && !jumpHeldLatch
        jumpHeldLatch = jumpNow

        state.toggleCamera = edgeKeys.contains(UInt16(kVK_ANSI_C))
        state.recover = edgeKeys.contains(UInt16(kVK_ANSI_R))
        state.enterVehicle = edgeKeys.contains(UInt16(kVK_ANSI_E)) && !state.paused
        // Hold X — Banana Nuke paint. Tap X — Flip Enemy convert (tank only).
        state.airstrikeHeld = held(UInt16(kVK_ANSI_X)) && !state.paused
        state.zombiePressed = edgeKeys.contains(UInt16(kVK_ANSI_X)) && !state.paused
        // T — sniper scope on foot.
        state.sniperTogglePressed = edgeKeys.contains(UInt16(kVK_ANSI_T)) && !state.paused
        state.takePressed = edgeKeys.contains(UInt16(kVK_ANSI_E)) && !state.paused
        state.leavePressed = edgeKeys.contains(UInt16(kVK_ANSI_L)) && !state.paused
        state.spacePressed = edgeKeys.contains(UInt16(kVK_Space)) && !state.paused
        state.startPressed =
            edgeKeys.contains(UInt16(kVK_Space))
            || edgeKeys.contains(UInt16(kVK_Return))
            || edgeKeys.contains(UInt16(kVK_ANSI_KeypadEnter))
        state.buildMenuPressed = edgeKeys.contains(UInt16(kVK_ANSI_B))
        state.menuLeftPressed =
            edgeKeys.contains(UInt16(kVK_LeftArrow))
            || edgeKeys.contains(UInt16(kVK_ANSI_A))
        state.menuRightPressed =
            edgeKeys.contains(UInt16(kVK_RightArrow))
            || edgeKeys.contains(UInt16(kVK_ANSI_D))
        // Build menu freezes the tank — arrows / W/S move the 2×3 highlight.
        state.menuUpPressed =
            edgeKeys.contains(UInt16(kVK_UpArrow))
            || edgeKeys.contains(UInt16(kVK_ANSI_W))
        state.menuDownPressed =
            edgeKeys.contains(UInt16(kVK_DownArrow))
            || edgeKeys.contains(UInt16(kVK_ANSI_S))
        state.helpPressed = edgeKeys.contains(UInt16(kVK_ANSI_H))
        state.escapePressed = edgeKeys.contains(UInt16(kVK_Escape))
        state.wingMenuPressed = edgeKeys.contains(UInt16(kVK_ANSI_V))
        // Up/down arrows move the list while it is open; numpad 8/2 always do.
        state.wingMenuUpPressed =
            edgeKeys.contains(UInt16(kVK_ANSI_Keypad8))
            || (arrowsForWingMenu && edgeKeys.contains(UInt16(kVK_UpArrow)))
        state.wingMenuDownPressed =
            edgeKeys.contains(UInt16(kVK_ANSI_Keypad2))
            || (arrowsForWingMenu && edgeKeys.contains(UInt16(kVK_DownArrow)))
        state.wingMenuConfirmPressed =
            edgeKeys.contains(UInt16(kVK_Return))
            || edgeKeys.contains(UInt16(kVK_ANSI_KeypadEnter))
        // Main-row digits only — numpad 2/8 steer the highlight.
        state.wingOrder1Pressed = edgeKeys.contains(UInt16(kVK_ANSI_1))
        state.wingOrder2Pressed = edgeKeys.contains(UInt16(kVK_ANSI_2))
        state.wingOrder3Pressed = edgeKeys.contains(UInt16(kVK_ANSI_3))
        state.wingOrder4Pressed = edgeKeys.contains(UInt16(kVK_ANSI_4))
        state.wingOrder5Pressed = edgeKeys.contains(UInt16(kVK_ANSI_5))

        state.mouseDelta = pendingMouse
        pendingMouse = .zero
        edgeKeys.removeAll()
        return state
    }

    func setPaused(_ value: Bool) {
        lock.lock()
        state.paused = value
        lock.unlock()
    }

    func clearHeld() {
        lock.lock()
        keys.removeAll()
        edgeKeys.removeAll()
        pendingMouse = .zero
        mouseFire = false
        jumpHeldLatch = false
        grenadeWasHeld = false
        state.forward = false
        state.reverse = false
        state.steerLeft = false
        state.steerRight = false
        state.fire = false
        state.jump = false
        state.jumpHeld = false
        state.enterVehicle = false
        state.grenadeHeld = false
        state.grenadeReleased = false
        state.airstrikeHeld = false
        state.zombiePressed = false
        state.sniperTogglePressed = false
        state.takePressed = false
        state.leavePressed = false
        state.spacePressed = false
        state.startPressed = false
        state.buildMenuPressed = false
        state.menuLeftPressed = false
        state.menuRightPressed = false
        state.menuUpPressed = false
        state.menuDownPressed = false
        state.helpPressed = false
        state.escapePressed = false
        state.wingMenuPressed = false
        state.wingMenuUpPressed = false
        state.wingMenuDownPressed = false
        state.wingMenuConfirmPressed = false
        state.wingOrder1Pressed = false
        state.wingOrder2Pressed = false
        state.wingOrder3Pressed = false
        state.wingOrder4Pressed = false
        state.wingOrder5Pressed = false
        state.mouseDelta = .zero
        lock.unlock()
    }

    func tearDown() {
        releaseMouse()
        clearHeld()
        lock.lock()
        state.paused = false
        lock.unlock()
    }

    private func observeDevices() {
        let center = NotificationCenter.default
        observers.append(center.addObserver(
            forName: .GCMouseDidConnect,
            object: nil,
            queue: .main
        ) { [weak self] note in
            self?.hookMouse(note.object as? GCMouse)
        })
        observers.append(center.addObserver(
            forName: .GCKeyboardDidConnect,
            object: nil,
            queue: .main
        ) { _ in })
    }

    private func hookMouse(_ mouse: GCMouse?) {
        guard let mouse else { return }
        let id = ObjectIdentifier(mouse)
        lock.lock()
        let already = hookedMice.contains(id)
        if !already { hookedMice.insert(id) }
        lock.unlock()
        guard !already else { return }

        mouse.mouseInput?.mouseMovedHandler = { [weak self] _, dx, dy in
            self?.addMouseDelta(dx: Float(dx), dy: Float(dy))
        }
        mouse.mouseInput?.leftButton.pressedChangedHandler = { [weak self] _, _, pressed in
            self?.noteMouseFire(pressed)
        }
    }
}
