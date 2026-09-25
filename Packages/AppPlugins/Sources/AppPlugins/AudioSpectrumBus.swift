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

    private let lock = NSLock()
    private var frame = AudioSpectrumFrame.idle
    private var provider = false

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

    public func setProviderAvailable(_ available: Bool) {
        lock.lock()
        provider = available
        if !available {
            frame = .idle
        }
        lock.unlock()
    }
}
