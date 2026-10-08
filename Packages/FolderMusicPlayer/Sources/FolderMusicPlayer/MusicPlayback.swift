import AppPlugins
import AVFoundation
import Foundation

/// Named weird FX presets for the folder music toy.
enum WeirdEffect: String, CaseIterable {
    case off
    case telephone
    case alien
    case broken
    case underwater
    case chipmunk
    case molasses
    case walkie
    case cave
    case vhs
    case robot
    case helium
    case demon
    case stutter
    case fax
    case garage
    case bee
    case drunk

    var title: String {
        switch self {
        case .off: return "FX Off"
        case .telephone: return "Phone"
        case .alien: return "Alien"
        case .broken: return "Broken"
        case .underwater: return "Wet"
        case .chipmunk: return "Chipmunk"
        case .molasses: return "Molasses"
        case .walkie: return "Walkie"
        case .cave: return "Cave"
        case .vhs: return "VHS"
        case .robot: return "Robot"
        case .helium: return "Helium"
        case .demon: return "Demon"
        case .stutter: return "Stutter"
        case .fax: return "Fax"
        case .garage: return "Garage"
        case .bee: return "Bee"
        case .drunk: return "Drunk"
        }
    }
}

/// AVAudioEngine playback with a live FFT tap, 5-band EQ, and silly FX.
final class MusicPlayback {
    static let eqBandCount = 5
    static let eqFrequencies: [Float] = [60, 250, 1_000, 4_000, 12_000]
    static let eqLabels = ["60", "250", "1k", "4k", "12k"]
    static let eqGainRange: ClosedRange<Float> = -12...12

    var onTrackEnded: (() -> Void)?

    private let engine = AVAudioEngine()
    private let playerNode = AVAudioPlayerNode()
    private let eqNode = AVAudioUnitEQ(numberOfBands: eqBandCount)
    private let distortionNode = AVAudioUnitDistortion()
    private let delayNode = AVAudioUnitDelay()
    private let reverbNode = AVAudioUnitReverb()
    private let timePitchNode = AVAudioUnitTimePitch()
    /// Volume gate for stutter / drunken amplitude wobble.
    private let effectGateNode = AVAudioMixerNode()
    private let analyzer = SpectrumAnalyzer(fftSize: 1024, bandCount: 16)

    private var audioFile: AVAudioFile?
    private var segmentStartFrame: AVAudioFramePosition = 0
    private var hasTap = false
    private var scheduleID = UUID()
    private var modulationTimer: Timer?
    private var modulationPhase: Double = 0

    private let bandLock = NSLock()
    private var bandsStorage: [Float]

    private(set) var currentURL: URL?
    private(set) var eqGains: [Float]
    private(set) var weirdEffect: WeirdEffect = .off

    init() {
        bandsStorage = Array(repeating: 0, count: analyzer.bandCount)
        eqGains = Array(repeating: 0, count: Self.eqBandCount)
        engine.attach(playerNode)
        engine.attach(eqNode)
        engine.attach(distortionNode)
        engine.attach(delayNode)
        engine.attach(reverbNode)
        engine.attach(timePitchNode)
        engine.attach(effectGateNode)
        configureEQBands()
        applyWeirdEffect(.off)
    }

    deinit {
        stopModulation()
    }

    var isPlaying: Bool { playerNode.isPlaying }

    var duration: TimeInterval {
        guard let file = audioFile else { return 0 }
        return Double(file.length) / file.processingFormat.sampleRate
    }

    var currentTime: TimeInterval {
        guard let file = audioFile else { return 0 }
        let rate = file.processingFormat.sampleRate
        guard rate > 0 else { return 0 }
        if let nodeTime = playerNode.lastRenderTime,
           let playerTime = playerNode.playerTime(forNodeTime: nodeTime) {
            let frame = segmentStartFrame + playerTime.sampleTime
            return min(duration, max(0, Double(frame) / rate))
        }
        return min(duration, max(0, Double(segmentStartFrame) / rate))
    }

