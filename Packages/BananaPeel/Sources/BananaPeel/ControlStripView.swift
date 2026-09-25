import AppKit

/// Draws `strip.png` at exact pixel size and maps calibrated hotspots.
/// Renders nothing unless a plate PNG is loaded.
final class ControlStripView: NSView {
    var isCollapsed = false {
        didSet { needsDisplay = true }
    }

    /// pluginID / "friends" → action title (for tooltips).
    var buttonTitles: [String: String] = [:]

    var onToggleCollapse: (() -> Void)?
    var onActivateButton: ((ControlStripHotspotID) -> Void)?
    var onOpenCalibrator: (() -> Void)?

    private var pressedID: ControlStripHotspotID?
    private var keyMonitor: Any?

    private var stripPlate: NSImage?
    private var collapsedPlate: NSImage?

    var preferredSize: NSSize? {
        guard let pixels = ControlStripArt.stripPixelSize, pixels.width > 0 else { return nil }
        let full = ControlStripArt.displaySize(forPixelSize: pixels)
        guard isCollapsed else { return full }
        let close = ControlStripLayout.hotspot(.handle).rect
        guard close.width > 0 else { return full }
        let scale = ControlStripArt.displayWidth / pixels.width
        return NSSize(width: (close.width * scale).rounded(), height: full.height)
    }

    var hasPlate: Bool { ControlStripArt.hasStripPlate }

    override var isFlipped: Bool { true }
    override var acceptsFirstResponder: Bool { true }

    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    func reloadArt() {
        stripPlate = ControlStripArt.stripPlate()
        collapsedPlate = ControlStripArt.collapsedPlate()
        needsDisplay = true
    }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        window?.acceptsMouseMovedEvents = true
        installKeyMonitorIfNeeded()
        reloadArt()
    }

    override func removeFromSuperview() {
        removeKeyMonitor()
        super.removeFromSuperview()
    }

    deinit {
        removeKeyMonitor()
    }

    override func draw(_ dirtyRect: NSRect) {
        // No plate → draw nothing (fully transparent).
        guard let plate = stripPlate else { return }

        if isCollapsed {
            drawCloseToggle(plate)
        } else {
            plate.draw(
                in: bounds.integral,
                from: .zero,
                operation: .sourceOver,
                fraction: 1,
                respectFlipped: true,
                hints: [.interpolation: NSNumber(value: NSImageInterpolation.none.rawValue)]
            )
        }

        if let pressedID, let rect = hotspotRect(pressedID) {
            NSColor.black.withAlphaComponent(0.2).setFill()
            rect.fill()
        }
    }

    /// Crop `strip.png` so only the close hotspot remains, same scale as the open strip.
    private func drawCloseToggle(_ plate: NSImage) {
        let close = ControlStripLayout.hotspot(.handle).rect
        let design = ControlStripArt.designSize
        guard close.width > 0, design.width > 0 else { return }
        let sx = bounds.width / close.width
        let dest = CGRect(
            x: -close.minX * sx,
            y: 0,
            width: design.width * sx,
            height: bounds.height
        )
        plate.draw(
            in: dest,
            from: .zero,
            operation: .sourceOver,
            fraction: 1,
            respectFlipped: true,
            hints: [.interpolation: NSNumber(value: NSImageInterpolation.none.rawValue)]
        )
    }

    private func hotspotRect(_ id: ControlStripHotspotID) -> CGRect? {
        guard let spot = ControlStripLayout.hotspots[id] else { return nil }
        if isCollapsed {
            guard id == .handle else { return nil }
            return bounds
        }
        guard spot.rect.width > 0, spot.rect.height > 0 else { return nil }
        return viewRect(fromDesign: spot.rect)
    }

    private func viewRect(fromDesign rect: CGRect) -> CGRect {
        let design = ControlStripArt.designSize
        guard design.width > 0, design.height > 0, bounds.width > 0 else { return rect }
        let sx = bounds.width / design.width
        let sy = bounds.height / design.height
        return CGRect(
            x: rect.minX * sx,
            y: rect.minY * sy,
            width: rect.width * sx,
            height: rect.height * sy
        )
    }

    private func hotspot(at point: CGPoint) -> ControlStripHotspotID? {
        if isCollapsed {
            return bounds.contains(point) ? .handle : nil
        }
        var best: (ControlStripHotspotID, CGFloat)?
        for id in ControlStripLayout.orderedIDs {
            guard let spot = ControlStripLayout.hotspots[id],
                  spot.rect.width > 0, spot.rect.height > 0
            else { continue }
            let frame = viewRect(fromDesign: spot.rect)
            guard frame.contains(point) else { continue }
            let area = spot.rect.width * spot.rect.height
            if best == nil || area < best!.1 {
                best = (id, area)
            }
        }
        return best?.0
    }

    override func mouseDown(with event: NSEvent) {
        let point = convert(event.locationInWindow, from: nil)
        guard let id = hotspot(at: point) else { return }
        pressedID = id
        needsDisplay = true
    }

    override func mouseUp(with event: NSEvent) {
        defer {
            pressedID = nil
            needsDisplay = true
        }
        let point = convert(event.locationInWindow, from: nil)
        guard let id = pressedID, hotspot(at: point) == id else { return }
        onActivateButton?(id)
    }

    override func mouseMoved(with event: NSEvent) {
        let point = convert(event.locationInWindow, from: nil)
        if let id = hotspot(at: point) {
            if id == .handle {
                toolTip = isCollapsed ? "Open BananaPeel" : "Close BananaPeel"
            } else {
                toolTip = buttonTitles[id.rawValue] ?? id.displayName
            }
        } else {
            toolTip = nil
        }
    }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        trackingAreas.forEach(removeTrackingArea)
        addTrackingArea(
            NSTrackingArea(
                rect: bounds,
                options: [.mouseEnteredAndExited, .mouseMoved, .activeAlways, .inVisibleRect],
                owner: self,
                userInfo: nil
            )
        )
    }

    private func installKeyMonitorIfNeeded() {
        guard keyMonitor == nil else { return }
        keyMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
            guard let self, self.window?.isVisible == true else { return event }
            let chars = event.charactersIgnoringModifiers ?? ""
            if chars == "`" || chars == "~" {
                self.onOpenCalibrator?()
                return nil
            }
            return event
        }
    }

    private func removeKeyMonitor() {
        if let keyMonitor {
            NSEvent.removeMonitor(keyMonitor)
            self.keyMonitor = nil
        }
    }
}
