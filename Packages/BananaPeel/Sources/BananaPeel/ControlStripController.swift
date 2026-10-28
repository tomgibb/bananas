import AppKit
import AppPlugins
import Foundation

/// Owns the borderless floating Control Strip panel — always pinned to the left edge.
/// Shows nothing unless `strip.png` is present.
final class ControlStripController {
    private static let collapsedKey = "collapsed"

    private let defaults: PluginDefaults
    private let onShowFriends: () -> Void
    private let launchesProvider: () -> [PluginLaunch]
    private let onExpandToPalette: () -> Void

    private var panel: NSPanel?
    private let stripView = ControlStripView()
    private var screenObserver: NSObjectProtocol?
    private var launchesByID: [String: PluginLaunch] = [:]
    private var calibrator: ControlStripCalibratorController?

    /// True when a faceplate PNG is bundled and the strip can appear.
    var canShow: Bool { ControlStripArt.hasStripPlate }

    /// True when the strip panel is on screen.
    var isVisible: Bool { panel?.isVisible == true }

    init(
        defaults: PluginDefaults,
        onShowFriends: @escaping () -> Void,
        launchesProvider: @escaping () -> [PluginLaunch],
        onExpandToPalette: @escaping () -> Void
    ) {
        self.defaults = defaults
        self.onShowFriends = onShowFriends
        self.launchesProvider = launchesProvider
        self.onExpandToPalette = onExpandToPalette

        stripView.onActivateButton = { [weak self] id in
            self?.activate(id)
        }

        stripView.isCollapsed = defaults.bool(forKey: Self.collapsedKey)
        stripView.reloadArt()

        screenObserver = NotificationCenter.default.addObserver(
            forName: NSApplication.didChangeScreenParametersNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            self?.pinToLeft()
        }
    }

    deinit {
        if let screenObserver {
            NotificationCenter.default.removeObserver(screenObserver)
        }
    }

    @discardableResult
    func orderFront() -> Bool {
        guard canShow else {
            NSLog("[BananaPeel] No strip.png in Resources — nothing to show.")
            return false
        }
        reloadButtons()
        ensurePanel()
        pinToLeft()
        panel?.orderFront(nil)
        return true
    }

    func orderOut() {
        calibrator?.close()
        calibrator = nil
        panel?.orderOut(nil)
    }

    func openCalibrator() {
        guard let plate = ControlStripArt.stripPlate(),
              let designSize = ControlStripArt.stripPixelSize
        else {
            NSLog("[BananaPeel] Drop strip.png into Resources before calibrating.")
            return
        }
        if calibrator != nil {
            calibrator?.present()
            return
        }
        let controller = ControlStripCalibratorController(
            plate: plate,
            designSize: designSize
        ) { [weak self] in
            self?.calibrator = nil
        }
        calibrator = controller
        controller.present()
    }

    private func ensurePanel() {
        if panel != nil { return }
        guard let size = stripView.preferredSize else { return }

        let panel = NSPanel(
            contentRect: NSRect(origin: .zero, size: size),
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = false
        panel.level = .floating
        panel.hidesOnDeactivate = true
        panel.isReleasedWhenClosed = false
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        panel.contentView = stripView
        self.panel = panel
    }

    private func reloadButtons() {
        let launches = launchesProvider()
        launchesByID = Dictionary(uniqueKeysWithValues: launches.map { ($0.id, $0) })
        var titles: [String: String] = ["friends": "BananaChat"]
        for launch in launches {
            titles[launch.id] = launch.title
        }
        stripView.buttonTitles = titles
        stripView.reloadArt()
        resizeToFit()
    }

    private func activate(_ id: ControlStripHotspotID) {
        switch id {
        case .friends:
            onShowFriends()
        case .handle:
            if stripView.isCollapsed {
                toggleCollapsed()
            } else if NSEvent.modifierFlags.contains(.option) {
                toggleCollapsed()
            } else {
                onExpandToPalette()
            }
        default:
            launchesByID[id.rawValue]?.action()
        }
    }

    private func toggleCollapsed() {
        stripView.isCollapsed.toggle()
        defaults.set(stripView.isCollapsed, forKey: Self.collapsedKey)
        resizeToFit()
        pinToLeft()
    }

    private func resizeToFit() {
        guard let panel, let size = stripView.preferredSize else { return }
        var frame = panel.frame
        frame.size = size
        panel.setFrame(frame, display: true)
        stripView.frame = NSRect(origin: .zero, size: size)
        stripView.needsDisplay = true
    }

    private func pinToLeft() {
        guard let panel, let size = stripView.preferredSize else { return }
        guard let screen = NSScreen.main ?? NSScreen.screens.first else { return }
        let visible = screen.visibleFrame
        var frame = panel.frame
        frame.size = size
        frame.origin.x = visible.minX
        frame.origin.y = visible.minY
        panel.setFrame(frame, display: true)
        stripView.frame = NSRect(origin: .zero, size: frame.size)
    }
}
