import AVFoundation
import Foundation

/// Realtime AVAudioEngine voice: monophonic keyboard + four-lane sequencer.
final class BananaJamEngine {
    private let avEngine = AVAudioEngine()
    private var sourceNode: AVAudioSourceNode?
    private let lock = NSLock()

    private var snapshot = AudioSnapshot()
    private var dsp = DSPState()
    private var sampleRate: Double = 44_100

    /// Latest sequencer step (0…15), or −1 when stopped. Main thread may read.
    func currentPlayheadStep() -> Int {
        lock.lock()
        defer { lock.unlock() }
        return playheadStep
    }

    private var playheadStep: Int = -1

    var isRunning: Bool { avEngine.isRunning }

    init() {}

    deinit {
        stop()
    }

    func start() {
        guard sourceNode == nil else {
            if !avEngine.isRunning {
                try? avEngine.start()
            }
            return
        }

        let output = avEngine.outputNode
        let format = output.outputFormat(forBus: 0)
        sampleRate = format.sampleRate > 0 ? format.sampleRate : 44_100
        dsp.reset(sampleRate: sampleRate)

        let sr = sampleRate
        let node = AVAudioSourceNode { [weak self] _, _, frameCount, audioBufferList -> OSStatus in
            guard let self else { return noErr }
            let abl = UnsafeMutableAudioBufferListPointer(audioBufferList)
            self.render(frames: Int(frameCount), into: abl, sampleRate: sr)
            return noErr
        }
        sourceNode = node
        avEngine.attach(node)
        avEngine.connect(node, to: avEngine.mainMixerNode, format: format)
        avEngine.mainMixerNode.outputVolume = 1
        do {
            try avEngine.start()
        } catch {
            // Leave node attached; caller can retry.
        }
    }

    func stop() {
        avEngine.stop()
        if let node = sourceNode {
            avEngine.disconnectNodeOutput(node)
            avEngine.detach(node)
            sourceNode = nil
        }
        lock.lock()
        snapshot.keyboardNote = nil
        snapshot.isPlaying = false
        playheadStep = -1
        lock.unlock()
        dsp.silence()
    }

    func apply(_ state: BananaJamState) {
        lock.lock()
        snapshot.update(from: state)
        lock.unlock()
        if state.isPoweredOn {
            if !isRunning { start() }
        } else if isRunning {
            // Keep engine warm but mute via snapshot; avoid stop/start churn while toggling.
        }
    }

    func noteOn(_ noteIndex: Int) {
        lock.lock()
        snapshot.keyboardNote = noteIndex
        lock.unlock()
    }

    func noteOff() {
        lock.lock()
        snapshot.keyboardNote = nil
        lock.unlock()
    }

    // MARK: - Render

    private func render(frames: Int, into abl: UnsafeMutableAudioBufferListPointer, sampleRate: Double) {
        lock.lock()
        let snap = snapshot
        lock.unlock()

        let channelCount = abl.count
        guard channelCount > 0, let first = abl[0].mData else { return }
        let out = first.assumingMemoryBound(to: Float.self)
        let n = frames

        if !snap.isPoweredOn {
            for i in 0..<n { out[i] = 0 }
            for ch in 1..<channelCount {
                if let ptr = abl[ch].mData {
                    memset(ptr, 0, n * MemoryLayout<Float>.size)
                }
            }
            playheadStep = -1
            return
        }

        for i in 0..<n {
            // Sequencer clock
            if snap.isPlaying {
                dsp.advanceSequencer(snapshot: snap, sampleRate: sampleRate)
                lock.lock()
                playheadStep = dsp.currentStep
                lock.unlock()
            } else {
                dsp.seqPhase = 0
                dsp.currentStep = -1
                lock.lock()
                playheadStep = -1
                lock.unlock()
            }

            var sample: Float = 0
            sample += dsp.renderKeyboard(snapshot: snap, sampleRate: sampleRate)
            sample += dsp.renderPercussion(sampleRate: sampleRate)

            // Mild saturation + soft bandwidth limit (one-pole LPF ~12 kHz)
            sample = softClip(sample * 1.15)
            dsp.bandwidthZ += 0.45 * (sample - dsp.bandwidthZ)
            sample = dsp.bandwidthZ

            let master = Float(snap.masterVolume)
            out[i] = max(-1, min(1, sample * master * 0.55))
        }

        for ch in 1..<channelCount {
            if let ptr = abl[ch].mData {
                memcpy(ptr, out, n * MemoryLayout<Float>.size)
            }
        }
    }
}

