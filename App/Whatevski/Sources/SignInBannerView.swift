import AppKit
import ChatCore
import ClassicUI

/// Hosted sign-in art in a Platinum well. Draws a yellow splash if nothing is cached yet.
final class SignInBannerView: NSView {
    static let maxWidth: CGFloat = 300

    var look: Appearance {
        didSet { needsDisplay = true }
    }

    private let imageView = NSImageView()

    init(look: Appearance) {
        self.look = look
        super.init(frame: .zero)
        translatesAutoresizingMaskIntoConstraints = false
        wantsLayer = true
        imageView.imageScaling = .scaleProportionallyUpOrDown
        imageView.imageAlignment = .alignCenter
        imageView.animates = true
        imageView.translatesAutoresizingMaskIntoConstraints = false
        addSubview(imageView)
        let inset = ClassicMetrics.standard.wellInset
        NSLayoutConstraint.activate([
            imageView.leadingAnchor.constraint(equalTo: leadingAnchor, constant: inset),
            imageView.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -inset),
            imageView.topAnchor.constraint(equalTo: topAnchor, constant: inset),
            imageView.bottomAnchor.constraint(equalTo: bottomAnchor, constant: -inset),
            widthAnchor.constraint(lessThanOrEqualToConstant: Self.maxWidth),
            heightAnchor.constraint(equalTo: widthAnchor, multiplier: 3.0 / 4.0),
        ])
        show(SignInArtStore.image)
        NotificationCenter.default.addObserver(
            self,
            selector: #selector(artDidChange),
            name: SignInArtStore.didChange,
            object: nil
        )
        SignInArtStore.refresh()
    }

    /// Banner centered in its row, filling available width up to `maxWidth`.
    static func contained(look: Appearance) -> NSView {
        let banner = SignInBannerView(look: look)
        let host = NSView()
        host.translatesAutoresizingMaskIntoConstraints = false
        host.addSubview(banner)

        let fill = banner.widthAnchor.constraint(equalTo: host.widthAnchor)
        fill.priority = .defaultHigh

        NSLayoutConstraint.activate([
            banner.centerXAnchor.constraint(equalTo: host.centerXAnchor),
            banner.topAnchor.constraint(equalTo: host.topAnchor),
            banner.bottomAnchor.constraint(equalTo: host.bottomAnchor),
            banner.leadingAnchor.constraint(greaterThanOrEqualTo: host.leadingAnchor),
            banner.trailingAnchor.constraint(lessThanOrEqualTo: host.trailingAnchor),
            fill,
        ])
        return host
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    deinit {
        NotificationCenter.default.removeObserver(self)
    }

    override var isFlipped: Bool { true }

    @objc private func artDidChange() {
        show(SignInArtStore.image)
    }

    private func show(_ image: NSImage?) {
        imageView.image = image
        imageView.isHidden = image == nil
        needsDisplay = true
    }

    override func draw(_ dirtyRect: NSRect) {
        if look == .classic {
            ClassicBezel.drawInsetWell(
                in: bounds,
                enabled: true,
                flipped: isFlipped,
                colors: ClassicColors.standard
            )
        } else {
            NSColor.separatorColor.setStroke()
            let frame = bounds.insetBy(dx: 0.5, dy: 0.5)
            NSBezierPath(roundedRect: frame, xRadius: 6, yRadius: 6).stroke()
        }
        if imageView.image == nil {
            drawFallback(in: bounds.insetBy(dx: ClassicMetrics.standard.wellInset, dy: ClassicMetrics.standard.wellInset))
        }
    }

    private func drawFallback(in rect: NSRect) {
        let yellow = NSColor(calibratedRed: 1, green: 0.82, blue: 0, alpha: 1)
        yellow.setFill()
        rect.fill()
        NSColor.black.setStroke()
        let border = NSBezierPath(rect: rect.insetBy(dx: 0.5, dy: 0.5))
        border.lineWidth = 2
        border.stroke()

        let inner = rect.insetBy(dx: 14, dy: 10)
        drawBuddy(at: NSPoint(x: inner.minX + 22, y: inner.midY))
        let title = "BANANA"
        let font = look == .classic
            ? ClassicTypography.charcoal(ofSize: 28)
            : NSFont.systemFont(ofSize: 28, weight: .heavy)
        let attrs: [NSAttributedString.Key: Any] = [
            .font: font,
            .foregroundColor: NSColor.black,
        ]
        let size = title.size(withAttributes: attrs)
        title.draw(
            at: NSPoint(x: inner.minX + 56, y: inner.midY - size.height / 2),
            withAttributes: attrs
        )
    }

    private func drawBuddy(at center: NSPoint) {
        NSColor.black.setFill()
        NSBezierPath(ovalIn: NSRect(x: center.x - 14, y: center.y - 22, width: 28, height: 28)).fill()
        NSColor(calibratedRed: 1, green: 0.8, blue: 0, alpha: 1).setFill()
        NSBezierPath(ovalIn: NSRect(x: center.x - 11, y: center.y - 19, width: 22, height: 22)).fill()
        NSColor.black.setFill()
        NSBezierPath(ovalIn: NSRect(x: center.x - 6, y: center.y - 12, width: 5, height: 5)).fill()
        NSBezierPath(ovalIn: NSRect(x: center.x + 2, y: center.y - 12, width: 5, height: 5)).fill()
        NSBezierPath(rect: NSRect(x: center.x - 5, y: center.y - 4, width: 10, height: 2)).fill()
        NSBezierPath(rect: NSRect(x: center.x - 3, y: center.y + 8, width: 4, height: 12)).fill()
        NSBezierPath(rect: NSRect(x: center.x + 3, y: center.y + 8, width: 4, height: 12)).fill()
    }
}
