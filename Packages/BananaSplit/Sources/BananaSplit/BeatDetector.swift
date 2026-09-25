import Foundation

final class BeatDetector {
    private var history = [Float](repeating: 0, count: 43)
    private var cursor = 0
    private var filled = 0
    private var lastBeat: TimeInterval = -1
    private var pulse: Float = 0

    func tick(bass: Float, now: TimeInterval, dt: Float) -> Float {
        history[cursor] = bass
        cursor = (cursor + 1) % history.count
        filled = min(filled + 1, history.count)

        let slice = history.prefix(filled)
        let mean = slice.reduce(0, +) / Float(max(filled, 1))
        var variance: Float = 0
        for value in slice {
            let delta = value - mean
            variance += delta * delta
        }
        variance /= Float(max(filled, 1))
        let threshold = mean + 1.35 * sqrt(max(variance, 1e-6))

        pulse *= pow(0.12, max(dt, 0.001) * 3)
        if filled > 8, bass > threshold, bass > 0.16, now - lastBeat > 0.25 {
            lastBeat = now
            pulse = 1
        }
        return min(1, max(0, pulse))
    }

    func reset() {
        history = Array(repeating: 0, count: history.count)
        cursor = 0
        filled = 0
        lastBeat = -1
        pulse = 0
    }
}