// MARK: - Snapshot

private struct AudioSnapshot {
    var isPoweredOn = true
    var isPlaying = false
    var tempoBPM: Double = 120
    var swing: Double = 0.5
    var wave: Waveform = .saw
    var tuneSemitones: Int = 0
    var cutoff: Double = 0.65
    var fx: SynthFXBank = .off
    var masterVolume: Double = 0.7
    var keyboardNote: Int?
    var lanes: [[StepState]] = Array(repeating: Array(repeating: .off, count: 16), count: 4)
    var laneFX: [LaneFX] = Array(repeating: .clean, count: 4)

    mutating func update(from state: BananaJamState) {
        isPoweredOn = state.isPoweredOn
        isPlaying = state.isPlaying
        tempoBPM = state.tempoBPM
        swing = state.swing
        wave = state.wave
        tuneSemitones = state.tuneSemitones
        cutoff = state.cutoff
        fx = state.fx
        masterVolume = state.masterVolume
        keyboardNote = state.pressedKeyIndex
        for r in 0..<min(4, state.lanes.count) {
            lanes[r] = state.lanes[r].steps
            laneFX[r] = state.lanes[r].fx
        }
    }
}

// MARK: - DSP

private struct PercVoice {
    var age: Int = 0
    var length: Int = 0
    var level: Float = 0
    var kind: UInt8 = 0 // packed lane<<1 | (b?1:0)
    var laneFX: LaneFX = .clean
    var phase: Double = 0
    var phase2: Double = 0
    var filterZ: Float = 0
    var filterZ2: Float = 0
    /// Extra poles for Zapp formants / Skrew syrup.
    var fxZ1: Float = 0
    var fxZ2: Float = 0
    var fxZ3: Float = 0
    var skrewDelay: [Float] = []
    var skrewIdx: Int = 0
    var active: Bool { age < length && level > 0.0001 }
}

private struct DSPState {
    var sampleRate: Double = 44_100

    // Keyboard
    var keyPhase: Double = 0
    var keyEnv: Float = 0
    var keyTarget: Float = 0
    var keyFreq: Double = 220
    var filterZ: Float = 0
    var filterZ2: Float = 0
    /// Softens saw discontinuities for a rounder keyboard tone.
    var waveSoftZ: Float = 0
    /// Punk-guitar (FUZ) voice: cab / body / pick.
    var mtzLp: Float = 0
    var mtzHp: Float = 0
    var mtzPeak: Float = 0
    var keyPhase2: Double = 0
    var keyPhase3: Double = 0
    var pickEnv: Float = 0
    var wahPhase: Double = 0
    var chorusPhase: Double = 0
    var chorusPhase2: Double = 0
    /// Honeydrip (GRT): slewed pitch + talkbox formants.
    var glideFreq: Double = 220
    var formantPhase: Double = 0
    var formantZ1: Float = 0
    var formantZ2: Float = 0
    var formantZ3: Float = 0
    /// Maggot Brain cry vibrato on FUZ.
    var vibratoPhase: Double = 0
    var chorusDarkZ: Float = 0
    var delayBuf: [Float] = []
    var delayIdx: Int = 0
    var lastNote: Int?

    // Sequencer
    var seqPhase: Double = 0
    var currentStep: Int = -1
    var voices: [PercVoice] = Array(repeating: PercVoice(), count: 8)
    var noiseState: UInt32 = 0xACE1
    var bandwidthZ: Float = 0

