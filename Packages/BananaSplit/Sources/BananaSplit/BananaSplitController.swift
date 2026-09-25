import AppKit
import AppPlugins
import ChatCore
import ClassicUI
import Metal
import MetalKit

public final class BananaSplitController: NSViewController, PluginContentControlling {
    private static let effectKey = "effect"
    private static let syncKey = "syncToMusic"
    private static let pixelatedKey = "pixelated"

    private var appearance: Appearance
    private let defaults: PluginDefaults

    private var effect: VisualizerEffect
    private var paletteIndex: Int
    private var syncToMusic: Bool
    private var pixelated: Bool

    private let stage = NSView()
    private var metalView: VisualizerView?
    private var renderer: BananaSplitRenderer?
    private var chrome: NSView?
    private var effectControl: NSControl?
    private var syncControl: NSButton?
    private var pixelControl: NSButton?

    private var hideTimer: Timer?
    private var providerTimer: Timer?
    private var eventMonitor: Any?
    private var fullscreenWindow: NSWindow?
    private var isFullscreen = false
    private var chromeVisible = true

    public init(appearance: Appearance, defaults: PluginDefaults) {
        self.appearance = appearance
        self.defaults = defaults
        self.effect = VisualizerEffect.from(id: defaults.string(forKey: Self.effectKey))
        self.syncToMusic = defaults.bool(forKey: Self.syncKey)
        self.pixelated = defaults.string(forKey: Self.pixelatedKey) != "0"
        let palKey = "palette.\(effect.rawValue)"
        self.paletteIndex = Int(defaults.string(forKey: palKey) ?? "0") ?? 0
        super.init(nibName: nil, bundle: nil)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    deinit {
        tearDown()
    }

    public override func loadView() {
        view = NSView(frame: NSRect(x: 0, y: 0, width: 720, height: 480))
        view.wantsLayer = true
        view.layer?.backgroundColor = NSColor.black.cgColor
    }

    public override func viewDidLoad() {
        super.viewDidLoad()
        buildStage()
        rebuildChrome()
        showChrome()
    }

    public override func viewDidAppear() {
        super.viewDidAppear()
        installKeyMonitor()
        startProviderTimer()
        metalView?.isPaused = false
    }

    public override func viewWillDisappear() {
        super.viewWillDisappear()
        if !isFullscreen {
            exitFullscreen()
            removeKeyMonitor()
            providerTimer?.invalidate()
            providerTimer = nil
            metalView?.isPaused = true
        }
    }

    public func applyAppearance(_ appearance: Appearance) {
        self.appearance = appearance
        rebuildChrome()
        showChrome()
    }

    func tearDown() {
        hideTimer?.invalidate()
        hideTimer = nil
        providerTimer?.invalidate()
        providerTimer = nil
        removeKeyMonitor()
        exitFullscreen()
        metalView?.isPaused = true
        metalView?.delegate = nil
        renderer = nil
    }

    // MARK: - Stage

    private func buildStage() {
        stage.translatesAutoresizingMaskIntoConstraints = false
        stage.wantsLayer = true
        stage.layer?.backgroundColor = NSColor.black.cgColor
        view.addSubview(stage)
        NSLayoutConstraint.activate([
            stage.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            stage.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            stage.topAnchor.constraint(equalTo: view.topAnchor),
            stage.bottomAnchor.constraint(equalTo: view.bottomAnchor),
        ])

        let device = MTLCreateSystemDefaultDevice()
        let metal = VisualizerView(frame: .zero, device: device)
        metal.translatesAutoresizingMaskIntoConstraints = false
        metal.colorPixelFormat = .bgra8Unorm
        metal.clearColor = MTLClearColorMake(0, 0, 0, 1)
        metal.isPaused = false
        metal.enableSetNeedsDisplay = false
        metal.preferredFramesPerSecond = 60
        metal.autoResizeDrawable = true
        metal.onDoubleClick = { [weak self] in self?.cyclePalette() }
        metal.onMouseActivity = { [weak self] in self?.showChrome() }
        stage.addSubview(metal)
        NSLayoutConstraint.activate([
            metal.leadingAnchor.constraint(equalTo: stage.leadingAnchor),
            metal.trailingAnchor.constraint(equalTo: stage.trailingAnchor),
            metal.topAnchor.constraint(equalTo: stage.topAnchor),
            metal.bottomAnchor.constraint(equalTo: stage.bottomAnchor),
        ])
        metalView = metal

        if let device, let renderer = BananaSplitRenderer(device: device) {
            renderer.effect = effect
            renderer.paletteIndex = paletteIndex
            renderer.syncToMusic = syncToMusic
            renderer.pixelated = pixelated
            metal.delegate = renderer
            self.renderer = renderer
        } else {
            let label = NSTextField(labelWithString: "Metal is required for BananaSplit.")
            label.textColor = .white
            label.translatesAutoresizingMaskIntoConstraints = false
            stage.addSubview(label)
            NSLayoutConstraint.activate([
                label.centerXAnchor.constraint(equalTo: stage.centerXAnchor),
                label.centerYAnchor.constraint(equalTo: stage.centerYAnchor),
            ])
        }
    }

    private func rebuildChrome() {
        chrome?.removeFromSuperview()
        let bar = ConfigBarView()
        bar.translatesAutoresizingMaskIntoConstraints = false
        bar.classic = appearance == .classic
        stage.addSubview(bar)
        NSLayoutConstraint.activate([
            bar.leadingAnchor.constraint(equalTo: stage.leadingAnchor),
            bar.trailingAnchor.constraint(equalTo: stage.trailingAnchor),
            bar.bottomAnchor.constraint(equalTo: stage.bottomAnchor),
            bar.heightAnchor.constraint(equalToConstant: 32),
        ])
        chrome = bar

        let classic = appearance == .classic
        let popup = makeEffectControl(classic: classic)
        let classicBox = makeCheckbox(
            title: "Classic",
            on: pixelated,
            classic: classic,
            action: #selector(pixelatedChanged(_:))
        )
        let syncBox = makeCheckbox(
            title: "Sync to music",
            on: syncToMusic,
            classic: classic,
            action: #selector(syncChanged(_:))
        )
        effectControl = popup
        pixelControl = classicBox
        syncControl = syncBox
        bar.addSubview(classicBox)
        bar.addSubview(syncBox)
        bar.addSubview(popup)

        NSLayoutConstraint.activate([
            classicBox.leadingAnchor.constraint(equalTo: bar.leadingAnchor, constant: 8),
            classicBox.centerYAnchor.constraint(equalTo: bar.centerYAnchor),

            syncBox.leadingAnchor.constraint(equalTo: classicBox.trailingAnchor, constant: 10),
            syncBox.centerYAnchor.constraint(equalTo: bar.centerYAnchor),

            popup.trailingAnchor.constraint(equalTo: bar.trailingAnchor, constant: -6),
            popup.centerYAnchor.constraint(equalTo: bar.centerYAnchor),
            popup.leadingAnchor.constraint(greaterThanOrEqualTo: syncBox.trailingAnchor, constant: 8),
            popup.widthAnchor.constraint(lessThanOrEqualToConstant: classic ? 128 : 140),
            popup.widthAnchor.constraint(greaterThanOrEqualToConstant: classic ? 88 : 96),
        ])
        updateSyncEnabled()
        bar.alphaValue = 1
        bar.isHidden = false
        chromeVisible = true
    }

    private func makeEffectControl(classic: Bool) -> NSControl {
        let geneva = ClassicTypography.genevaExact(ofSize: 18)
        if classic {
            let popup = ClassicPopupButton()
            popup.isCompact = true
            popup.compactFaceFont = geneva
            popup.compactFontSize = 18
            popup.compactTracking = 0
            popup.compactFaceHeight = 26
            popup.compactMenuRowHeight = 28
            popup.setContentHuggingPriority(.required, for: .horizontal)
            popup.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
            let available = VisualizerEffect.availableCases
            popup.items = available.enumerated().map { index, item in
                ClassicPopupItem(title: item.title, tag: index)
            }
            popup.selectedTag = available.firstIndex(of: effect) ?? 0
            popup.target = self
            popup.action = #selector(classicEffectChanged(_:))
            return popup
        }

        let native = NSPopUpButton(frame: .zero, pullsDown: false)
        native.translatesAutoresizingMaskIntoConstraints = false
        native.controlSize = .small
        native.font = geneva
        native.setContentHuggingPriority(.required, for: .horizontal)
        let available = VisualizerEffect.availableCases
        for (index, item) in available.enumerated() {
            native.addItem(withTitle: item.title)
            native.lastItem?.tag = index
        }
        native.selectItem(withTag: available.firstIndex(of: effect) ?? 0)
        native.target = self
        native.action = #selector(nativeEffectChanged(_:))
        return native
    }

    private func makeCheckbox(title: String, on: Bool, classic: Bool, action: Selector) -> NSButton {
        let geneva = ClassicTypography.genevaExact(ofSize: 18)
        if classic {
            let box = ClassicCheckbox(title: title)
            box.font = geneva
            box.state = on ? .on : .off
            box.target = self
            box.action = action
            return box
        }

        let box = NSButton(checkboxWithTitle: title, target: self, action: action)
        box.translatesAutoresizingMaskIntoConstraints = false
        box.controlSize = .small
        box.font = geneva
        box.state = on ? .on : .off
        return box
    }

    // MARK: - Actions

    @objc private func classicEffectChanged(_ sender: ClassicPopupButton) {
        let available = VisualizerEffect.availableCases
        guard !available.isEmpty else { return }
        let index = min(max(0, sender.selectedTag), available.count - 1)
        applyEffect(available[index])
        showChrome()
    }

    @objc private func nativeEffectChanged(_ sender: NSPopUpButton) {
        let available = VisualizerEffect.availableCases
        guard !available.isEmpty else { return }
        let index = sender.selectedItem?.tag ?? 0
        applyEffect(available[min(max(0, index), available.count - 1)])
        showChrome()
    }

    @objc private func syncChanged(_ sender: NSButton) {
        syncToMusic = sender.state == .on
        defaults.set(syncToMusic, forKey: Self.syncKey)
        renderer?.syncToMusic = syncToMusic
        showChrome()
    }

    @objc private func pixelatedChanged(_ sender: NSButton) {
        pixelated = sender.state == .on
        defaults.set(pixelated ? "1" : "0", forKey: Self.pixelatedKey)
        renderer?.pixelated = pixelated
        showChrome()
    }

    private func applyEffect(_ next: VisualizerEffect) {
        effect = next
        defaults.set(next.rawValue, forKey: Self.effectKey)
        let palKey = "palette.\(next.rawValue)"
        paletteIndex = Int(defaults.string(forKey: palKey) ?? "0") ?? 0
        renderer?.effect = next
        renderer?.paletteIndex = paletteIndex
    }

    private func cyclePalette() {
        paletteIndex = (paletteIndex + 1) % 4
        defaults.set(String(paletteIndex), forKey: "palette.\(effect.rawValue)")
        renderer?.paletteIndex = paletteIndex
        showChrome()
    }

    // MARK: - Chrome auto-hide

    private func showChrome() {
        chromeVisible = true
        chrome?.isHidden = false
        chrome?.alphaValue = 1
        updateSyncEnabled()
    }

    private func hideChrome() {
        // Config bar stays put — it's window chrome, not a HUD.
    }

    private func updateSyncEnabled() {
        let available = AudioSpectrumBus.shared.hasProvider
        syncControl?.isEnabled = available
    }

    private func startProviderTimer() {
        providerTimer?.invalidate()
        providerTimer = Timer.scheduledTimer(withTimeInterval: 0.4, repeats: true) { [weak self] _ in
            self?.updateSyncEnabled()
        }
        if let providerTimer {
            RunLoop.main.add(providerTimer, forMode: .common)
        }
    }

    // MARK: - Fullscreen

    private func installKeyMonitor() {
        removeKeyMonitor()
        eventMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
            guard let self else { return event }
            let ours = self.view.window?.isKeyWindow == true || self.fullscreenWindow?.isKeyWindow == true
            guard ours else { return event }
            let flags = event.modifierFlags.intersection(.deviceIndependentFlagsMask)
            if flags.contains(.command), !flags.contains(.shift), event.charactersIgnoringModifiers == "f" {
                self.toggleFullscreen()
                return nil
            }
            if event.keyCode == 53, self.isFullscreen {
                self.exitFullscreen()
                return nil
            }
            return event
        }
    }

