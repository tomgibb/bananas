import AppKit
import AppPlugins
import ChatCore
import ClassicUI

/// BananaTime body: analog/digital face above timezone popup + latched digital button.
public final class BananaTimeController: NSViewController, PluginContentControlling {
    private static let timeZoneKey = "timeZone"
    private static let digitalModeKey = "digitalMode"
    private static let ledColorKey = "ledColor"

    private var appearance: Appearance
    private let defaults: PluginDefaults

    private var selectedZone: BananaTimeZone
    private var selectedColor: BananaTimeColor
    private var digitalMode: Bool

    private var timezoneControl: NSControl?
    private var modeButton: NSButton?
    private var faceView: BananaTimeFaceView?
    private var titleTimer: Timer?
    private var resizeObserver: NSObjectProtocol?

    /// Fired when the square body side changes (grow-box / window resize).
    public var onBodySideChanged: ((CGFloat) -> Void)?

    private let timeFormatter: DateFormatter = {
        let f = DateFormatter()
        f.dateFormat = "h:mm a"
        return f
    }()

    public init(appearance: Appearance, defaults: PluginDefaults) {
        self.appearance = appearance
        self.defaults = defaults
        let zoneID = defaults.string(forKey: Self.timeZoneKey)
        self.selectedZone = BananaTimeZones.zone(forIdentifier: zoneID)
        self.selectedColor = BananaTimeColors.color(forID: defaults.string(forKey: Self.ledColorKey))
        self.digitalMode = defaults.bool(forKey: Self.digitalModeKey)
        super.init(nibName: nil, bundle: nil)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    deinit {
        if let resizeObserver {
            NotificationCenter.default.removeObserver(resizeObserver)
        }
    }

    public override func loadView() {
        view = NSView(frame: NSRect(x: 0, y: 0, width: 577, height: 577))
        view.wantsLayer = false
    }

    public override func viewDidLoad() {
        super.viewDidLoad()
        rebuild()
    }

    public override func viewDidAppear() {
        super.viewDidAppear()
        startObservingWindowResize()
        reportBodySide()
    }

    public override func viewWillAppear() {
        super.viewWillAppear()
        startTitleTimer()
        updateModeButtonTitle()
    }

    public override func viewWillDisappear() {
        super.viewWillDisappear()
        titleTimer?.invalidate()
        titleTimer = nil
        reportBodySide()
    }

    public func applyAppearance(_ appearance: Appearance) {
        self.appearance = appearance
        rebuild()
    }

    private func rebuild() {
        view.subviews.forEach { $0.removeFromSuperview() }
        timezoneControl = nil
        modeButton = nil
        faceView = nil

        let classic = appearance == .classic
        if classic {
            ClassicLayout.paintWindowBackground(view)
        } else {
            view.wantsLayer = true
            view.layer?.backgroundColor = NSColor.windowBackgroundColor.cgColor
        }

        let inset: CGFloat = classic ? 8 : 10
        let barHeight: CGFloat = classic ? 22 : 24
        let gap: CGFloat = 6
        // Space reserved under the dial/digits for the bottom control bar.
        let bottomChrome = inset + barHeight + gap

        let popup = makeTimezoneControl(classic: classic)
        timezoneControl = popup

        let button = makeModeButton(classic: classic)
        modeButton = button

        let face = BananaTimeFaceView(frame: .zero)
        face.translatesAutoresizingMaskIntoConstraints = false
        face.digitalMode = digitalMode
        face.timeZone = selectedZone.timeZone
        face.ledColor = selectedColor.color
        face.bottomChromeHeight = bottomChrome
        face.onRequestColorMenu = { [weak self] point in
            self?.presentColorMenu(at: point)
        }
        faceView = face
        view.addSubview(face)
        view.addSubview(popup)
        view.addSubview(button)

        NSLayoutConstraint.activate([
            face.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            face.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            face.topAnchor.constraint(equalTo: view.topAnchor),
            face.bottomAnchor.constraint(equalTo: view.bottomAnchor),

            popup.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: inset),
            popup.bottomAnchor.constraint(equalTo: view.bottomAnchor, constant: -inset),
            popup.heightAnchor.constraint(equalToConstant: barHeight),
            popup.widthAnchor.constraint(greaterThanOrEqualToConstant: classic ? 72 : 90),
            popup.widthAnchor.constraint(lessThanOrEqualToConstant: classic ? 110 : 130),

            button.leadingAnchor.constraint(equalTo: popup.trailingAnchor, constant: gap),
            button.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -inset),
            button.bottomAnchor.constraint(equalTo: view.bottomAnchor, constant: -inset),
            button.heightAnchor.constraint(equalToConstant: barHeight),
        ])

