import AppKit
import AppPlugins
import ChatCore
import ClassicUI
import Metal
import MetalKit

public final class BananaScopeController: NSViewController, PluginContentControlling {
    /// Master switch for MilkDrop + Presets… chrome (vs Metal-only effect popup).
    static let presetsEnabled = true
    /// `true` → full CotC editor (Keep/Submit). `false` → curated keepers list only.
    static let presetsEditorEnabled = false

    private static let effectKey = "effect"
    private static let engineKey = "engine"
    private static let syncKey = "syncToMusic"
    private static let pixelatedKey = "pixelated"
    private static let presetKey = "milkDropPreset"
    private static let presetPathKey = "milkDropPresetPath"

    private var appearance: Appearance
    private let defaults: PluginDefaults

    private var engineKind: VisualizerEngineKind
    private var effect: VisualizerEffect
    private var paletteIndex: Int
    private var syncToMusic: Bool
    private var pixelated: Bool

    private let stage = NSView()
    private var metalView: VisualizerView?
    private var projectMView: ProjectMView?
    private var renderer: BananaScopeRenderer?
    private var chrome: NSView?
    private var effectControl: NSControl?
    private var presetsButton: NSButton?
    private var syncControl: NSButton?
    private var pixelControl: NSButton?
    private var milkBrowser: MilkDropBrowserController?

    private var hideTimer: Timer?
    private var providerTimer: Timer?
    private var chromeActivityWorkItem: DispatchWorkItem?
    private var eventMonitor: Any?
    private var fullscreenWindow: NSWindow?
    private var isFullscreen = false
    private var chromeVisible = true

    public init(appearance: Appearance, defaults: PluginDefaults) {
        self.appearance = appearance
        self.defaults = defaults
        if Self.presetsEnabled {
            let engineRaw = defaults.string(forKey: Self.engineKey) ?? VisualizerEngineKind.metal.rawValue
            self.engineKind = VisualizerEngineKind(rawValue: engineRaw) ?? .metal
        } else {
            self.engineKind = .metal
        }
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
        applyEngineVisibility()
        showChrome()
    }

    public override func viewDidAppear() {
        super.viewDidAppear()
        installKeyMonitor()
        startProviderTimer()
        if engineKind == .metal {
            metalView?.isPaused = false
        } else {
            projectMView?.resume()
        }
    }