    private func removeKeyMonitor() {
        if let eventMonitor {
            NSEvent.removeMonitor(eventMonitor)
            self.eventMonitor = nil
        }
    }

    private func toggleFullscreen() {
        if isFullscreen {
            exitFullscreen()
        } else {
            enterFullscreen()
        }
    }

    private func enterFullscreen() {
        guard !isFullscreen else { return }
        let screen = view.window?.screen ?? NSScreen.main
        guard let screen else { return }
        let window = NSWindow(
            contentRect: screen.frame,
            styleMask: .borderless,
            backing: .buffered,
            defer: false
        )
        window.isOpaque = true
        window.backgroundColor = .black
        window.level = NSWindow.Level(rawValue: Int(CGWindowLevelForKey(.mainMenuWindow)) + 1)
        window.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        window.makeKeyAndOrderFront(nil)
        fullscreenWindow = window
        isFullscreen = true
        moveStage(to: window.contentView)
        window.makeFirstResponder(metalView)
        showChrome()
    }

    private func exitFullscreen() {
        guard isFullscreen else { return }
        moveStage(to: view)
        fullscreenWindow?.orderOut(nil)
        fullscreenWindow = nil
        isFullscreen = false
        view.window?.makeKeyAndOrderFront(nil)
        view.window?.makeFirstResponder(metalView)
        showChrome()
    }