    mutating func reset(sampleRate: Double) {
        self.sampleRate = sampleRate
        delayBuf = Array(repeating: 0, count: max(1, Int(sampleRate * 0.45)))
        silence()
    }

    mutating func silence() {
        keyEnv = 0
        keyTarget = 0
        filterZ = 0
        filterZ2 = 0
        waveSoftZ = 0
        mtzLp = 0
        mtzHp = 0
        mtzPeak = 0
        keyPhase2 = 0
        keyPhase3 = 0
        pickEnv = 0
        glideFreq = 220
        formantPhase = 0
        formantZ1 = 0
        formantZ2 = 0
        formantZ3 = 0
        vibratoPhase = 0
        chorusPhase = 0
        chorusPhase2 = 0
        chorusDarkZ = 0
        seqPhase = 0
        currentStep = -1
        for i in voices.indices {
            voices[i].length = 0
            voices[i].level = 0
        }
        bandwidthZ = 0
    }

    mutating func advanceSequencer(snapshot: AudioSnapshot, sampleRate: Double) {
        let bpm = max(60, min(200, snapshot.tempoBPM))
        let baseStep = sampleRate * 60.0 / (bpm * 4.0) // 16th notes
        let swing = max(0.5, min(0.66, snapshot.swing))
        // Even steps use (1 - offset), odd steps use (1 + offset) relative to straight.
        let swingAmt = (swing - 0.5) * 2.0 // 0…0.32
        let stepIndex = currentStep < 0 ? 0 : currentStep
        let isOdd = stepIndex % 2 == 1
        let stepLen = baseStep * (isOdd ? (1.0 + swingAmt) : (1.0 - swingAmt))

        if currentStep < 0 {
            currentStep = 0
            seqPhase = 0
            triggerStep(0, snapshot: snapshot, sampleRate: sampleRate)
            return
        }

        seqPhase += 1
        if seqPhase >= stepLen {
            seqPhase -= stepLen
            currentStep = (currentStep + 1) % 16
            triggerStep(currentStep, snapshot: snapshot, sampleRate: sampleRate)
        }
    }

    mutating func triggerStep(_ step: Int, snapshot: AudioSnapshot, sampleRate: Double) {
        for lane in 0..<4 {
            let laneMode = snapshot.laneFX[lane]
            guard !laneMode.isSilent else { continue }
            let cell = snapshot.lanes[lane][step]
            guard cell != .off else { continue }
            let isB = cell == .b
            fire(lane: lane, isB: isB, laneFX: laneMode, sampleRate: sampleRate)
        }
    }

    mutating func fire(lane: Int, isB: Bool, laneFX: LaneFX, sampleRate: Double) {
        // Find free or oldest slot
        var slot = 0
        var oldest = Int.max
        for i in voices.indices {
            if !voices[i].active {
                slot = i
                break
            }
            if voices[i].age < oldest {
                oldest = voices[i].age
                slot = i
            }
        }
        var v = PercVoice()
        v.age = 0
        v.phase = 0
        v.phase2 = 0
        v.filterZ = 0
        v.filterZ2 = 0
        v.fxZ1 = 0
        v.fxZ2 = 0
        v.fxZ3 = 0
        v.laneFX = laneFX
        v.kind = UInt8((lane << 1) | (isB ? 1 : 0))
        switch lane {
        case 0: // bass
            v.length = Int(sampleRate * (isB ? 0.28 : 0.22))
            v.level = isB ? 0.9 : 0.85
        case 1: // snare
            v.length = Int(sampleRate * (isB ? 0.18 : 0.12))
            v.level = isB ? 0.7 : 0.55
        case 2: // hh
            v.length = Int(sampleRate * (isB ? 0.08 : 0.045))
            v.level = isB ? 0.35 : 0.4
        default: // effect — Worrell-style laser pew / zap
            v.length = Int(sampleRate * (isB ? 0.38 : 0.16))
            v.level = isB ? 0.62 : 0.58
        }
        // Skrew melts the hit longer.
        if laneFX == .skrew {
            v.length = Int(Double(v.length) * 1.55)
            v.skrewDelay = Array(repeating: 0, count: max(8, Int(sampleRate * 0.018)))
        }
        voices[slot] = v
    }