    var progress: Double {
        let total = duration
        guard total > 0 else { return 0 }
        return min(1, max(0, currentTime / total))
    }

    /// Latest FFT band levels (0...1), safe to read from the main thread.
    var spectrumBands: [Float] {
        bandLock.lock()
        defer { bandLock.unlock() }
        return bandsStorage
    }

    func setEQGain(band: Int, db: Float) {
        guard Self.eqBandCount > 0, band >= 0, band < Self.eqBandCount else { return }
        let clamped = min(Self.eqGainRange.upperBound, max(Self.eqGainRange.lowerBound, db))
        eqGains[band] = clamped
        eqNode.bands[band].gain = clamped
    }

    func setEQGains(_ gains: [Float]) {
        for index in 0..<Self.eqBandCount {
            let value = index < gains.count ? gains[index] : 0
            setEQGain(band: index, db: value)
        }
    }

    func resetEQ() {
        setEQGains(Array(repeating: 0, count: Self.eqBandCount))
    }

    func setWeirdEffect(_ effect: WeirdEffect) {
        weirdEffect = effect
        applyWeirdEffect(effect)
    }

    func play(_ url: URL, autoplay: Bool = true) throws {
        prepareForNewFile()
        let file = try AVAudioFile(forReading: url)
        audioFile = file
        currentURL = url

        let format = file.processingFormat
        analyzer.updateSampleRate(format.sampleRate)
        reconnectGraph(format: format)
        installTap(format: format)

        if !engine.isRunning {
            try engine.start()
        }
        schedule(from: 0, play: autoplay)
    }

    func pause() {
        playerNode.pause()
        zeroBands()
    }

    func resume() {
        guard audioFile != nil else { return }
        if !engine.isRunning {
            try? engine.start()
        }
        playerNode.play()
    }

    func stop() {
        invalidateSchedule()
        stopModulation()
        playerNode.stop()
        removeTapIfNeeded()
        if engine.isRunning {
            engine.stop()
        }
        audioFile = nil
        segmentStartFrame = 0
        currentURL = nil
        zeroBands()
    }

    func seek(progress: Double) {
        guard let file = audioFile else { return }
        let clamped = min(1, max(0, progress))
        let frame = AVAudioFramePosition(Double(file.length) * clamped)
        let shouldPlay = playerNode.isPlaying
        schedule(from: frame, play: shouldPlay)
    }

    // MARK: - Graph / FX

    private func configureEQBands() {
        for (index, frequency) in Self.eqFrequencies.enumerated() {
            let band = eqNode.bands[index]
            band.filterType = .parametric
            band.frequency = frequency
            band.bandwidth = 1.0
            band.gain = eqGains[index]
            band.bypass = false
        }
        eqNode.globalGain = 0
    }

    private func reconnectGraph(format: AVAudioFormat) {
        if playerNode.engine == nil { engine.attach(playerNode) }
        if eqNode.engine == nil { engine.attach(eqNode) }
        if distortionNode.engine == nil { engine.attach(distortionNode) }
        if delayNode.engine == nil { engine.attach(delayNode) }
        if reverbNode.engine == nil { engine.attach(reverbNode) }
        if timePitchNode.engine == nil { engine.attach(timePitchNode) }
        if effectGateNode.engine == nil { engine.attach(effectGateNode) }

        engine.disconnectNodeOutput(playerNode)
        engine.disconnectNodeOutput(eqNode)
        engine.disconnectNodeOutput(distortionNode)
        engine.disconnectNodeOutput(delayNode)
        engine.disconnectNodeOutput(reverbNode)
        engine.disconnectNodeOutput(timePitchNode)
        engine.disconnectNodeOutput(effectGateNode)

        // player → EQ → distortion → delay → reverb → timePitch → gate → mixer
        engine.connect(playerNode, to: eqNode, format: format)
        engine.connect(eqNode, to: distortionNode, format: format)
        engine.connect(distortionNode, to: delayNode, format: format)
        engine.connect(delayNode, to: reverbNode, format: format)
        engine.connect(reverbNode, to: timePitchNode, format: format)
        engine.connect(timePitchNode, to: effectGateNode, format: format)
        engine.connect(effectGateNode, to: engine.mainMixerNode, format: format)
    }

