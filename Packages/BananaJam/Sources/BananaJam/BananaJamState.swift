import Foundation

enum Waveform: String, Codable, CaseIterable, Sendable {
    case triangle
    case saw
    case square
}

enum SynthFX: String, Codable, CaseIterable, Sendable {
    case clean
    case grit
    case fuzz
    case wah
    case chorus
    case echo
}

/// Independent FX switches (2×3 on the faceplate). Effects compound when multiple are on.
struct SynthFXBank: Equatable, Sendable {
    var grit: Bool
    var fuzz: Bool
    var wah: Bool
    var chorus: Bool
    var echo: Bool

    static let off = SynthFXBank(
        grit: false, fuzz: false, wah: false, chorus: false, echo: false
    )

    var isClean: Bool { !grit && !fuzz && !wah && !chorus && !echo }

    mutating func clear() {
        self = .off
    }

    /// Faceplate order: CLN GRT FUZ / WAH CHR ECH.
    func isOn(_ sw: SynthFXSwitch) -> Bool {
        switch sw {
        case .clean: return isClean
        case .grit: return grit
        case .fuzz: return fuzz
        case .wah: return wah
        case .chorus: return chorus
        case .echo: return echo
        }
    }

    mutating func toggle(_ sw: SynthFXSwitch) {
        switch sw {
        case .clean:
            clear()
        case .grit:
            grit.toggle()
        case .fuzz:
            fuzz.toggle()
        case .wah:
            wah.toggle()
        case .chorus:
            chorus.toggle()
        case .echo:
            echo.toggle()
        }
    }

    /// Migrate an old exclusive FX stop into a bank.
    static func fromLegacy(_ fx: SynthFX) -> SynthFXBank {
        var bank = SynthFXBank.off
        switch fx {
        case .clean: break
        case .grit: bank.grit = true
        case .fuzz: bank.fuzz = true
        case .wah: bank.wah = true
        case .chorus: bank.chorus = true
        case .echo: bank.echo = true
        }
        return bank
    }
}

enum SynthFXSwitch: Int, CaseIterable, Sendable {
    case clean = 0
    case grit
    case fuzz
    case wah
    case chorus
    case echo

    /// Faceplate silkscreen label (CLN GRT FUZ / WAH CHR ECH).
    var shortLabel: String {
        switch self {
        case .clean: return "CLN"
        case .grit: return "GRT"
        case .fuzz: return "FUZ"
        case .wah: return "WAH"
        case .chorus: return "CHR"
        case .echo: return "ECH"
        }
    }
}

extension SynthFXBank: Codable {
    enum CodingKeys: String, CodingKey {
        case grit, fuzz, wah, chorus, echo
    }
}

enum LaneKind: String, Codable, CaseIterable, Sendable {
    case bass
    case snare
    case hiHat
    case effect
}

enum PaintSound: String, Codable, Sendable {
    case a
    case b
}

enum StepState: String, Codable, Equatable, Sendable {
    case off
    case a
    case b
}

/// Per-lane insert on the row button (cycles on click).
enum LaneFX: String, Codable, CaseIterable, Sendable {
    case off
    case clean
    case zapp
    case bopp
    case skrew

    var next: LaneFX {
        let all = LaneFX.allCases
        guard let idx = all.firstIndex(of: self) else { return .clean }
        return all[(idx + 1) % all.count]
    }

    var isSilent: Bool { self == .off }
}

struct SequencerLaneState: Equatable, Sendable {
    var kind: LaneKind
    var paintSound: PaintSound
    var steps: [StepState]
    /// Off silences the lane; Clean is dry; Zapp/Bopp/Skrew are inserts.
    var fx: LaneFX

    static func empty(kind: LaneKind) -> SequencerLaneState {
        SequencerLaneState(
            kind: kind,
            paintSound: .a,
            steps: Array(repeating: .off, count: 16),
            fx: .clean
        )
    }
}

extension SequencerLaneState: Codable {
    enum CodingKeys: String, CodingKey {
        case kind, paintSound, steps, fx, isMuted
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        kind = try c.decode(LaneKind.self, forKey: .kind)
        paintSound = try c.decode(PaintSound.self, forKey: .paintSound)
        steps = try c.decode([StepState].self, forKey: .steps)
        if let fx = try c.decodeIfPresent(LaneFX.self, forKey: .fx) {
            self.fx = fx
        } else if let muted = try c.decodeIfPresent(Bool.self, forKey: .isMuted) {
            self.fx = muted ? .off : .clean
        } else {
            self.fx = .clean
        }
    }

    func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(kind, forKey: .kind)
        try c.encode(paintSound, forKey: .paintSound)
        try c.encode(steps, forKey: .steps)
        try c.encode(fx, forKey: .fx)
    }
}

/// One saved sequencer grid: steps and lane inserts. The A/B paint brush is not included.
struct SequencerPattern: Codable, Equatable, Sendable {
    var steps: [[StepState]]
    var laneFX: [LaneFX]

    init(lanes: [SequencerLaneState]) {
        steps = lanes.map(\.steps)
        laneFX = lanes.map(\.fx)
    }

    func applied(to lanes: [SequencerLaneState]) -> [SequencerLaneState] {
        lanes.enumerated().map { index, lane in
            var lane = lane
            if index < steps.count {
                lane.steps = Self.fitted(steps[index])
            }
            if index < laneFX.count {
                lane.fx = laneFX[index]
            }
            return lane
        }
    }