    public override func viewWillDisappear() {
        super.viewWillDisappear()
        if !isFullscreen {
            exitFullscreen()
            removeKeyMonitor()
            providerTimer?.invalidate()
            providerTimer = nil
            metalView?.isPaused = true
            projectMView?.pause()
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
        chromeActivityWorkItem?.cancel()
        chromeActivityWorkItem = nil
        removeKeyMonitor()
        exitFullscreen()
        metalView?.isPaused = true
        metalView?.delegate = nil
        projectMView?.stop()
        milkBrowser?.closeWindow()
        milkBrowser = nil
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
        metal.onMouseActivity = { [weak self] in self?.scheduleShowChrome() }
        stage.addSubview(metal)
        NSLayoutConstraint.activate([
            metal.leadingAnchor.constraint(equalTo: stage.leadingAnchor),
            metal.trailingAnchor.constraint(equalTo: stage.trailingAnchor),
            metal.topAnchor.constraint(equalTo: stage.topAnchor),
            metal.bottomAnchor.constraint(equalTo: stage.bottomAnchor),
        ])
        metalView = metal

        if let device, let renderer = BananaScopeRenderer(device: device) {
            renderer.effect = effect
            renderer.paletteIndex = paletteIndex
            renderer.syncToMusic = syncToMusic
            renderer.pixelated = pixelated
            metal.delegate = renderer
            self.renderer = renderer
        }

        guard Self.presetsEnabled else { return }

        let milk = ProjectMView(frame: .zero)
        milk.translatesAutoresizingMaskIntoConstraints = false
        milk.isHidden = true
        milk.syncToMusic = syncToMusic
        milk.preferredPresetName = defaults.string(forKey: Self.presetKey)
        if let relative = defaults.string(forKey: Self.presetPathKey), !relative.isEmpty {
            let local = MilkDropPresetCatalog.localURL(for: relative)
            if FileManager.default.fileExists(atPath: local.path) {
                milk.preferredPresetFilePath = local.path
            }
        }
        milk.onDoubleClick = { [weak self] in
            self?.showPresetBrowser()
        }
        milk.onMouseActivity = { [weak self] in self?.scheduleShowChrome() }
        milk.onPresetChanged = { [weak self] in
            self?.persistPresetName()
        }
        stage.addSubview(milk)
        NSLayoutConstraint.activate([
            milk.leadingAnchor.constraint(equalTo: stage.leadingAnchor),
            milk.trailingAnchor.constraint(equalTo: stage.trailingAnchor),
            milk.topAnchor.constraint(equalTo: stage.topAnchor),
            milk.bottomAnchor.constraint(equalTo: stage.bottomAnchor),
        ])
        projectMView = milk
    }

    private func rebuildChrome() {
        chrome?.removeFromSuperview()
        effectControl = nil
        presetsButton = nil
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
        let syncBox = makeCheckbox(
            title: "Sync to music",
            on: syncToMusic,
            classic: classic,
            action: #selector(syncChanged(_:))
        )
        let classicBox = makeCheckbox(
            title: "Classic",
            on: pixelated,
            classic: classic,
            action: #selector(pixelatedChanged(_:))
        )
        syncControl = syncBox
        pixelControl = classicBox
        bar.addSubview(syncBox)
        bar.addSubview(classicBox)

        if Self.presetsEnabled {
            let browse = makePresetsButton(classic: classic)
            presetsButton = browse
            bar.addSubview(browse)
            NSLayoutConstraint.activate([
                syncBox.leadingAnchor.constraint(equalTo: bar.leadingAnchor, constant: 8),
                syncBox.centerYAnchor.constraint(equalTo: bar.centerYAnchor),

                classicBox.leadingAnchor.constraint(equalTo: syncBox.trailingAnchor, constant: 10),
                classicBox.centerYAnchor.constraint(equalTo: bar.centerYAnchor),

                browse.trailingAnchor.constraint(equalTo: bar.trailingAnchor, constant: -6),
                browse.centerYAnchor.constraint(equalTo: bar.centerYAnchor),
                browse.leadingAnchor.constraint(greaterThanOrEqualTo: classicBox.trailingAnchor, constant: 8),
            ])
            updateChromeForEngine()
        } else {
            let popup = makeEffectControl(classic: classic)
            effectControl = popup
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
        }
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

    private func makePresetsButton(classic: Bool) -> NSButton {
        if classic {
            let button = ClassicButton(title: "Presets…")
            button.target = self
            button.action = #selector(presetsClicked)
            return button
        }
        let button = NSButton(title: "Presets…", target: self, action: #selector(presetsClicked))
        button.translatesAutoresizingMaskIntoConstraints = false
        button.bezelStyle = .rounded
        button.controlSize = .small
        button.font = ClassicTypography.charcoal(ofSize: 14)
        return button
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

    @objc private func presetsClicked() {
        guard Self.presetsEnabled else { return }
        showPresetBrowser()
    }

    private func scheduleShowChrome() {
        chromeActivityWorkItem?.cancel()
        let work = DispatchWorkItem { [weak self] in
            self?.showChrome()
        }
        chromeActivityWorkItem = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.08, execute: work)
    }

    private func showPresetBrowser() {
        guard Self.presetsEnabled else { return }
        let browser = milkBrowser ?? MilkDropBrowserController()
        browser.mode = Self.presetsEditorEnabled ? .editor : .player
        browser.currentIdentity = currentBrowserIdentity()
        browser.onPick = { [weak self] item in
            self?.applyBrowserItem(item)
        }
        milkBrowser = browser
        browser.show(relativeTo: view.window)
    }

    private func currentBrowserIdentity() -> String? {
        switch engineKind {
        case .metal:
            return VisualizerBrowserItem.metal(effect).identity
        case .projectM:
            guard Self.presetsEnabled else { return VisualizerBrowserItem.metal(effect).identity }
            if let path = defaults.string(forKey: Self.presetPathKey), !path.isEmpty {
                return "milk:\(path)"
            }
            return nil
        }
    }

    private func applyBrowserItem(_ item: VisualizerBrowserItem) {
        switch item {
        case .metal(let next):
            setEngine(.metal)
            applyEffect(next)
            showChrome()
        case .milkDrop(let entry):
            guard Self.presetsEnabled else { return }
            defaults.set(entry.name, forKey: Self.presetKey)
            defaults.set(entry.path, forKey: Self.presetPathKey)
            let local = MilkDropPresetCatalog.localURL(for: entry.path)
            projectMView?.preferredPresetName = entry.name
            projectMView?.preferredPresetFilePath = local.path
            if engineKind != .projectM {
                setEngine(.projectM)
            }
            projectMView?.loadPresetFile(at: local.path, displayName: entry.name)
            showChrome()
        }
    }

    /// Same order as the Presets browser: keepers, then Metal at the bottom.
    private func playlistItems() -> [VisualizerBrowserItem] {
        if Self.presetsEnabled {
            var items = MilkDropPresetCatalog.keeperEntries().map { VisualizerBrowserItem.milkDrop($0) }
            items.append(contentsOf: VisualizerEffect.availableCases.map { .metal($0) })
            return items
        }
        return VisualizerEffect.availableCases.map { .metal($0) }
    }

    private func cyclePlaylist(delta: Int) {
        let items = playlistItems()
        guard !items.isEmpty else { return }
        let current = currentBrowserIdentity()
        let index = current.flatMap { id in items.firstIndex(where: { $0.identity == id }) } ?? 0
        let count = items.count
        let nextIndex = ((index + delta) % count + count) % count
        let item = items[nextIndex]
        switch item {
        case .metal:
            applyBrowserItem(item)
        case .milkDrop(let entry):
            Task { @MainActor in
                do {
                    _ = try await MilkDropPresetCatalog.resolveFile(for: entry.path)
                    applyBrowserItem(item)
                } catch {
                    // Leave the current preset up if download/cache fails.
                }
            }
        }
    }

    @objc private func syncChanged(_ sender: NSButton) {
        syncToMusic = sender.state == .on
        defaults.set(syncToMusic, forKey: Self.syncKey)
        renderer?.syncToMusic = syncToMusic
        projectMView?.syncToMusic = syncToMusic
        showChrome()
    }

    @objc private func pixelatedChanged(_ sender: NSButton) {
        pixelated = sender.state == .on
        defaults.set(pixelated ? "1" : "0", forKey: Self.pixelatedKey)
        renderer?.pixelated = pixelated
        showChrome()
    }

    private func setEngine(_ kind: VisualizerEngineKind) {
        let resolved = Self.presetsEnabled ? kind : .metal
        guard engineKind != resolved else { return }
        engineKind = resolved
        defaults.set(resolved.rawValue, forKey: Self.engineKey)
        applyEngineVisibility()
        updateChromeForEngine()
    }

    private func applyEngineVisibility() {
        switch engineKind {
        case .metal:
            projectMView?.pause()
            metalView?.isHidden = false
            metalView?.isPaused = false
        case .projectM:
            guard Self.presetsEnabled else {
                engineKind = .metal
                projectMView?.pause()
                metalView?.isHidden = false
                metalView?.isPaused = false
                return
            }
            metalView?.isPaused = true
            metalView?.isHidden = true
            projectMView?.syncToMusic = syncToMusic
            projectMView?.resume()
        }
    }

    private func updateChromeForEngine() {
        guard Self.presetsEnabled else {
            pixelControl?.isHidden = false
            pixelControl?.isEnabled = true
            return
        }
        let milk = engineKind == .projectM
        pixelControl?.isHidden = milk
        pixelControl?.isEnabled = !milk
    }

    /// Strip `.milk` and path junk for defaults matching.
    private static func displayPresetName(_ raw: String) -> String {
        var name = (raw as NSString).lastPathComponent
        if name.lowercased().hasSuffix(".milk") {
            name = String(name.dropLast(5))
        }
        return name
    }

    private func persistPresetName() {
        let name = Self.displayPresetName(projectMView?.currentPresetName ?? "")
        guard !name.isEmpty, name != "MilkDrop", name != "—" else { return }
        defaults.set(name, forKey: Self.presetKey)
        projectMView?.preferredPresetName = name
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
        guard engineKind == .metal else { return }
        paletteIndex = (paletteIndex + 1) % 4
        defaults.set(String(paletteIndex), forKey: "palette.\(effect.rawValue)")
        renderer?.paletteIndex = paletteIndex
        showChrome()
    }

    // MARK: - Chrome

    private func showChrome() {
        chromeVisible = true
        chrome?.isHidden = false
        chrome?.alphaValue = 1
        updateSyncEnabled()
        updateChromeForEngine()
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
            // ← / → cycle previous / next preset (keepers, then Metal).
            if flags.isEmpty {
                if event.keyCode == 123 {
                    self.cyclePlaylist(delta: -1)
                    return nil
                }
                if event.keyCode == 124 {
                    self.cyclePlaylist(delta: 1)
                    return nil
                }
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
        window.makeFirstResponder(activeVisualizer)
        showChrome()
    }

    private func exitFullscreen() {
        guard isFullscreen else { return }
        moveStage(to: view)
        fullscreenWindow?.orderOut(nil)
        fullscreenWindow = nil
        isFullscreen = false
        view.window?.makeKeyAndOrderFront(nil)
        view.window?.makeFirstResponder(activeVisualizer)
        showChrome()
    }

    private var activeVisualizer: NSView? {
        engineKind == .projectM ? projectMView : metalView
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