    private func moveStage(to parent: NSView?) {
        guard let parent else { return }
        stage.removeFromSuperview()
        stage.translatesAutoresizingMaskIntoConstraints = false
        parent.addSubview(stage)
        NSLayoutConstraint.activate([
            stage.leadingAnchor.constraint(equalTo: parent.leadingAnchor),
            stage.trailingAnchor.constraint(equalTo: parent.trailingAnchor),
            stage.topAnchor.constraint(equalTo: parent.topAnchor),
            stage.bottomAnchor.constraint(equalTo: parent.bottomAnchor),
        ])
    }
}

/// Platinum strip along the bottom of the visualizer.
private final class ConfigBarView: NSView {
    var classic = true {
        didSet { needsDisplay = true }
    }

    override var isFlipped: Bool { true }
    override var isOpaque: Bool { true }

    override func draw(_ dirtyRect: NSRect) {
        let bounds = self.bounds.integral
        if classic {
            ClassicColors.standard.windowBackground.setFill()
            bounds.fill()
            ClassicColors.standard.shadow.setFill()
            NSRect(x: bounds.minX, y: bounds.minY, width: bounds.width, height: 1).fill()
            ClassicColors.standard.highlight.setFill()
            NSRect(x: bounds.minX, y: bounds.minY + 1, width: bounds.width, height: 1).fill()
        } else {
            NSColor.windowBackgroundColor.setFill()
            bounds.fill()
            NSColor.separatorColor.setFill()
            NSRect(x: bounds.minX, y: bounds.minY, width: bounds.width, height: 1).fill()
        }
    }
}
