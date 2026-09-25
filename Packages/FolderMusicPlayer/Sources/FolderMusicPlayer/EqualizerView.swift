import AppKit
import ClassicUI

/// Spectrum bars driven by live FFT band levels (0...1).
final class EqualizerView: NSView {
    var classic = true {
        didSet { needsDisplay = true }
    }

    private var levels: [CGFloat]
    private let floor: CGFloat = 0.04

    init(barCount: Int = 16) {
        levels = Array(repeating: floor, count: barCount)
        super.init(frame: .zero)
        translatesAutoresizingMaskIntoConstraints = false
        wantsLayer = false
        setContentHuggingPriority(.defaultLow, for: .horizontal)
        setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        setContentHuggingPriority(.required, for: .vertical)
        setContentCompressionResistancePriority(.required, for: .vertical)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override var intrinsicContentSize: NSSize {
        NSSize(width: NSView.noIntrinsicMetric, height: 18)
    }

    /// Update from real spectrum bands. Missing bands decay toward the floor.
    func tick(bands: [Float]) {
        for index in levels.indices {
            let target: CGFloat
            if index < bands.count {
                target = max(floor, min(1, CGFloat(bands[index])))
            } else {
                target = floor
            }
            // Attack faster than release so transients read clearly.
            let rate: CGFloat = target > levels[index] ? 0.55 : 0.22
            levels[index] += (target - levels[index]) * rate
        }
        needsDisplay = true
    }

    func tickIdle() {
        tick(bands: [])
    }

    override func draw(_ dirtyRect: NSRect) {
        let bounds = self.bounds
        let barCount = levels.count
        guard barCount > 0, bounds.width > 1, bounds.height > 1 else { return }

        let gap: CGFloat = 1
        let barWidth = max(1, (bounds.width - gap * CGFloat(barCount - 1)) / CGFloat(barCount))
        let fill = classic ? ClassicColors.standard.accent : NSColor.controlAccentColor

        for (index, level) in levels.enumerated() {
            let height = max(2, bounds.height * level)
            let x = CGFloat(index) * (barWidth + gap)
            let bar = NSRect(x: x, y: 0, width: barWidth, height: height)
            fill.setFill()
            bar.fill()
        }
    }
}
