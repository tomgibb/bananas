import CoreGraphics
import Foundation

/// Stable ids for every registered faceplate region.
enum BananaJamControlID: String, CaseIterable, Codable, Sendable {
    case bassWell
    case snareWell
    case hhWell
    case effectWell
    case sequencerBay
    case rowButtons
    /// Light wash inside each row button (calibrate on the top button; mirrored to the others).
    case rowButtonLight
    case tempo
    case wave
    case tune
    case cutoff
    case fx
    /// Individual FX switch hit/draw targets (calibrate each).
    case fxBtnClean
    case fxBtnGrit
    case fxBtnFuzz
    case fxBtnWah
    case fxBtnChorus
    case fxBtnEcho
    /// Lit wash inside each FX switch (CLN GRT FUZ / WAH CHR ECH).
    case fxLightClean
    case fxLightGrit
    case fxLightFuzz
    case fxLightWah
    case fxLightChorus
    case fxLightEcho
    case volume
    case powerLamp
    case powerSwitch
    case playPause
    case memoryIn
    case memoryOut
    /// Lit wash when a pattern is saved (calibrate relative to Memory OUT).
    case memoryOutLight
    case keyboardBed

    var displayName: String {
        switch self {
        case .bassWell: return "BASS well"
        case .snareWell: return "SNARE well"
        case .hhWell: return "HH well"
        case .effectWell: return "EFFECT well"
        case .sequencerBay: return "Sequencer bay"
        case .rowButtons: return "Row buttons"
        case .rowButtonLight: return "Row button light"
        case .tempo: return "Tempo"
        case .wave: return "WAVE"
        case .tune: return "TUNE"
        case .cutoff: return "CUTOFF"
        case .fx: return "FX bay"
        case .fxBtnClean: return "FX CLN button"
        case .fxBtnGrit: return "FX GRT button"
        case .fxBtnFuzz: return "FX FUZ button"
        case .fxBtnWah: return "FX WAH button"
        case .fxBtnChorus: return "FX CHR button"
        case .fxBtnEcho: return "FX ECH button"
        case .fxLightClean: return "FX CLN light"
        case .fxLightGrit: return "FX GRT light"
        case .fxLightFuzz: return "FX FUZ light"
        case .fxLightWah: return "FX WAH light"
        case .fxLightChorus: return "FX CHR light"
        case .fxLightEcho: return "FX ECH light"
        case .volume: return "VOLUME"
        case .powerLamp: return "Power lamp"
        case .powerSwitch: return "Power switch"
        case .playPause: return "Play / Pause"
        case .memoryIn: return "Memory IN"
        case .memoryOut: return "Memory OUT"
        case .memoryOutLight: return "Memory OUT light"
        case .keyboardBed: return "Keyboard bed"
        }
    }

    static func fxButton(for sw: SynthFXSwitch) -> BananaJamControlID {
        switch sw {
        case .clean: return .fxBtnClean
        case .grit: return .fxBtnGrit
        case .fuzz: return .fxBtnFuzz
        case .wah: return .fxBtnWah
        case .chorus: return .fxBtnChorus
        case .echo: return .fxBtnEcho
        }
    }

    /// FX light control for a given switch, if any.
    static func fxLight(for sw: SynthFXSwitch) -> BananaJamControlID {
        switch sw {
        case .clean: return .fxLightClean
        case .grit: return .fxLightGrit
        case .fuzz: return .fxLightFuzz
        case .wah: return .fxLightWah
        case .chorus: return .fxLightChorus
        case .echo: return .fxLightEcho
        }
    }
}

/// One registered faceplate region in design coordinates.
/// Sprites draw into this rect; pointer hits use the same rect.
struct RegisteredControl: Equatable, Codable, Sendable {
    var rect: CGRect
}

/// Canonical design coordinate space and registered control regions.
enum BananaJamLayout {
    static let designSize = CGSize(width: 1518, height: 1036)

