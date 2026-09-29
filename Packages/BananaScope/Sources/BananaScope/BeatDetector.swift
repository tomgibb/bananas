import Foundation

/// Kick / hat envelopes plus a locked tempo grid — drummer pocket, not free-run flash.
struct BeatTick {
    /// Downbeat / kick envelope (instant attack, quarter-note decay).
    var kick: Float = 0
    /// Snare / hat transient envelope from mid–treble flux.
    var hat: Float = 0
    /// 0...1 through the current beat period (0 = pocket).
    var phase: Float = 0
    /// Estimated BPM once locked; 0 before lock.
    var bpm: Float = 0
}

final class BeatDetector {
    private var previousBass: Float = 0
    private var previousMid: Float = 0
    private var previousTreble: Float = 0
    private var previousBands = [Float](repeating: 0, count: 16)

    private var bassFloor: Float = 0.12
    private var fluxFloor: Float = 0.08

    private var kickEnv: Float = 0
    private var hatEnv: Float = 0

    private var lastKickTime: TimeInterval = -10
    private var lastHatTime: TimeInterval = -10

    /// Inter-onset intervals used to lock tempo (seconds).
    private var intervals = [Double]()
    private var period: Double = 0
    private var nextGrid: TimeInterval = -1
    private var phaseOrigin: TimeInterval = 0
    private var locked = false

    func tick(
        bands: [Float],
        bass: Float,
        mid: Float,
        treble: Float,
        energy: Float,
        now: TimeInterval,
        dt: Float
    ) -> BeatTick {
        bassFloor = bassFloor * 0.985 + bass * 0.015
        let flux = spectralFlux(bands)
        fluxFloor = fluxFloor * 0.97 + flux * 0.03

        let bassRise = bass - previousBass
        let midRise = mid - previousMid
        let trebleRise = treble - previousTreble

        let kickOnset =
            bassRise > 0.045 + bassFloor * 0.12
            && bass > bassFloor * 1.15 + 0.06
            && bass > previousBass * 1.08
            && energy > 0.04

        let hatOnset =
            flux > fluxFloor * 1.55 + 0.05
            && (midRise > 0.03 || trebleRise > 0.025)
            && mid + treble > bass * 0.55
            && now - lastHatTime > 0.07

        let periodNow = max(period, 0.32)
        let window = max(0.045, periodNow * 0.12)

        if kickOnset, now - lastKickTime > 0.12 {
            registerKick(at: now)
        } else if locked, nextGrid > 0,
                  now >= nextGrid - window * 0.35,
                  now - lastKickTime > periodNow * 0.55 {
            // Ghost downbeat when the drummer rests — stay in the pocket.
            fireKick(at: now, strength: 0.72)
            advanceGrid(from: now)
        }

        if hatOnset {
            lastHatTime = now
            hatEnv = max(hatEnv, min(1, 0.55 + flux * 1.4))
        }

        let kickTau = Float(locked ? max(0.045, period * 0.22) : 0.09)
        let hatTau = Float(locked ? max(0.028, period * 0.12) : 0.05)
        kickEnv *= exp(-dt / kickTau)
        hatEnv *= exp(-dt / hatTau)
        if kickEnv < 0.02 { kickEnv = 0 }
        if hatEnv < 0.02 { hatEnv = 0 }

        previousBass = bass
        previousMid = mid
        previousTreble = treble
        for i in 0..<min(16, bands.count) {
            previousBands[i] = bands[i]
        }

        var phase: Float = 0
        if locked, period > 0.01 {
            let elapsed = now - phaseOrigin
            phase = Float(elapsed / period - floor(elapsed / period))
            if nextGrid > 0 {
                while now > nextGrid + period * 0.55 {
                    nextGrid += period
                }
            }
        }

        return BeatTick(
            kick: min(1, kickEnv),
            hat: min(1, hatEnv),
            phase: phase,
            bpm: locked ? Float(60 / period) : 0
        )
    }

    func reset() {
        previousBass = 0
        previousMid = 0
        previousTreble = 0
        previousBands = Array(repeating: 0, count: 16)
        bassFloor = 0.12
        fluxFloor = 0.08
        kickEnv = 0
        hatEnv = 0
        lastKickTime = -10
        lastHatTime = -10
        intervals.removeAll()
        period = 0
        nextGrid = -1
        phaseOrigin = 0
        locked = false
    }

    // MARK: - Private

    private func spectralFlux(_ bands: [Float]) -> Float {
        var sum: Float = 0
        let n = min(bands.count, previousBands.count)
        guard n > 0 else { return 0 }
        for i in 0..<n {
            sum += max(0, bands[i] - previousBands[i])
        }
        return sum / Float(n)
    }

    private func registerKick(at now: TimeInterval) {
        let io = now - lastKickTime
        // Acceptable tempo range ~55–200 BPM.
        if io >= 0.3, io <= 1.1 {
            intervals.append(io)
            if intervals.count > 10 {
                intervals.removeFirst(intervals.count - 10)
            }
            if intervals.count >= 3 {
                let sorted = intervals.sorted()
                let median = sorted[sorted.count / 2]
                if locked {
                    period = period * 0.72 + median * 0.28
                } else {
                    period = median
                }
                locked = true
            }
        }

        // Quantize into the pocket when we're close to the grid.
        var fireAt = now
        if locked, nextGrid > 0 {
            let err = now - nextGrid
            if abs(err) < max(0.05, period * 0.14) {
                fireAt = nextGrid
            }
        }

        fireKick(at: fireAt, strength: 1)
        if locked {
            phaseOrigin = fireAt
            advanceGrid(from: fireAt)
        } else {
            lastKickTime = fireAt
        }
    }

    private func fireKick(at now: TimeInterval, strength: Float) {
        lastKickTime = now
        kickEnv = max(kickEnv, strength)
    }

    private func advanceGrid(from beat: TimeInterval) {
        guard period > 0.01 else { return }
        nextGrid = beat + period
        phaseOrigin = beat
    }
}