    private static func fitted(_ steps: [StepState]) -> [StepState] {
        if steps.count == BananaJamState.stepCount { return steps }
        if steps.count > BananaJamState.stepCount {
            return Array(steps.prefix(BananaJamState.stepCount))
        }
        return steps + Array(repeating: .off, count: BananaJamState.stepCount - steps.count)
    }
}

/// Visual / musical instrument state.
struct BananaJamState: Codable, Equatable, Sendable {
    var tempoBPM: Double
    var swing: Double
    var isPlaying: Bool
    var isPoweredOn: Bool

    var wave: Waveform
    var tuneSemitones: Int
    var cutoff: Double
    var fx: SynthFXBank
    var masterVolume: Double

    var lanes: [SequencerLaneState]
    /// Saved sequencer grid, or nil until Memory IN is pressed.
    var patternMemory: SequencerPattern? = nil

    /// Monophonic keyboard press (note index), or nil. Not persisted.
    var pressedKeyIndex: Int? = nil
    /// Live sequencer playhead 0…15, or nil when stopped. Not persisted.
    var playheadStep: Int? = nil

    enum CodingKeys: String, CodingKey {
        case tempoBPM, swing, isPlaying, isPoweredOn
        case wave, tuneSemitones, cutoff, fx, masterVolume, lanes
        case patternMemory
    }

    init(
        tempoBPM: Double,
        swing: Double,
        isPlaying: Bool,
        isPoweredOn: Bool,
        wave: Waveform,
        tuneSemitones: Int,
        cutoff: Double,
        fx: SynthFXBank,
        masterVolume: Double,
        lanes: [SequencerLaneState],
        patternMemory: SequencerPattern? = nil,
        pressedKeyIndex: Int? = nil,
        playheadStep: Int? = nil
    ) {
        self.tempoBPM = tempoBPM
        self.swing = swing
        self.isPlaying = isPlaying
        self.isPoweredOn = isPoweredOn
        self.wave = wave
        self.tuneSemitones = tuneSemitones
        self.cutoff = cutoff
        self.fx = fx
        self.masterVolume = masterVolume
        self.lanes = lanes
        self.patternMemory = patternMemory
        self.pressedKeyIndex = pressedKeyIndex
        self.playheadStep = playheadStep
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        tempoBPM = try c.decode(Double.self, forKey: .tempoBPM)
        swing = try c.decode(Double.self, forKey: .swing)
        isPlaying = try c.decode(Bool.self, forKey: .isPlaying)
        isPoweredOn = try c.decode(Bool.self, forKey: .isPoweredOn)
        wave = try c.decode(Waveform.self, forKey: .wave)
        tuneSemitones = try c.decode(Int.self, forKey: .tuneSemitones)
        cutoff = try c.decode(Double.self, forKey: .cutoff)
        if let bank = try? c.decode(SynthFXBank.self, forKey: .fx) {
            fx = bank
        } else if let legacy = try? c.decode(SynthFX.self, forKey: .fx) {
            fx = SynthFXBank.fromLegacy(legacy)
        } else {
            fx = .off
        }
        masterVolume = try c.decode(Double.self, forKey: .masterVolume)
        lanes = try c.decode([SequencerLaneState].self, forKey: .lanes)
        patternMemory = try c.decodeIfPresent(SequencerPattern.self, forKey: .patternMemory)
        pressedKeyIndex = nil
        playheadStep = nil
    }

    func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(tempoBPM, forKey: .tempoBPM)
        try c.encode(swing, forKey: .swing)
        try c.encode(isPlaying, forKey: .isPlaying)
        try c.encode(isPoweredOn, forKey: .isPoweredOn)
        try c.encode(wave, forKey: .wave)
        try c.encode(tuneSemitones, forKey: .tuneSemitones)
        try c.encode(cutoff, forKey: .cutoff)
        try c.encode(fx, forKey: .fx)
        try c.encode(masterVolume, forKey: .masterVolume)
        try c.encode(lanes, forKey: .lanes)
        try c.encodeIfPresent(patternMemory, forKey: .patternMemory)
    }

    static let stepCount = 16
    static let laneCount = 4
    /// Two octaves C through C (15 white keys / 25 note indices).
    static let whiteKeyCount = 15
    static let keyCount = 25

    static var `default`: BananaJamState {
        BananaJamState(
            tempoBPM: 120,
            swing: 0.5,
            isPlaying: false,
            isPoweredOn: true,
            wave: .saw,
            tuneSemitones: 0,
            cutoff: 0.65,
            fx: .off,
            masterVolume: 0.7,
            lanes: [
                .empty(kind: .bass),
                .empty(kind: .snare),
                .empty(kind: .hiHat),
                .empty(kind: .effect),
            ],
            patternMemory: nil,
            pressedKeyIndex: nil,
            playheadStep: nil
        )
    }

    /// Memory IN: store the live grid, overwriting any previous save.
    mutating func savePatternMemory() {
        patternMemory = SequencerPattern(lanes: lanes)
    }

    /// Memory OUT: put the saved grid back on the sequencer. Empty slot is a no-op.
    mutating func recallPatternMemory() {
        guard let patternMemory else { return }
        lanes = patternMemory.applied(to: lanes)
    }

    var waveNormalized: Double {
        switch wave {
        case .triangle: return 0
        case .saw: return 0.5
        case .square: return 1
        }
    }

    var tuneNormalized: Double {
        Double(tuneSemitones + 12) / 24.0
    }

    var tempoNormalized: Double {
        // 60...200
        (tempoBPM - 60) / 140.0
    }
}