        updateModeButtonTitle()
        updateTimezoneDim()
        startTitleTimer()
    }

    private func makeTimezoneControl(classic: Bool) -> NSControl {
        if classic {
            let popup = ClassicPopupButton()
            popup.isCompact = true
            popup.compactFontSize = 12
            popup.compactTracking = 0.25
            popup.compactFaceHeight = 22
            popup.compactMenuRowHeight = 24
            popup.items = BananaTimeZones.all.map {
                ClassicPopupItem(title: $0.title, tag: $0.tag)
            }
            popup.selectedTag = selectedZone.tag
            popup.target = self
            popup.action = #selector(classicTimezoneChanged(_:))
            return popup
        }

        let native = NSPopUpButton(frame: .zero, pullsDown: false)
        native.translatesAutoresizingMaskIntoConstraints = false
        native.controlSize = .small
        native.font = .systemFont(ofSize: 11)
        for zone in BananaTimeZones.all {
            native.addItem(withTitle: zone.title)
            native.lastItem?.tag = zone.tag
        }
        native.selectItem(withTag: selectedZone.tag)
        native.target = self
        native.action = #selector(nativeTimezoneChanged(_:))
        return native
    }

    private func makeModeButton(classic: Bool) -> NSButton {
        if classic {
            let button = ClassicButton(title: "12:00 PM")
            button.setButtonType(.pushOnPushOff)
            button.showsToggleState = true
            button.state = digitalMode ? .on : .off
            button.setContentHuggingPriority(.defaultLow, for: .horizontal)
            button.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
            button.target = self
            button.action = #selector(modeButtonClicked(_:))
            return button
        }

        let button = NSButton(title: "12:00 PM", target: self, action: #selector(modeButtonClicked(_:)))
        button.translatesAutoresizingMaskIntoConstraints = false
        button.setButtonType(.pushOnPushOff)
        button.bezelStyle = .rounded
        button.controlSize = .small
        button.state = digitalMode ? .on : .off
        button.setContentHuggingPriority(.defaultLow, for: .horizontal)
        return button
    }

    private func startTitleTimer() {
        titleTimer?.invalidate()
        titleTimer = Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { [weak self] _ in
            self?.updateModeButtonTitle()
        }
        if let titleTimer {
            RunLoop.main.add(titleTimer, forMode: .common)
        }
        updateModeButtonTitle()
    }

    private func updateModeButtonTitle() {
        timeFormatter.timeZone = selectedZone.timeZone
        modeButton?.title = timeFormatter.string(from: Date())
    }

    private func applyZone(_ zone: BananaTimeZone) {
        selectedZone = zone
        defaults.set(zone.identifier.isEmpty ? nil : zone.identifier, forKey: Self.timeZoneKey)
        faceView?.timeZone = zone.timeZone
        updateModeButtonTitle()
    }

    private func applyDigitalMode(_ digital: Bool) {
        digitalMode = digital
        defaults.set(digital, forKey: Self.digitalModeKey)
        faceView?.digitalMode = digital
        modeButton?.state = digital ? .on : .off
        updateTimezoneDim()
    }

    private func applyColor(_ color: BananaTimeColor) {
        selectedColor = color
        defaults.set(color.id, forKey: Self.ledColorKey)
        faceView?.ledColor = color.color
    }

    private func updateTimezoneDim() {
        timezoneControl?.alphaValue = digitalMode
            ? BananaTimeTypeTuning.dimmedControlAlpha
            : 1
    }

    private func presentColorMenu(at screenPoint: NSPoint) {
        let items = BananaTimeColors.all.map { color in
            ClassicPopupItem(title: color.title, tag: color.tag, icon: .swatch(color.color))
        }
        ClassicPopupMenu.present(
            items: items,
            selectedTag: selectedColor.tag,
            at: screenPoint,
            isCompact: true,
            font: ClassicTypography.charcoal(ofSize: 12),
            tracking: 0.25,
            rowHeight: 24,
            minWidth: 140,
            onPick: { [weak self] tag in
                self?.applyColor(BananaTimeColors.color(forTag: tag))
            }
        )
    }

    @objc private func classicTimezoneChanged(_ sender: ClassicPopupButton) {
        applyZone(BananaTimeZones.zone(forTag: sender.selectedTag))
    }

    @objc private func nativeTimezoneChanged(_ sender: NSPopUpButton) {
        let tag = sender.selectedItem?.tag ?? 0
        applyZone(BananaTimeZones.zone(forTag: tag))
    }

    @objc private func modeButtonClicked(_ sender: NSButton) {
        applyDigitalMode(sender.state == .on)
    }

    private func startObservingWindowResize() {
        if let resizeObserver {
            NotificationCenter.default.removeObserver(resizeObserver)
            self.resizeObserver = nil
        }
        guard let window = view.window else { return }
        resizeObserver = NotificationCenter.default.addObserver(
            forName: NSWindow.didResizeNotification,
            object: window,
            queue: .main
        ) { [weak self] _ in
            self?.reportBodySide()
        }
    }

    private func reportBodySide() {
        let side = min(view.bounds.width, view.bounds.height)
        guard side > 1 else { return }
        onBodySideChanged?(side)
    }
}
