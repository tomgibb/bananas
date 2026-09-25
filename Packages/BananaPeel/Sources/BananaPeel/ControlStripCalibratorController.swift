import AppKit

/// Borderless panels cannot become key unless asked. Calibration keys need a key window.
private final class ControlStripCalibratorPanel: NSPanel {
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { true }
}

/// Full-screen chrome for BananaPeel hotspot calibration.
final class ControlStripCalibratorController {
    private let panel: NSPanel
    private let view: ControlStripCalibratorView

    init(plate: NSImage, designSize: CGSize, onClose: @escaping () -> Void) {
        let view = ControlStripCalibratorView(plate: plate, designSize: designSize)
        self.view = view

        let screen = NSScreen.main ?? NSScreen.screens.first
        let frame = screen?.frame ?? NSRect(x: 0, y: 0, width: 1280, height: 800)

        let panel = ControlStripCalibratorPanel(
            contentRect: frame,
            styleMask: [.borderless],
            backing: .buffered,
            defer: false
        )
        panel.isOpaque = true
        panel.backgroundColor = .black
        panel.hasShadow = false
        panel.level = .modalPanel
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        panel.isReleasedWhenClosed = false
        panel.hidesOnDeactivate = false
        panel.becomesKeyOnlyIfNeeded = false
        panel.contentView = view
        panel.setFrame(frame, display: true)
        self.panel = panel

        view.onClose = { [weak self] in
            self?.close()
            onClose()
        }
    }

    func present() {
        panel.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
        panel.makeFirstResponder(view)
        // First-responder often fails until the window is actually on screen.
        DispatchQueue.main.async { [weak self] in
            guard let self else { return }
            self.panel.makeFirstResponder(self.view)
        }
    }

    func close() {
        panel.orderOut(nil)
    }
}
