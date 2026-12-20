import AppKit
import ClassicUI
import Foundation

/// First-time 3D model pack download screen matching Banana Blaster's cockpit briefing look.
final class ModelDownloadView: NSView {
    var onRetry: (() -> Void)?

    private var state: ModelAssetStore.State = .idle
    private var animPhase: CGFloat = 0
    private var animTimer: Timer?
    private let retryButton = NSButton(title: "RETRY DOWNLOAD", target: nil, action: nil)

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        wantsLayer = true
        layer?.backgroundColor = NSColor.black.cgColor
        configureRetryButton()
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    deinit {
        stopAnimation()
    }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        if window != nil {
            startAnimation()
        } else {
            stopAnimation()
        }
    }

    override func layout() {
        super.layout()
        let btnW: CGFloat = 190
        let btnH: CGFloat = 32
        retryButton.frame = NSRect(
            x: (bounds.width - btnW) * 0.5,
            y: bounds.height * 0.30,
            width: btnW,
            height: btnH
        )
    }

    func update(state: ModelAssetStore.State) {
        self.state = state
        if case .failed = state {
            retryButton.isHidden = false
            needsLayout = true
        } else {
            retryButton.isHidden = true
        }
        needsDisplay = true
    }

    private func configureRetryButton() {
        retryButton.bezelStyle = .rounded
        retryButton.font = ClassicTypography.geneva(ofSize: HUDTheme.labelSize)
        retryButton.target = self
        retryButton.action = #selector(handleRetry)
        retryButton.keyEquivalent = "\r"
        retryButton.isHidden = true
        addSubview(retryButton)
    }

    @objc private func handleRetry() {
        onRetry?()
    }

    private func startAnimation() {
        guard animTimer == nil else { return }
        animTimer = Timer.scheduledTimer(withTimeInterval: 1.0 / 15.0, repeats: true) { [weak self] _ in
            guard let self else { return }
            self.animPhase += 1.0 / 15.0
            self.needsDisplay = true
        }
    }

    private func stopAnimation() {
        animTimer?.invalidate()
        animTimer = nil
    }

    // MARK: - Drawing

    override func draw(_ dirtyRect: NSRect) {
        let w = bounds.width
        let h = bounds.height

        NSColor(calibratedWhite: 0.03, alpha: 1).setFill()
        NSBezierPath(rect: bounds).fill()

        // Subtle peel scanlines — matches HUDView.drawLoadingScreen.
        HUDTheme.peel.withAlphaComponent(0.05).setFill()
        var scanY: CGFloat = 0
        while scanY < h {
            NSBezierPath(rect: NSRect(x: 0, y: scanY, width: w, height: 1.2)).fill()
            scanY += 3.5
        }

        let header = "BANANA BLASTER"
        let headerAttrs = statusAttrs(color: HUDTheme.peelText)
        drawCentered(header, y: h * 0.69, attrs: headerAttrs)

        let subtitle = "FIRST-TIME 3D MODEL PACK"
        let subAttrs = labelAttrs(color: HUDTheme.peelTextDim)
        drawCentered(subtitle, y: h * 0.69 - 24, attrs: subAttrs)

        let barW = min(380, w * 0.60)
        let barH: CGFloat = 14
        let barX = (w - barW) * 0.5
        let barY = h * 0.45

        drawProgressBar(x: barX, y: barY, width: barW, height: barH)

        switch state {
        case .idle:
            drawCentered("CONNECTING…", y: barY - 30, attrs: labelAttrs(color: HUDTheme.peelText))
        case .downloading(let fraction, let received, let expected):
            if let fraction {
                let pct = String(format: "%d%%", Int((fraction * 100).rounded()))
                drawCentered(pct, y: barY + barH + 8, attrs: labelAttrs(color: HUDTheme.peelTextDim))
            }
            let status: String
            if expected > 0 {
                status = String(
                    format: "DOWNLOADING MODELS  %.1f / %.1f MB",
                    Double(received) / 1_000_000.0,
                    Double(expected) / 1_000_000.0
                )
            } else if received > 0 {
                status = String(format: "DOWNLOADING MODELS  %.1f MB", Double(received) / 1_000_000.0)
            } else {
                status = "CONNECTING TO RELEASE SERVER…"
            }
            drawCentered(status, y: barY - 30, attrs: labelAttrs(color: HUDTheme.peelText))
        case .extracting:
            drawCentered("100%", y: barY + barH + 8, attrs: labelAttrs(color: HUDTheme.peelTextDim))
            drawCentered("UNPACKING 3D MODELS…", y: barY - 30, attrs: labelAttrs(color: HUDTheme.peelText))
        case .ready:
            drawCentered("100%", y: barY + barH + 8, attrs: labelAttrs(color: HUDTheme.peelTextDim))
            drawCentered("MODELS READY", y: barY - 30, attrs: labelAttrs(color: HUDTheme.peelText))
        case .failed(let message):
            let warn = NSColor(calibratedRed: 1.0, green: 0.36, blue: 0.25, alpha: 1)
            drawCentered("DOWNLOAD FAILED", y: barY + barH + 8, attrs: labelAttrs(color: warn))
            drawWrappedCentered(
                message,
                y: barY - 56,
                maxWidth: min(460, w * 0.74),
                attrs: labelAttrs(color: HUDTheme.labelWhite)
            )
        }

        if case .failed = state {
            // Retry button sits in the lower-middle zone.
        } else {
            drawRadarSweep(cx: w * 0.5, cy: h * 0.22, radius: 26)
            drawCentered(
                "ONE-TIME DOWNLOAD · CACHED LOCALLY FOR FUTURE PLAYS",
                y: h * 0.10,
                attrs: labelAttrs(color: HUDTheme.peelTextDim)
            )
        }
    }

    private func drawProgressBar(x: CGFloat, y: CGFloat, width: CGFloat, height: CGFloat) {
        HUDTheme.metal.setFill()
        NSBezierPath(rect: NSRect(x: x - 3, y: y - 3, width: width + 6, height: height + 6)).fill()
        NSColor(calibratedWhite: 0.32, alpha: 0.85).setStroke()
        let edge = NSBezierPath(rect: NSRect(x: x - 3, y: y - 3, width: width + 6, height: height + 6))
        edge.lineWidth = 1
        edge.stroke()

        NSColor(calibratedWhite: 0.05, alpha: 1).setFill()
        NSBezierPath(rect: NSRect(x: x, y: y, width: width, height: height)).fill()

        switch state {
        case .downloading(let fraction, _, _):
            if let fraction {
                let fillW = max(0, min(width, width * CGFloat(fraction)))
                if fillW > 0 {
                    HUDTheme.peel.setFill()
                    NSBezierPath(rect: NSRect(x: x, y: y, width: fillW, height: height)).fill()
                    HUDTheme.peelDim.setFill()
                    NSBezierPath(rect: NSRect(x: x, y: y, width: fillW, height: 3)).fill()
                }
            } else {
                drawIndeterminateBar(x: x, y: y, width: width, height: height)
            }
        case .idle:
            drawIndeterminateBar(x: x, y: y, width: width, height: height)
        case .extracting:
            drawIndeterminateBar(x: x, y: y, width: width, height: height)
        case .ready:
            HUDTheme.peel.setFill()
            NSBezierPath(rect: NSRect(x: x, y: y, width: width, height: height)).fill()
            HUDTheme.peelDim.setFill()
            NSBezierPath(rect: NSRect(x: x, y: y, width: width, height: 3)).fill()
        case .failed:
            let warn = NSColor(calibratedRed: 0.85, green: 0.25, blue: 0.18, alpha: 0.8)
            warn.setFill()
            NSBezierPath(rect: NSRect(x: x, y: y, width: width, height: height)).fill()
        }
    }

    private func drawIndeterminateBar(x: CGFloat, y: CGFloat, width: CGFloat, height: CGFloat) {
        let segW = width * 0.28
        let t = (sin(animPhase * 2.6) + 1) * 0.5
        let segX = x + (width - segW) * t
        HUDTheme.peel.setFill()
        NSBezierPath(rect: NSRect(x: segX, y: y, width: segW, height: height)).fill()
        HUDTheme.peelDim.setFill()
        NSBezierPath(rect: NSRect(x: segX, y: y, width: segW, height: 3)).fill()
    }

    private func drawRadarSweep(cx: CGFloat, cy: CGFloat, radius r: CGFloat) {
        HUDTheme.metal.setFill()
        NSBezierPath(ovalIn: NSRect(x: cx - r - 2, y: cy - r - 2, width: (r + 2) * 2, height: (r + 2) * 2)).fill()
        HUDTheme.glass.setFill()
        NSBezierPath(ovalIn: NSRect(x: cx - r, y: cy - r, width: r * 2, height: r * 2)).fill()
        HUDTheme.peel.withAlphaComponent(0.35).setStroke()
        let ring = NSBezierPath(ovalIn: NSRect(x: cx - r, y: cy - r, width: r * 2, height: r * 2))
        ring.lineWidth = 1
        ring.stroke()

        let sweep = animPhase * 2.4
        let path = NSBezierPath()
        path.move(to: NSPoint(x: cx, y: cy))
        path.line(to: NSPoint(x: cx + cos(sweep) * r, y: cy + sin(sweep) * r))
        HUDTheme.peelStroke.setStroke()
        path.lineWidth = 2
        path.stroke()
    }

    private func statusAttrs(color: NSColor) -> [NSAttributedString.Key: Any] {
        [
            .font: ClassicTypography.genevaExact(ofSize: HUDTheme.statusPromptSize),
            .foregroundColor: color,
            .shadow: HUDTheme.glowShadow(),
        ]
    }

    private func labelAttrs(color: NSColor) -> [NSAttributedString.Key: Any] {
        [
            .font: ClassicTypography.geneva(ofSize: HUDTheme.labelSize),
            .foregroundColor: color,
            .shadow: HUDTheme.glowShadow(),
        ]
    }

    private func drawCentered(_ text: String, y: CGFloat, attrs: [NSAttributedString.Key: Any]) {
        let size = (text as NSString).size(withAttributes: attrs)
        (text as NSString).draw(
            at: NSPoint(x: (bounds.width - size.width) * 0.5, y: y),
            withAttributes: attrs
        )
    }

    private func drawWrappedCentered(
        _ text: String,
        y: CGFloat,
        maxWidth: CGFloat,
        attrs: [NSAttributedString.Key: Any]
    ) {
        let style = NSMutableParagraphStyle()
        style.alignment = .center
        style.lineBreakMode = .byWordWrapping
        var full = attrs
        full[.paragraphStyle] = style
        let rect = NSRect(x: (bounds.width - maxWidth) * 0.5, y: y, width: maxWidth, height: 48)
        (text as NSString).draw(in: rect, withAttributes: full)
    }
}