    mutating func renderKeyboard(snapshot: AudioSnapshot, sampleRate: Double) -> Float {
        let note = snapshot.keyboardNote
        let bank = snapshot.fx
        if note != lastNote {
            if let n = note {
                // C3 = MIDI 48
                let midi = 48 + n + snapshot.tuneSemitones
                keyFreq = 440.0 * pow(2.0, (Double(midi) - 69.0) / 12.0)
                keyTarget = 1
                if bank.fuzz {
                    pickEnv = 1
                }
                // Snap glide when honeydrip is off so clean notes speak immediately.
                if !bank.grit {
                    glideFreq = keyFreq
                }
            } else {
                keyTarget = 0
            }
            lastNote = note
        }

        // Honeydrip syrup portamento toward the target pitch.
        if bank.grit {
            let slew = 1.0 - exp(-1.0 / (sampleRate * 0.085))
            glideFreq += (keyFreq - glideFreq) * slew
        } else {
            glideFreq = keyFreq
        }
        let playFreq = bank.grit ? glideFreq : keyFreq

        // Guitar / honeydrip want different envelopes than clean keyboard.
        let attack: Float = {
            if bank.fuzz { return 0.004 * Float(sampleRate) }
            if bank.grit { return 0.012 * Float(sampleRate) }
            return 0.004 * Float(sampleRate)
        }()
        let release: Float = {
            if bank.fuzz { return 0.22 * Float(sampleRate) }
            if bank.grit { return 0.14 * Float(sampleRate) }
            return 0.08 * Float(sampleRate)
        }()
        if keyTarget > keyEnv {
            keyEnv += (1 / max(1, attack))
            if keyEnv > 1 { keyEnv = 1 }
        } else if keyTarget < keyEnv {
            keyEnv -= (1 / max(1, release))
            if keyEnv < 0 { keyEnv = 0 }
        }

        guard keyEnv > 0.0001 else {
            keyPhase = 0
            keyPhase2 = 0
            keyPhase3 = 0
            pickEnv = 0
            return 0
        }

        var tone: Float
        if bank.fuzz {
            tone = renderPunkGuitar(
                playFreq: playFreq,
                cutoff: snapshot.cutoff,
                sampleRate: sampleRate
            )
        } else {
            let incr = playFreq / sampleRate
            keyPhase += incr
            if keyPhase >= 1 { keyPhase -= floor(keyPhase) }

            let t = keyPhase
            var osc: Float
            switch snapshot.wave {
            case .triangle:
                osc = sinApprox(Float(t * 2 * Double.pi))
            case .saw:
                let raw = Float(2 * t - 1)
                waveSoftZ += 0.22 * (raw - waveSoftZ)
                osc = tanhApprox(waveSoftZ * 2.1) * 0.78
                    + sinApprox(Float(t * 2 * Double.pi)) * 0.16
            case .square:
                let pulse: Float = t < 0.5 ? 1 : -1
                osc = tanhApprox(pulse * 2.8) * 0.88
            }

            let cut = Float(0.08 + snapshot.cutoff * 0.72)
            let res: Float = 0.22
            let hp = osc - filterZ
            filterZ += cut * (osc - filterZ + res * hp)
            filterZ2 += cut * (filterZ - filterZ2)
            tone = filterZ2
        }

        // GRT = honeydrip talkbox (Roger / Zapp), not grit overdrive.
        if bank.grit {
            tone = applyHoneydrip(tone, sampleRate: sampleRate)
        }

        if bank.wah {
            wahPhase += 5.5 / sampleRate
            if wahPhase > 1 { wahPhase -= 1 }
            let w = Float(0.25 + 0.55 * (0.5 + 0.5 * sin(wahPhase * 2 * .pi)))
            filterZ += w * (tone - filterZ)
            tone = (tone - filterZ) * 2.2
        }
        if bank.chorus {
            // Lusher dual-tap chorus: deeper, darker, less metallic.
            chorusPhase += 0.55 / sampleRate
            if chorusPhase > 1 { chorusPhase -= 1 }
            chorusPhase2 += 0.37 / sampleRate
            if chorusPhase2 > 1 { chorusPhase2 -= 1 }
            let d1 = Int(sampleRate * (0.014 + 0.010 * (0.5 + 0.5 * sin(chorusPhase * 2 * .pi))))
            let d2 = Int(sampleRate * (0.021 + 0.008 * (0.5 + 0.5 * sin(chorusPhase2 * 2 * .pi))))
            if !delayBuf.isEmpty {
                let w1 = delayBuf[(delayIdx - max(1, d1) + delayBuf.count) % delayBuf.count]
                let w2 = delayBuf[(delayIdx - max(1, d2) + delayBuf.count) % delayBuf.count]
                let wet = (w1 * 0.55 + w2 * 0.45)
                // Darken the wet path slightly.
                chorusDarkZ += 0.18 * (wet - chorusDarkZ)
                tone = tone * 0.58 + chorusDarkZ * 0.55
            }
        }
        if bank.echo {
            let delaySamps = Int(sampleRate * 0.22)
            if !delayBuf.isEmpty {
                let di = (delayIdx - delaySamps + delayBuf.count) % delayBuf.count
                let wet = delayBuf[di]
                tone = tone + wet * 0.35
            }
        }

        if !delayBuf.isEmpty {
            delayBuf[delayIdx] = tone
            delayIdx = (delayIdx + 1) % delayBuf.count
        }

        let level: Float = bank.fuzz ? 0.52 : (bank.grit ? 0.48 : 0.45)
        return tone * keyEnv * level
    }