    private func applyWeirdEffect(_ effect: WeirdEffect) {
        stopModulation()
        configureEQBands() // restore user EQ before applying preset-only band tweaks
        effectGateNode.outputVolume = 1

        // Defaults: bypass the silly stuff.
        distortionNode.wetDryMix = 0
        distortionNode.preGain = 0
        delayNode.wetDryMix = 0
        delayNode.delayTime = 0.2
        delayNode.feedback = 0
        delayNode.lowPassCutoff = 15_000
        reverbNode.wetDryMix = 0
        timePitchNode.rate = 1
        timePitchNode.pitch = 0
        timePitchNode.overlap = 8

        switch effect {
        case .off:
            break
        case .telephone:
            distortionNode.loadFactoryPreset(.multiCellphoneConcert)
            distortionNode.wetDryMix = 70
        case .alien:
            distortionNode.loadFactoryPreset(.speechAlienChatter)
            distortionNode.wetDryMix = 55
            delayNode.delayTime = 0.18
            delayNode.feedback = 45
            delayNode.lowPassCutoff = 3_500
            delayNode.wetDryMix = 35
            timePitchNode.pitch = 350
        case .broken:
            distortionNode.loadFactoryPreset(.multiEverythingIsBroken)
            distortionNode.wetDryMix = 80
            delayNode.delayTime = 0.05
            delayNode.feedback = 20
            delayNode.wetDryMix = 25
        case .underwater:
            reverbNode.loadFactoryPreset(.cathedral)
            reverbNode.wetDryMix = 55
            delayNode.delayTime = 0.35
            delayNode.feedback = 40
            delayNode.lowPassCutoff = 800
            delayNode.wetDryMix = 45
        case .chipmunk:
            timePitchNode.rate = 1.35
            timePitchNode.pitch = 700
            distortionNode.loadFactoryPreset(.speechGoldenPi)
            distortionNode.wetDryMix = 20
        case .molasses:
            timePitchNode.rate = 0.72
            timePitchNode.pitch = -450
            reverbNode.loadFactoryPreset(.mediumHall)
            reverbNode.wetDryMix = 30
        case .walkie:
            distortionNode.loadFactoryPreset(.speechRadioTower)
            distortionNode.wetDryMix = 85
            distortionNode.preGain = 4
            delayNode.delayTime = 0.04
            delayNode.feedback = 10
            delayNode.lowPassCutoff = 2_200
            delayNode.wetDryMix = 20
            eqNode.bands[0].gain = -8
            eqNode.bands[4].gain = -10
        case .cave:
            reverbNode.loadFactoryPreset(.cathedral)
            reverbNode.wetDryMix = 80
            delayNode.delayTime = 0.55
            delayNode.feedback = 55
            delayNode.lowPassCutoff = 4_000
            delayNode.wetDryMix = 50
        case .vhs:
            distortionNode.loadFactoryPreset(.drumsLoFi)
            distortionNode.wetDryMix = 45
            delayNode.lowPassCutoff = 2_800
            delayNode.delayTime = 0.03
            delayNode.feedback = 8
            delayNode.wetDryMix = 15
            reverbNode.loadFactoryPreset(.smallRoom)
            reverbNode.wetDryMix = 12
            startModulation(kind: .vhs)
        case .robot:
            distortionNode.loadFactoryPreset(.speechCosmicInterference)
            distortionNode.wetDryMix = 65
            delayNode.delayTime = 0.12
            delayNode.feedback = 55
            delayNode.lowPassCutoff = 5_000
            delayNode.wetDryMix = 40
            timePitchNode.pitch = -120
        case .helium:
            timePitchNode.rate = 1.55
            timePitchNode.pitch = 1_200
            distortionNode.loadFactoryPreset(.speechWaves)
            distortionNode.wetDryMix = 15
        case .demon:
            timePitchNode.rate = 0.62
            timePitchNode.pitch = -900
            distortionNode.loadFactoryPreset(.multiDistortedCubed)
            distortionNode.wetDryMix = 35
            reverbNode.loadFactoryPreset(.largeHall)
            reverbNode.wetDryMix = 25
        case .stutter:
            distortionNode.loadFactoryPreset(.drumsBufferBeats)
            distortionNode.wetDryMix = 25
            startModulation(kind: .stutter)
        case .fax:
            distortionNode.loadFactoryPreset(.multiDecimated3)
            distortionNode.wetDryMix = 75
            delayNode.delayTime = 0.08
            delayNode.feedback = 30
            delayNode.lowPassCutoff = 3_000
            delayNode.wetDryMix = 30
            timePitchNode.pitch = 150
            eqNode.bands[0].gain = -6
            eqNode.bands[4].gain = -8
        case .garage:
            reverbNode.loadFactoryPreset(.mediumHall)
            reverbNode.wetDryMix = 45
            delayNode.delayTime = 0.22
            delayNode.feedback = 25
            delayNode.lowPassCutoff = 3_200
            delayNode.wetDryMix = 40
            eqNode.bands[3].gain = -4
            eqNode.bands[4].gain = -6
        case .bee:
            eqNode.bands[2].filterType = .parametric
            eqNode.bands[2].frequency = 1_100
            eqNode.bands[2].bandwidth = 0.12
            eqNode.bands[2].gain = 12
            timePitchNode.pitch = 90
            distortionNode.loadFactoryPreset(.speechWaves)
            distortionNode.wetDryMix = 18
            delayNode.delayTime = 0.02
            delayNode.feedback = 35
            delayNode.wetDryMix = 20
        case .drunk:
            reverbNode.loadFactoryPreset(.mediumChamber)
            reverbNode.wetDryMix = 20
            delayNode.delayTime = 0.15
            delayNode.feedback = 20
            delayNode.wetDryMix = 25
            startModulation(kind: .drunk)
        }
    }

