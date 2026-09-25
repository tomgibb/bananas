import AppKit
import Foundation

/// Cropped control / keyboard sprites from the sheet assets.
enum BananaJamSprites {
    private static func image(_ name: String) -> NSImage? {
        if let url = Bundle.module.url(forResource: name, withExtension: "png", subdirectory: "Sprites") {
            return NSImage(contentsOf: url)
        }
        if let url = Bundle.module.url(forResource: name, withExtension: "png") {
            return NSImage(contentsOf: url)
        }
        return Bundle.module.image(forResource: name)
    }

    static let stepOff = image("step_off")
    static let stepA = image("step_a")
    static let stepB = image("step_b")

    static let thumbHorizontal = image("thumb_h")
    static let thumbVertical = image("thumb_v")
    /// A/B wells use the same hardware slider thumb as the lower controls.
    static let abThumb = thumbHorizontal

    static let buttonOff = image("btn_off")
    static let buttonOn = image("btn_on")

    static let playNormal = image("play_normal")
    static let playPressed = image("play_pressed")
    static let pauseNormal = image("pause_normal")
    static let pausePressed = image("pause_pressed")

    static let lampOff = image("lamp_off")
    static let lampOn = image("lamp_on")

    static let powerOff = image("power_off")
    static let powerOn = image("power_on")

    static let keyWhiteUp = image("key_white_up")
    static let keyWhiteDown = image("key_white_down")
    static let keyBlackUp = image("key_black_up")
    static let keyBlackDown = image("key_black_down")

    static func step(_ state: StepState) -> NSImage? {
        switch state {
        case .off: return stepOff
        case .a: return stepA
        case .b: return stepB
        }
    }

    static func button(on: Bool) -> NSImage? {
        on ? buttonOn : buttonOff
    }

    /// Button-light color for each lane FX stage (nil = no tint).
    static func laneFXTint(_ fx: LaneFX) -> NSColor? {
        switch fx {
        case .off:
            return nil
        case .clean:
            return NSColor(calibratedRed: 1.0, green: 0.96, blue: 0.86, alpha: 0.55)
        case .zapp:
            return NSColor(calibratedRed: 0.25, green: 0.95, blue: 1.0, alpha: 0.65)
        case .bopp:
            return NSColor(calibratedRed: 1.0, green: 0.78, blue: 0.22, alpha: 0.65)
        case .skrew:
            return NSColor(calibratedRed: 1.0, green: 0.28, blue: 0.55, alpha: 0.65)
        }
    }

    /// Transport: play while stopped, pause while running; `pressed` is the depressed art.
    static func playPause(isPlaying: Bool, pressed: Bool) -> NSImage? {
        switch (isPlaying, pressed) {
        case (false, false): return playNormal
        case (false, true): return playPressed
        case (true, false): return pauseNormal
        case (true, true): return pausePressed
        }
    }

    static func lamp(on: Bool) -> NSImage? {
        on ? lampOn : lampOff
    }

    static func power(on: Bool) -> NSImage? {
        on ? powerOn : powerOff
    }
}