    /// Roger / Zapp honeydrip: vowel formants + soft saturation.
    private mutating func applyHoneydrip(_ input: Float, sampleRate: Double) -> Float {
        formantPhase += 0.35 / sampleRate
        if formantPhase > 1 { formantPhase -= 1 }
        let sweep = 0.5 + 0.5 * sin(formantPhase * 2 * .pi)
        // Slow oo→ah→ee vowel morph.
        let f1 = Float(420 + 180 * sweep)
        let f2 = Float(900 + 700 * sweep)
        let f3 = Float(2200 + 400 * (1 - sweep))
        let b1 = bandpass(input, freq: f1, q: 7, z: &formantZ1, sampleRate: sampleRate)
        let b2 = bandpass(input, freq: f2, q: 6, z: &formantZ2, sampleRate: sampleRate)
        let b3 = bandpass(input, freq: f3, q: 4, z: &formantZ3, sampleRate: sampleRate)
        let wet = b1 * 0.55 + b2 * 0.7 + b3 * 0.35
        var out = input * 0.35 + wet * 0.85
        out = softClip(out * 1.25) * 0.9
        return out
    }

    /// Heavy Drop D chug with Maggot Brain cry / sustain.
    private mutating func renderPunkGuitar(
        playFreq: Double,
        cutoff: Double,
        sampleRate: Double
    ) -> Float {
        let sr = Float(sampleRate)
        // Drop D root + fifth; Maggot Brain vibrato weeps the pitch.
        vibratoPhase += 4.2 / sampleRate
        if vibratoPhase > 1 { vibratoPhase -= 1 }
        let vib = 1.0 + 0.012 * sin(vibratoPhase * 2 * .pi)
        let root = playFreq * pow(2.0, -2.0 / 12.0) * vib
        let fifth = root * pow(2.0, 7.0 / 12.0)
        let cents = pow(2.0, 5.0 / 1200.0)

        keyPhase += root / sampleRate
        keyPhase2 += (root * cents) / sampleRate
        keyPhase3 += fifth / sampleRate
        if keyPhase >= 1 { keyPhase -= floor(keyPhase) }
        if keyPhase2 >= 1 { keyPhase2 -= floor(keyPhase2) }
        if keyPhase3 >= 1 { keyPhase3 -= floor(keyPhase3) }

        let saw1 = Float(2 * keyPhase - 1)
        let saw2 = Float(2 * keyPhase2 - 1)
        let saw5 = Float(2 * keyPhase3 - 1)
        // Softer pulse — less icepick, more sustain body.
        let pulse: Float = keyPhase < 0.22 ? 0.7 : -0.45
        var x = saw1 * 0.32 + saw2 * 0.26 + saw5 * 0.32 + pulse * 0.12
        // Feedback-ish octave harmonic for Maggot Brain weep.
        let harm = sinApprox(Float(keyPhase * 4 * Double.pi)) * 0.18
        x += harm

        // Darker tone knob / cab into the clipper.
        let toneHz = Float(220 + cutoff * 1600)
        let toneCoeff = 1 - exp(-2 * Float.pi * (toneHz / sr))
        mtzLp += toneCoeff * (x - mtzLp)
        x = mtzLp

        // Heavier crush.
        x *= 34
        if x > 0.26 { x = 0.26 }
        else if x < -0.32 { x = -0.32 }
        x = tanhApprox(x * 5.5)

        let cabCoeff = 1 - exp(-2 * Float.pi * (1950 / sr))
        mtzPeak += cabCoeff * (x - mtzPeak)
        var out = mtzPeak

        // Low-mid death chug + liquid mid presence for the cry.
        let bodyCoeff = 1 - exp(-2 * Float.pi * (120 / sr))
        mtzHp += bodyCoeff * (out - mtzHp)
        let cry = (out - mtzHp) * 0.45
        out = out * 0.4 + mtzHp * 0.75 + cry * 0.55

        // Quiet pick scrape only.
        if pickEnv > 0.001 {
            let n = nextNoise()
            out += n * pickEnv * 0.22
            pickEnv *= 0.992
            if pickEnv < 0.001 { pickEnv = 0 }
        }

        return softClip(out * 1.55) * 0.68
    }