    /// Calibrated against the 1518×1036 faceplate (one rect per control).
    static let controls: [BananaJamControlID: RegisteredControl] = [
        .bassWell: RegisteredControl(rect: CGRect(x: 256, y: 222, width: 51, height: 36)),
        .snareWell: RegisteredControl(rect: CGRect(x: 246, y: 290, width: 60, height: 36)),
        .hhWell: RegisteredControl(rect: CGRect(x: 249, y: 354, width: 60, height: 39)),
        .effectWell: RegisteredControl(rect: CGRect(x: 248, y: 419, width: 55, height: 34)),
        .sequencerBay: RegisteredControl(rect: CGRect(x: 380, y: 221, width: 925, height: 240)),
        .rowButtons: RegisteredControl(rect: CGRect(x: 1248, y: 227, width: 51, height: 231)),
        .rowButtonLight: RegisteredControl(rect: CGRect(x: 1262, y: 249, width: 22, height: 13)),
        .tempo: RegisteredControl(rect: CGRect(x: 1340, y: 205, width: 100, height: 250)),
        .wave: RegisteredControl(rect: CGRect(x: 89, y: 559, width: 172, height: 132)),
        .tune: RegisteredControl(rect: CGRect(x: 312, y: 560, width: 258, height: 132)),
        .cutoff: RegisteredControl(rect: CGRect(x: 593, y: 560, width: 219, height: 132)),
        .fx: RegisteredControl(rect: CGRect(x: 823, y: 562, width: 240, height: 132)),
        .fxBtnClean: RegisteredControl(rect: CGRect(x: 838, y: 584, width: 58, height: 36)),
        .fxBtnGrit: RegisteredControl(rect: CGRect(x: 914, y: 584, width: 58, height: 36)),
        .fxBtnFuzz: RegisteredControl(rect: CGRect(x: 990, y: 584, width: 58, height: 36)),
        .fxBtnWah: RegisteredControl(rect: CGRect(x: 838, y: 645, width: 58, height: 36)),
        .fxBtnChorus: RegisteredControl(rect: CGRect(x: 914, y: 645, width: 58, height: 36)),
        .fxBtnEcho: RegisteredControl(rect: CGRect(x: 990, y: 645, width: 58, height: 36)),
        .fxLightClean: RegisteredControl(rect: CGRect(x: 851, y: 597, width: 31, height: 12)),
        .fxLightGrit: RegisteredControl(rect: CGRect(x: 927, y: 596, width: 30, height: 13)),
        .fxLightFuzz: RegisteredControl(rect: CGRect(x: 1006, y: 596, width: 27, height: 11)),
        .fxLightWah: RegisteredControl(rect: CGRect(x: 851, y: 658, width: 31, height: 11)),
        .fxLightChorus: RegisteredControl(rect: CGRect(x: 928, y: 658, width: 28, height: 13)),
        .fxLightEcho: RegisteredControl(rect: CGRect(x: 1004, y: 658, width: 28, height: 13)),
        .volume: RegisteredControl(rect: CGRect(x: 1067, y: 564, width: 222, height: 132)),
        .powerLamp: RegisteredControl(rect: CGRect(x: 1355, y: 615, width: 36, height: 20)),
        .powerSwitch: RegisteredControl(rect: CGRect(x: 1357, y: 635, width: 36, height: 54)),
        .playPause: RegisteredControl(rect: CGRect(x: 1064, y: 62, width: 76, height: 76)),
        .memoryIn: RegisteredControl(rect: CGRect(x: 906, y: 84, width: 46, height: 46)),
        .memoryOut: RegisteredControl(rect: CGRect(x: 958, y: 84, width: 46, height: 46)),
        .memoryOutLight: RegisteredControl(rect: CGRect(x: 970, y: 103, width: 21, height: 11)),
        .keyboardBed: RegisteredControl(rect: CGRect(x: 73, y: 744, width: 1369, height: 229)),
    ]

    static func control(_ id: BananaJamControlID) -> RegisteredControl {
        controls[id] ?? RegisteredControl(rect: .zero)
    }

    static var orderedIDs: [BananaJamControlID] {
        BananaJamControlID.allCases
    }
}