    private enum ModulationKind {
        case stutter
        case drunk
        case vhs
    }

    private func stopModulation() {
        modulationTimer?.invalidate()
        modulationTimer = nil
        modulationPhase = 0
        effectGateNode.outputVolume = 1
    }

    private func startModulation(kind: ModulationKind) {
        stopModulation()
        modulationPhase = 0
        // ~30 Hz update keeps it cheap and toy-like.
        let timer = Timer(timeInterval: 1.0 / 30.0, repeats: true) { [weak self] _ in
            self?.tickModulation(kind)
        }
        RunLoop.main.add(timer, forMode: .common)
        modulationTimer = timer
    }

    private func tickModulation(_ kind: ModulationKind) {
        modulationPhase += 1.0 / 30.0
        let t = modulationPhase
        switch kind {
        case .stutter:
            // Hard gate ~8 Hz.
            let on = sin(t * 2 * .pi * 8) > 0
            effectGateNode.outputVolume = on ? 1 : 0.02
        case .drunk:
            // Slow pitch wander + soft volume sway.
            timePitchNode.pitch = Float(sin(t * 2 * .pi * 0.35) * 280)
            timePitchNode.rate = Float(1 + sin(t * 2 * .pi * 0.22) * 0.08)
            effectGateNode.outputVolume = Float(0.75 + sin(t * 2 * .pi * 0.5) * 0.25)
        case .vhs:
            // Wow & flutter.
            timePitchNode.pitch = Float(sin(t * 2 * .pi * 0.7) * 90 + sin(t * 2 * .pi * 2.3) * 35)
            timePitchNode.rate = Float(1 + sin(t * 2 * .pi * 0.55) * 0.04)
        }
    }

    // MARK: - Internals

    private func prepareForNewFile() {
        invalidateSchedule()
        playerNode.stop()
        removeTapIfNeeded()
        segmentStartFrame = 0
        zeroBands()
    }