    mutating func renderPercussion(sampleRate: Double) -> Float {
        var mix: Float = 0
        for i in voices.indices {
            guard voices[i].active else { continue }
            var v = voices[i]
            let t = Float(v.age) / Float(max(1, v.length))
            // Skrew softens the amp envelope (melted decay).
            let env: Float = {
                switch v.laneFX {
                case .skrew:
                    let soft = 1 - t
                    return soft * soft * soft
                default:
                    return (1 - t) * (1 - t)
                }
            }()
            let lane = Int(v.kind >> 1)
            let isB = (v.kind & 1) != 0
            let n = nextNoise()
            var s: Float = 0

            switch lane {
            case 0: // bass
                let f0 = isB ? 95.0 : 75.0
                let f1 = isB ? 55.0 : 48.0
                let f = f0 + (f1 - f0) * Double(t)
                v.phase += f / sampleRate
                let ph = v.phase - floor(v.phase)
                if isB {
                    s = Float(2 * ph - 1) * 0.55 + sinApprox(Float(ph * 2 * .pi)) * 0.45
                } else {
                    s = sinApprox(Float(ph * 2 * .pi))
                }
                s *= env * v.level
            case 1: // snare
                let bodyF = isB ? 180.0 : 210.0
                v.phase += bodyF / sampleRate
                let ph = v.phase - floor(v.phase)
                let body = sinApprox(Float(ph * 2 * .pi)) * (isB ? 0.55 : 0.35)
                let noise = n * (isB ? 0.7 : 0.9)
                s = (body + noise) * env * v.level
            case 2: // hh
                let bright: Float = isB ? 0.35 : 0.7
                s = n * bright * env * v.level
                s -= filterZ * 0.15
            default: // effect — cosmic Minimoog/Solina laser pew-pew
                s = renderLaserPew(
                    voice: &v,
                    t: t,
                    env: env,
                    isB: isB,
                    sampleRate: sampleRate
                )
            }

            s = applyLaneInsert(s, voice: &v, t: t, env: env, noise: n, sampleRate: sampleRate)

            v.age += 1
            voices[i] = v
            mix += s
        }
        return mix
    }

