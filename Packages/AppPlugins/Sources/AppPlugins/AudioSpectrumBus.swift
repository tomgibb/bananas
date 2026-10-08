import Foundation

/// Latest FFT / waveform snapshot from a playback plugin. Safe to copy across threads.
public struct AudioSpectrumFrame: Sendable {
    public static let bandCount = 16
    public static let waveformCount = 256

    /// Log-spaced 40 Hz–16 kHz levels in 0...1.
    public var bands: [Float]
    /// Downsampled mono PCM in -1...1.
    public var waveform: [Float]
    /// RMS loudness envelope in 0...1.
    public var level: Float
    public var isPlaying: Bool
    public var timestamp: TimeInterval

    public init(
        bands: [Float],
        waveform: [Float],
        level: Float,
        isPlaying: Bool,
        timestamp: TimeInterval
    ) {
        self.bands = bands
        self.waveform = waveform
        self.level = level
        self.isPlaying = isPlaying
        self.timestamp = timestamp
    }

    public static var idle: AudioSpectrumFrame {
        AudioSpectrumFrame(
            bands: Array(repeating: 0, count: bandCount),
            waveform: Array(repeating: 0, count: waveformCount),
            level: 0,
            isPlaying: false,
            timestamp: 0
        )
    }
}

/// Cross-plugin audio tap. BananaPlayer publishes; visualizers poll `latest`.
public final class AudioSpectrumBus: @unchecked Sendable {
    public static let shared = AudioSpectrumBus()

    /// Mono PCM ring capacity for MilkDrop / projectM.
    public static let pcmCapacity = 4096

    private let lock = NSLock()
    private var frame = AudioSpectrumFrame.idle
    private var provider = false
    private var pcmRing = [Float](repeating: 0, count: pcmCapacity)
    private var pcmWrite = 0
    private var pcmCount = 0

    private init() {}

    public var latest: AudioSpectrumFrame {
        lock.lock()
        defer { lock.unlock() }
        return frame
    }

    /// True while a playback plugin is alive and able to feed the bus.
    public var hasProvider: Bool {
        lock.lock()
        defer { lock.unlock() }
        return provider
    }

    public func publish(_ frame: AudioSpectrumFrame) {
        lock.lock()
        self.frame = frame
        lock.unlock()
    }

    /// Append mono PCM samples (-1...1) for engines that want continuous audio (projectM).
    public func appendPCM(_ samples: [Float]) {
        guard !samples.isEmpty else { return }
        lock.lock()
        defer { lock.unlock() }
        for sample in samples {
            pcmRing[pcmWrite] = max(-1, min(1, sample))
            pcmWrite = (pcmWrite + 1) % Self.pcmCapacity
            if pcmCount < Self.pcmCapacity {
                pcmCount += 1
            }
        }
    }

    /// Drain all pending PCM since the last call (oldest → newest).
    public func drainPCM() -> [Float] {
        lock.lock()
        defer { lock.unlock() }
        guard pcmCount > 0 else { return [] }
        var out = [Float](repeating: 0, count: pcmCount)
        let start = (pcmWrite - pcmCount + Self.pcmCapacity) % Self.pcmCapacity
        for i in 0..<pcmCount {
            out[i] = pcmRing[(start + i) % Self.pcmCapacity]
        }
        pcmCount = 0
        return out
    }

    public func setProviderAvailable(_ available: Bool) {
        lock.lock()
        provider = available
        if !available {
            frame = .idle
            pcmCount = 0
            pcmWrite = 0
        }
        lock.unlock()
    }
}