    private func invalidateSchedule() {
        scheduleID = UUID()
    }

    private func schedule(from startFrame: AVAudioFramePosition, play: Bool) {
        guard let file = audioFile else { return }
        let length = file.length
        let start = min(max(0, startFrame), max(0, length - 1))
        let remaining = AVAudioFrameCount(max(0, length - start))
        segmentStartFrame = start

        invalidateSchedule()
        let id = scheduleID
        playerNode.stop()

        guard remaining > 0 else {
            finishTrack(expectedID: id)
            return
        }

        playerNode.scheduleSegment(
            file,
            startingFrame: start,
            frameCount: remaining,
            at: nil,
            completionCallbackType: .dataPlayedBack
        ) { [weak self] _ in
            DispatchQueue.main.async {
                self?.finishTrack(expectedID: id)
            }
        }

        if play {
            if !engine.isRunning {
                try? engine.start()
            }
            playerNode.play()
        }
    }

    private func finishTrack(expectedID: UUID) {
        guard expectedID == scheduleID else { return }
        invalidateSchedule()
        playerNode.stop()
        zeroBands()
        onTrackEnded?()
    }

    private func installTap(format: AVAudioFormat) {
        removeTapIfNeeded()
        // Tap the player (pre-FX) so the visualizer still reads the file’s PCM.
        playerNode.installTap(onBus: 0, bufferSize: 1024, format: format) { [weak self] buffer, _ in
            self?.analyze(buffer)
        }
        hasTap = true
    }

    private func removeTapIfNeeded() {
        guard hasTap else { return }
        playerNode.removeTap(onBus: 0)
        hasTap = false
    }

    private func analyze(_ buffer: AVAudioPCMBuffer) {
        guard playerNode.isPlaying,
              let channels = buffer.floatChannelData,
              buffer.frameLength > 0 else {
            return
        }

        let frames = Int(buffer.frameLength)
        let channelCount = Int(buffer.format.channelCount)
        var mono = [Float](repeating: 0, count: frames)
        if channelCount <= 1 {
            memcpy(&mono, channels[0], frames * MemoryLayout<Float>.size)
        } else {
            let scale = 1 / Float(channelCount)
            for c in 0..<channelCount {
                let src = channels[c]
                for i in 0..<frames {
                    mono[i] += src[i] * scale
                }
            }
        }

        let levels = analyzer.bands(from: &mono, frameCount: frames)
        let waveform = Self.downsampleWaveform(mono)
        var sumSquares: Float = 0
        for sample in mono {
            sumSquares += sample * sample
        }
        let rms = sqrtf(sumSquares / Float(max(frames, 1)))
        let level = min(1, max(0, (20 * log10f(max(rms, 1e-9)) + 50) / 50))

        bandLock.lock()
        bandsStorage = levels
        bandLock.unlock()

        AudioSpectrumBus.shared.appendPCM(mono)
        AudioSpectrumBus.shared.publish(
            AudioSpectrumFrame(
                bands: levels,
                waveform: waveform,
                level: level,
                isPlaying: true,
                timestamp: ProcessInfo.processInfo.systemUptime
            )
        )
    }

    private func zeroBands() {
        bandLock.lock()
        bandsStorage = Array(repeating: 0, count: analyzer.bandCount)
        bandLock.unlock()
        AudioSpectrumBus.shared.publish(.idle)
    }

    private static func downsampleWaveform(_ mono: [Float]) -> [Float] {
        let count = AudioSpectrumFrame.waveformCount
        var waveform = [Float](repeating: 0, count: count)
        guard !mono.isEmpty else { return waveform }
        if mono.count >= count {
            let step = Float(mono.count) / Float(count)
            for index in 0..<count {
                let source = min(mono.count - 1, Int(Float(index) * step))
                waveform[index] = max(-1, min(1, mono[source]))
            }
        } else {
            for index in 0..<mono.count {
                waveform[index] = max(-1, min(1, mono[index]))
            }
        }
        return waveform
    }
}