    /// Per-lane costume after the dry voice.
    private mutating func applyLaneInsert(
        _ dry: Float,
        voice v: inout PercVoice,
        t: Float,
        env: Float,
        noise: Float,
        sampleRate: Double
    ) -> Float {
        switch v.laneFX {
        case .off, .clean:
            return dry

        case .zapp:
            // DX-100 / Heil Talkbox laser vocoder — wet and talking.
            let carrier: Float = ((v.age % 2) == 0) ? 1 : -1
            let am = 0.25 + 0.75 * abs(carrier) // harder DX bite
            let driven = softClip(dry * 2.2) * am
            // Wider vowel sweep “oo → eh → ee”
            let f1 = Float(420 + 520 * sin(Double(t) * .pi))
            let f2 = Float(780 + 1600 * t)
            let f3 = Float(2800 - 900 * t)
            let bp1 = bandpass(driven, freq: f1, q: 9, z: &v.fxZ1, sampleRate: sampleRate)
            let bp2 = bandpass(driven, freq: f2, q: 8, z: &v.fxZ2, sampleRate: sampleRate)
            let bp3 = bandpass(driven, freq: f3, q: 6, z: &v.fxZ3, sampleRate: sampleRate)
            // Light ring-mod grit for laser edge
            let ring = driven * sinApprox(Float(Double(v.age) * 900.0 / sampleRate * 2 * .pi))
            let talk = bp1 * 0.55 + bp2 * 0.5 + bp3 * 0.4 + ring * 0.22
            return softClip(dry * 0.12 + talk * 1.55)

        case .bopp:
            // Pronounced bassy clap under the dry hit.
            let thumpPhase = Double(v.age) * 78.0 / sampleRate
            let thump = sinApprox(Float(thumpPhase * 2 * .pi)) * Float(exp(Double(-t * 5.5))) * 1.15
            let clapGate: Float = t < 0.22 ? pow(1 - t / 0.22, 1.4) : 0
            let clapNoise = noise * clapGate * 1.25
            v.fxZ1 += 0.55 * (clapNoise - v.fxZ1)
            // Second body thump an octave-ish lower
            let thump2Phase = Double(v.age) * 48.0 / sampleRate
            let thump2 = sinApprox(Float(thump2Phase * 2 * .pi)) * Float(exp(Double(-t * 4))) * 0.7
            let clap = thump + thump2 + v.fxZ1
            return softClip(dry * 0.55 + clap * env * 1.05)

        case .skrew:
            // Houston sizzurp: syrup LPF, pitch wow via short delay, melted smear.
            let syrup: Float = 0.08 + 0.18 * (1 - t)
            v.fxZ1 += syrup * (dry - v.fxZ1)
            var wet = v.fxZ1
            if !v.skrewDelay.isEmpty {
                let depth = 0.55 + 0.45 * sin(Double(v.age) * 4.5 / sampleRate * 2 * .pi)
                let offset = max(1, Int(Double(v.skrewDelay.count - 1) * (0.35 + 0.35 * depth)))
                let di = (v.skrewIdx - offset + v.skrewDelay.count) % v.skrewDelay.count
                let delayed = v.skrewDelay[di]
                wet = wet * 0.62 + delayed * 0.48
                v.skrewDelay[v.skrewIdx] = v.fxZ1
                v.skrewIdx = (v.skrewIdx + 1) % v.skrewDelay.count
            }
            // Extra dark pull + soft clip.
            v.fxZ2 += 0.12 * (wet - v.fxZ2)
            return softClip(v.fxZ2 * 1.1)
        }
    }

    /// Cheap resonant bandpass (state-variable-ish one-pole difference).
    private func bandpass(
        _ x: Float,
        freq: Float,
        q: Float,
        z: inout Float,
        sampleRate: Double
    ) -> Float {
        let f = max(40, min(freq, Float(sampleRate * 0.45)))
        let w = f / Float(sampleRate)
        let coeff = 1 - exp(-2 * Float.pi * w)
        let hp = x - z
        z += coeff * hp
        return hp * min(q, 12) * 0.22
    }

    mutating func nextNoise() -> Float {
        noiseState = noiseState &* 1_664_525 &+ 1_013_904_223
        let u = Float(noiseState >> 9) / Float(1 << 23)
        return u * 2 - 1
    }

    /// Effect A = quick "pew"; Effect B = longer resonant "zap".
    /// Pitch dive + resonant filter envelope + thin detuned layer (Minimoog/Solina spirit).
    private mutating func renderLaserPew(
        voice v: inout PercVoice,
        t: Float,
        env: Float,
        isB: Bool,
        sampleRate: Double
    ) -> Float {
        let td = Double(t)
        // Pitch envelope: high laser start → rubbery mid/low (exponential dive).
        let fStart = isB ? 3200.0 : 2400.0
        let fEnd = isB ? 180.0 : 420.0
        let curve = isB ? 4.2 : 6.5
        let freq = fStart * pow(fEnd / fStart, pow(td, 1.0 / curve))

        // Primary osc: square-ish (Minimoog) with a touch of saw grit.
        v.phase += freq / sampleRate
        if v.phase >= 1 { v.phase -= floor(v.phase) }
        let ph = v.phase
        let square: Float = ph < 0.5 ? 0.92 : -0.92
        let saw = Float(2 * ph - 1)
        var osc = square * 0.72 + saw * 0.28

        // Solina-ish thin second layer: slightly detuned sine/triangle "string" sheen.
        let detune = isB ? 1.007 : 1.012
        v.phase2 += (freq * detune) / sampleRate
        if v.phase2 >= 1 { v.phase2 -= floor(v.phase2) }
        let ph2 = v.phase2
        let string = Float(ph2 < 0.5 ? (4 * ph2 - 1) : (3 - 4 * ph2)) * (isB ? 0.35 : 0.22)
        osc += string

        // Filter cutoff envelope: opens fast then squelches shut (resonance scream).
        let cutOpen: Float = isB ? 0.92 : 0.78
        let cutClosed: Float = isB ? 0.06 : 0.12
        let cutAttack: Float = isB ? 0.08 : 0.04
        let cutHold: Float = isB ? 0.18 : 0.10
        let cutEnv: Float
        if t < cutAttack {
            cutEnv = t / cutAttack
        } else if t < cutHold {
            cutEnv = 1
        } else {
            let u = (t - cutHold) / max(Float(0.001), 1 - cutHold)
            cutEnv = max(Float(0), 1 - u * u)
        }
        let cut = cutClosed + (cutOpen - cutClosed) * cutEnv
        let res: Float = isB ? 0.78 : 0.62

        // Resonant low-pass (two poles + feedback) — the "funkifying" squelch.
        let hp = osc - v.filterZ
        v.filterZ += cut * (osc - v.filterZ + res * hp)
        v.filterZ2 += cut * (v.filterZ - v.filterZ2)
        var tone = v.filterZ2

        // Extra resonant peak as cutoff falls (laser "pew" bite).
        let peak = (osc - v.filterZ2) * res * cutEnv * (isB ? Float(0.55) : Float(0.4))
        tone += peak

        // Amp: snappy attack, then the shared decay env.
        let ampAttack: Float = isB ? 0.02 : 0.012
        let amp: Float = t < ampAttack ? (t / ampAttack) : 1
        tone = softClip(tone * 1.35) * amp * env * v.level

        return tone * (isB ? Float(0.9) : Float(0.95))
    }
}

private func softClip(_ x: Float) -> Float {
    x / (1 + abs(x))
}

private func tanhApprox(_ x: Float) -> Float {
    let x2 = x * x
    return x * (27 + x2) / (27 + 9 * x2)
}

private func sinApprox(_ x: Float) -> Float {
    // x in radians; wrap roughly
    var t = x / (2 * .pi)
    t -= floor(t)
    let p = t * 2 - 1
    return 4 * p * (1 - abs(p))
}
