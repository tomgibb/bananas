import AppKit
import AppPlugins
import ChatCore
import ClassicUI

/// FX panel mode: Off / Equalizer / a weird preset (not `.off`).
private enum FXMenuMode: Equatable {
    case off
    case equalizer
    case weird(WeirdEffect)

    static let offTag = 0
    static let equalizerTag = 1
    static let resetTag = 10_000

    var showsEqualizer: Bool { self == .equalizer }

    var menuTag: Int {
        switch self {
        case .off: return Self.offTag
        case .equalizer: return Self.equalizerTag
        case .weird(let effect):
            return Self.weirdTag(for: effect)
        }
    }

    var persistenceValue: String {
        switch self {
        case .off: return "off"
        case .equalizer: return "equalizer"
        case .weird(let effect): return effect.rawValue
        }
    }

    var menuTitle: String {
        switch self {
        case .off: return "FX Off"
        case .equalizer: return "Equalizer"
        case .weird(let effect): return effect.title
        }
    }

    static func weirdTag(for effect: WeirdEffect) -> Int {
        // Reserve 0–1 for Off / Equalizer; weird cases start at 10.
        10 + (WeirdEffect.allCases.firstIndex(of: effect) ?? 0)
    }

    static func from(tag: Int) -> FXMenuMode? {
        switch tag {
        case offTag: return .off
        case equalizerTag: return .equalizer
        case resetTag: return nil
        default:
            let index = tag - 10
            guard WeirdEffect.allCases.indices.contains(index) else { return nil }
            let effect = WeirdEffect.allCases[index]
            return effect == .off ? .off : .weird(effect)
        }
    }

    static func from(persistence value: String?) -> FXMenuMode {
        guard let value else { return .off }
        if value == "equalizer" { return .equalizer }
        if value == "off" { return .off }
        if let effect = WeirdEffect(rawValue: value), effect != .off {
            return .weird(effect)
        }
        return .off
    }
}

/// Truncated track-title marquee (text scrolls right → left when it doesn’t fit).
private enum TrackTitleMarqueeConfig {
    /// Horizontal scroll speed in points per second.
    static let pointsPerSecond: CGFloat = 28
    /// Gap between the repeating title copies in the endless loop.
    static let loopGap: CGFloat = 40
}

/// Compact folder player. Classic mode uses ClassicUI kit controls.
public final class MusicPlayerController: NSViewController, PluginContentControlling, NSTableViewDataSource, NSTableViewDelegate {
    private static let contentInset: CGFloat = 4
    private var appearance: Appearance
    private let defaults: PluginDefaults
    private let playback = MusicPlayback()

    private var tracks: [URL] = []
    private var order: [Int] = []
    private var cursor = 0
    private var folderURL: URL?
    private var playlistVisible = false
    private var fxVisible = false
    private var fxMenuMode: FXMenuMode = .off
    private var isScrubbing = false
    private var eqSliders: [NSControl] = []
    private var fxPopup: NSControl?
    private var fxPanel: NSView?

    private var trackLabel: LabelSurface!
    private var playButton: NSButton!
    private var shuffleButton: NSButton!
    private var playlistButton: NSButton!
    private var fxButton: NSButton!
    private var folderButton: NSButton!
    private var equalizer: EqualizerView!
    private var scrubber: NSControl!
    private var playlistScroll: NSScrollView?
    private var playlistTable: NSTableView?
    private var contentStack: NSStackView?
    private var transportRow: NSView?
    private var uiTimer: Timer?
    private var didPromptForFolder = false

    /// Host should re-fit the player window when playlist / FX height changes.
    public var onLayoutInvalidated: (() -> Void)?

    /// Launch BananaScope (or bring it forward).
    public var onLaunchVisualizer: (() -> Void)?

    public init(appearance: Appearance, defaults: PluginDefaults) {
        self.appearance = appearance
        self.defaults = defaults
        self.playlistVisible = defaults.bool(forKey: "playlistVisible")
        self.fxVisible = defaults.bool(forKey: "fxVisible")
        self.fxMenuMode = FXMenuMode.from(persistence: defaults.string(forKey: "fxMenuMode"))
        super.init(nibName: nil, bundle: nil)
        playback.onTrackEnded = { [weak self] in
            self?.playNext(auto: true)
        }
        restoreAudioSettings()
        if let saved = defaults.url(forKey: "folderPath") {
            loadFolder(saved, play: false)
        }
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    deinit {
        uiTimer?.invalidate()
    }

    public override func loadView() {
        view = NSView()
        view.setContentHuggingPriority(.required, for: .vertical)
        view.setContentCompressionResistancePriority(.required, for: .vertical)
        rebuild()
    }

    public override func viewDidAppear() {
        super.viewDidAppear()
        promptForFolderIfNeeded()
    }

    public func applyAppearance(_ appearance: Appearance) {
        self.appearance = appearance
        rebuild()
    }

    private func promptForFolderIfNeeded() {
        guard !didPromptForFolder, folderURL == nil else { return }
        didPromptForFolder = true
        // Defer so the player window finishes presenting before the modal.
        DispatchQueue.main.async { [weak self] in
            self?.chooseFolder()
        }
    }

    private func rebuild(invalidateHostLayout: Bool = false) {
        let classic = appearance == .classic
        let wasShuffle = shuffleButton.map { $0.state == .on } ?? prefersShuffle
        let wasPlaying = playback.isPlaying
        uiTimer?.invalidate()
        uiTimer = nil
        view.subviews.forEach { $0.removeFromSuperview() }

        trackLabel = makeLabel(currentTrackTitle(), classic: classic, primary: true)

        equalizer = EqualizerView()
        equalizer.classic = classic

        scrubber = makeScrubber(classic: classic)
        scrubber.target = self
        scrubber.action = #selector(scrubChanged(_:))
        if let classicSlider = scrubber as? ClassicSlider {
            classicSlider.doubleValue = playback.progress
        } else if let slider = scrubber as? NSSlider {
            slider.doubleValue = playback.progress
        }

        folderButton = makeIconButton(symbol: "folder.fill", tooltip: "Choose folder", classic: classic)
        folderButton.target = self
        folderButton.action = #selector(chooseFolder)

        playButton = makeIconButton(
            symbol: wasPlaying ? "pause.fill" : "play.fill",
            tooltip: wasPlaying ? "Pause" : "Play",
            classic: classic
        )
        playButton.target = self
        playButton.action = #selector(togglePlay)

        let next = makeIconButton(symbol: "forward.end.fill", tooltip: "Next", classic: classic)
        next.target = self
        next.action = #selector(skipNext)

        let stop = makeIconButton(symbol: "stop.fill", tooltip: "Stop", classic: classic)
        stop.target = self
        stop.action = #selector(stopPlayback)

        shuffleButton = makeIconButton(symbol: "shuffle", tooltip: "Shuffle", classic: classic)
        shuffleButton.setButtonType(.pushOnPushOff)
        (shuffleButton as? ClassicIconButton)?.showsToggleState = true
        shuffleButton.state = wasShuffle ? .on : .off
        shuffleButton.target = self
        shuffleButton.action = #selector(toggleShuffle)

        playlistButton = makeIconButton(symbol: "list.bullet", tooltip: "Playlist", classic: classic)
        playlistButton.setButtonType(.pushOnPushOff)
        (playlistButton as? ClassicIconButton)?.showsToggleState = true
        playlistButton.state = playlistVisible ? .on : .off
        playlistButton.target = self
        playlistButton.action = #selector(togglePlaylist)

        fxButton = makeIconButton(symbol: "slider.horizontal.3", tooltip: "EQ / weird FX", classic: classic)
        fxButton.setButtonType(.pushOnPushOff)
        (fxButton as? ClassicIconButton)?.showsToggleState = true
        fxButton.state = fxVisible ? .on : .off
        fxButton.target = self
        fxButton.action = #selector(toggleFX)

        let visualizer = makeIconButton(symbol: "eye.fill", tooltip: "Visualizer", classic: classic)
        visualizer.target = self
        visualizer.action = #selector(launchVisualizer)

        let transport = buttonRow(
            [playButton, next, stop, shuffleButton, playlistButton, fxButton, visualizer, folderButton],
            classic: classic
        )
        transportRow = transport

        var rows: [NSView] = [
            trackLabel,
            equalizer,
            scrubber,
            transport,
        ]

        if fxVisible {
            let panel = makeFXPanel(classic: classic)
            fxPanel = panel
            rows.append(panel)
        } else {
            eqSliders = []
            fxPopup = nil
            fxPanel = nil
        }

        if playlistVisible, folderURL != nil {
            rows.append(makePlaylistView(classic: classic))
        } else {
            playlistScroll = nil
            playlistTable = nil
        }

        // Local stack — avoid ClassicLayout.stack's required vertical hugging, which
        // fights edge pins and can lock the window height when the playlist is open.
        let stack = NSStackView(views: rows)
        stack.orientation = .vertical
        stack.alignment = .leading
        stack.spacing = classic ? ClassicMetrics.standard.labelSpacing : 4
        stack.translatesAutoresizingMaskIntoConstraints = false
        stack.setContentHuggingPriority(.required, for: .vertical)
        stack.setContentCompressionResistancePriority(.required, for: .vertical)
        contentStack = stack

        view.addSubview(stack)
        let insets = contentInsets()
        var constraints: [NSLayoutConstraint] = [
            stack.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: insets.horizontal),
            stack.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -insets.horizontal),
            stack.topAnchor.constraint(equalTo: view.topAnchor, constant: insets.top),
            // Size the player to its controls so closing the playlist does not
            // leave empty space under the transport. Extra bottom inset clears the grow box.
            stack.bottomAnchor.constraint(equalTo: view.bottomAnchor, constant: -insets.bottom),
            equalizer.widthAnchor.constraint(equalTo: stack.widthAnchor),
            scrubber.widthAnchor.constraint(equalTo: stack.widthAnchor),
            trackLabel.widthAnchor.constraint(equalTo: stack.widthAnchor),
        ]
        if let fxPanel {
            // Match FX select / EQ width to the transport buttons, not the full player.
            constraints.append(fxPanel.widthAnchor.constraint(equalTo: transport.widthAnchor))
            stack.setCustomSpacing(
                classic ? ClassicMetrics.standard.spacingMedium : 8,
                after: transport
            )
        }
        if let playlistScroll {
            constraints.append(playlistScroll.widthAnchor.constraint(equalTo: stack.widthAnchor))
            constraints.append(playlistScroll.heightAnchor.constraint(equalToConstant: playlistHeight()))
        }
        NSLayoutConstraint.activate(constraints)

        refreshChrome()
        updateUITimer()
        if invalidateHostLayout {
            onLayoutInvalidated?()
        }
    }

    /// Frame width that fits the transport buttons, including Classic side chrome.
    public func preferredContentWidth() -> CGFloat {
        _ = view
        let buttons = measuredTransportWidth()
        let body = buttons + contentInsets().horizontal * 2
        let sideChrome = appearance == .classic ? ClassicMetrics.standard.windowFrameWidth * 2 : 0
        return max(1, ceil(body + sideChrome))
    }

    /// Body height for the current playlist / FX state, independent of the window frame.
    public func preferredContentHeight() -> CGFloat {
        _ = view
        guard let contentStack else { return 120 }
        let rows = contentStack.arrangedSubviews
        guard !rows.isEmpty else { return 120 }
        let insets = contentInsets()
        var height = insets.top + insets.bottom
        for (index, subview) in rows.enumerated() {
            if index > 0 {
                let custom = contentStack.customSpacing(after: rows[index - 1])
                height += custom == NSStackView.useDefaultSpacing ? contentStack.spacing : custom
            }
            height += Self.rowHeight(subview)
        }
        return max(1, ceil(height))
    }

    /// Horizontal padding around the buttons, plus room under them for the grow box.
    private func contentInsets() -> (horizontal: CGFloat, top: CGFloat, bottom: CGFloat) {
        let pad = Self.contentInset
        guard appearance == .classic else { return (pad, pad, pad) }
        let metrics = ClassicMetrics.standard
        let overlap = max(0, metrics.growBoxSize + metrics.windowBorderWidth - metrics.windowFrameWidth)
        return (pad, pad, pad + overlap)
    }

    private func measuredTransportWidth() -> CGFloat {
        if let row = transportRow as? NSStackView, !row.arrangedSubviews.isEmpty {
            var width: CGFloat = 0
            for (index, button) in row.arrangedSubviews.enumerated() {
                if index > 0 { width += row.spacing }
                let fitting = button.fittingSize.width
                let intrinsic = button.intrinsicContentSize.width
                if fitting > 1 {
                    width += fitting
                } else if intrinsic > 1, intrinsic < 10_000 {
                    width += intrinsic
                }
            }
            if width > 1 { return ceil(width) }
        }
        let count: CGFloat = 8
        if appearance == .classic {
            let side = ClassicMetrics.standard.buttonFaceHeight
            let gap = ClassicMetrics.standard.spacingSmall
            return count * side + (count - 1) * gap
        }
        return count * 24 + (count - 1) * 4
    }

    private static func rowHeight(_ subview: NSView) -> CGFloat {
        let fitting = subview.fittingSize.height
        if fitting > 1 { return ceil(fitting) }
        let intrinsic = subview.intrinsicContentSize.height
        if intrinsic > 1, intrinsic < 10_000 { return ceil(intrinsic) }
        return 0
    }

    private func playlistHeight() -> CGFloat {
        let rows = min(max(tracks.count, 1), 6)
        if appearance == .classic {
            let metrics = ClassicMetrics.standard
            let rowsHeight = CGFloat(rows) * metrics.menuRowHeight
            let gaps = CGFloat(max(0, rows - 1)) * metrics.menuItemGap
            // border + inset bevel + drop shadow
            return rowsHeight + gaps + 8
        }
        return CGFloat(rows) * 22 + 4
    }

    private func makePlaylistView(classic: Bool) -> NSView {
        let table: NSTableView
        if classic {
            table = ClassicMenuTableView()
        } else {
            table = NSTableView()
            table.headerView = nil
            table.backgroundColor = .textBackgroundColor
            table.selectionHighlightStyle = .regular
            table.rowHeight = 22
        }
        table.delegate = self
        table.dataSource = self
        table.target = self
        table.action = #selector(playlistClicked)
        table.doubleAction = #selector(playlistClicked)
        let column = NSTableColumn(identifier: NSUserInterfaceItemIdentifier("track"))
        column.resizingMask = .autoresizingMask
        table.addTableColumn(column)
        playlistTable = table

        let scroll: NSScrollView
        if classic {
            scroll = ClassicMenuScrollView()
        } else {
            let native = NSScrollView()
            native.borderType = .bezelBorder
            native.hasVerticalScroller = true
            native.autohidesScrollers = true
            native.translatesAutoresizingMaskIntoConstraints = false
            scroll = native
        }
        scroll.documentView = table
        playlistScroll = scroll
        table.reloadData()
        selectCurrentPlaylistRow()
        return scroll
    }

    private func buttonRow(_ buttons: [NSView], classic: Bool) -> NSView {
        let row = NSStackView(views: buttons)
        row.orientation = .horizontal
        row.alignment = .centerY
        row.spacing = classic ? ClassicMetrics.standard.spacingSmall : 4
        row.translatesAutoresizingMaskIntoConstraints = false
        // Natural width of the button cluster (FX select matches this).
        row.setHuggingPriority(.required, for: .horizontal)
        row.setContentHuggingPriority(.required, for: .horizontal)
        return row
    }

    private func refreshChrome() {
        trackLabel?.stringValue = currentTrackTitle()
        let playing = playback.isPlaying
        trackLabel?.isMarqueeEnabled = playing
        setPlaySymbol(playing ? "pause.fill" : "play.fill")
        playButton?.toolTip = playing ? "Pause" : "Play"
        if !isScrubbing {
            setScrubberProgress(playback.progress)
        }
        playlistTable?.reloadData()
        selectCurrentPlaylistRow()
        updateUITimer()
    }

    private func setPlaySymbol(_ name: String) {
        if let classic = playButton as? ClassicIconButton {
            classic.setSymbol(name)
        } else {
            playButton?.image = symbolImage(name)
        }
    }

    private func setScrubberProgress(_ value: Double) {
        if let classic = scrubber as? ClassicSlider {
            classic.doubleValue = value
        } else if let slider = scrubber as? NSSlider {
            slider.doubleValue = value
        }
    }

    private func scrubberProgress() -> Double {
        if let classic = scrubber as? ClassicSlider {
            return classic.doubleValue
        }
        if let slider = scrubber as? NSSlider {
            return slider.doubleValue
        }
        return 0
    }

    private func currentTrackTitle() -> String {
        guard let url = playback.currentURL ?? (tracks.isEmpty ? nil : tracks[safe: order[safe: cursor] ?? -1]) else {
            return folderURL == nil ? "Select a folder" : "—"
        }
        return url.deletingPathExtension().lastPathComponent
    }

    private func updateUITimer() {
        if playback.isPlaying {
            if uiTimer == nil {
                let timer = Timer(timeInterval: 1.0 / 30.0, repeats: true) { [weak self] _ in
                    self?.tickUI()
                }
                RunLoop.main.add(timer, forMode: .common)
                uiTimer = timer
            }
        } else {
            uiTimer?.invalidate()
            uiTimer = nil
            equalizer?.tickIdle()
            if !isScrubbing {
                setScrubberProgress(playback.progress)
            }
        }
    }

    private func tickUI() {
        equalizer?.tick(bands: playback.spectrumBands)
        if !isScrubbing {
            setScrubberProgress(playback.progress)
        }
    }

    @objc private func scrubChanged(_ sender: Any?) {
        isScrubbing = true
        playback.seek(progress: scrubberProgress())
        NSObject.cancelPreviousPerformRequests(withTarget: self, selector: #selector(endScrubbing), object: nil)
        perform(#selector(endScrubbing), with: nil, afterDelay: 0.15)
    }

    @objc private func endScrubbing() {
        isScrubbing = false
        updateUITimer()
    }

    @objc private func chooseFolder() {
        let panel = NSOpenPanel()
        panel.canChooseFiles = false
        panel.canChooseDirectories = true
        panel.allowsMultipleSelection = false
        panel.prompt = "Choose"
        panel.message = "Select MP3 Folder"
        guard panel.runModal() == .OK, let url = panel.url else { return }
        defaults.set(url, forKey: "folderPath")
        loadFolder(url, play: true)
        rebuild(invalidateHostLayout: playlistVisible)
    }

    @objc private func togglePlay() {
        if playback.isPlaying {
            playback.pause()
            refreshChrome()
            return
        }
        if playback.currentURL != nil {
            playback.resume()
            refreshChrome()
            return
        }
        playCurrent()
    }

    @objc private func skipNext() {
        playNext(auto: false)
    }

    @objc private func stopPlayback() {
        playback.stop()
        refreshChrome()
    }

    @objc private func toggleShuffle() {
        let on = shuffleButton.state == .on
        defaults.set(on, forKey: "shuffle")
        rebuildOrder(preserveCurrent: true)
        refreshChrome()
    }

    @objc private func togglePlaylist() {
        playlistVisible = playlistButton.state == .on
        defaults.set(playlistVisible, forKey: "playlistVisible")
        rebuild(invalidateHostLayout: true)
    }

    @objc private func toggleFX() {
        fxVisible = fxButton.state == .on
        defaults.set(fxVisible, forKey: "fxVisible")
        rebuild(invalidateHostLayout: true)
    }

    @objc private func launchVisualizer() {
        onLaunchVisualizer?()
    }

    private func makeFXPanel(classic: Bool) -> NSView {
        var rows: [NSView] = []
        var sliders: [NSControl] = []

        if fxMenuMode.showsEqualizer {
            for (index, labelText) in MusicPlayback.eqLabels.enumerated() {
                let label = makeEQBandLabel(labelText, classic: classic)
                label.setContentHuggingPriority(.required, for: .horizontal)
                NSLayoutConstraint.activate([
                    label.widthAnchor.constraint(equalToConstant: 28),
                ])

                let slider = makeEQSlider(classic: classic, band: index)
                let gain = Double(playback.eqGains[index])
                if let classicSlider = slider as? ClassicSlider {
                    classicSlider.minValue = Double(MusicPlayback.eqGainRange.lowerBound)
                    classicSlider.maxValue = Double(MusicPlayback.eqGainRange.upperBound)
                    classicSlider.doubleValue = gain
                } else if let native = slider as? NSSlider {
                    native.minValue = Double(MusicPlayback.eqGainRange.lowerBound)
                    native.maxValue = Double(MusicPlayback.eqGainRange.upperBound)
                    native.doubleValue = gain
                }
                sliders.append(slider)

                let row = NSStackView(views: [label, slider])
                row.orientation = .horizontal
                row.alignment = .centerY
                row.spacing = classic ? ClassicMetrics.standard.spacingSmall : 4
                row.translatesAutoresizingMaskIntoConstraints = false
                rows.append(row)
            }
        }
        eqSliders = sliders

        let popup = makeFXMenuControl(classic: classic)
        fxPopup = popup
        rows.append(popup)

        let stack = NSStackView(views: rows)
        stack.orientation = .vertical
        stack.alignment = .leading
        stack.spacing = 2
        stack.translatesAutoresizingMaskIntoConstraints = false
        stack.setContentHuggingPriority(.defaultHigh, for: .vertical)

        for row in rows {
            row.widthAnchor.constraint(equalTo: stack.widthAnchor).isActive = true
        }
        // Stretch to the FX panel (panel itself is capped to the transport button width).
        popup.setContentHuggingPriority(.defaultLow, for: .horizontal)
        popup.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        for slider in sliders {
            slider.widthAnchor.constraint(greaterThanOrEqualToConstant: 60).isActive = true
        }
        return stack
    }

    private func makeFXMenuControl(classic: Bool) -> NSControl {
        let weirdPresets = WeirdEffect.allCases.filter { $0 != .off }
        if classic {
            let classicPopup = ClassicPopupButton()
            classicPopup.isCompact = true
            classicPopup.compactFontSize = BananaPlayerTypeTuning.compactPopupSize
            classicPopup.compactTracking = BananaPlayerTypeTuning.compactPopupTracking
            classicPopup.compactFaceHeight = BananaPlayerTypeTuning.compactPopupFaceHeight
            classicPopup.compactMenuRowHeight = BananaPlayerTypeTuning.compactPopupRowHeight
            var items: [ClassicPopupItem] = [
                ClassicPopupItem(title: "FX Off", tag: FXMenuMode.offTag, icon: .sound),
                ClassicPopupItem(title: "Equalizer", tag: FXMenuMode.equalizerTag),
                .separator(),
            ]
            for effect in weirdPresets {
                items.append(ClassicPopupItem(title: effect.title, tag: FXMenuMode.weirdTag(for: effect)))
            }
            items.append(.separator())
            items.append(ClassicPopupItem(title: "Reset", tag: FXMenuMode.resetTag))
            classicPopup.items = items
            classicPopup.selectedTag = fxMenuMode.menuTag
            classicPopup.target = self
            classicPopup.action = #selector(classicFXMenuChanged(_:))
            return classicPopup
        }

        let native = NSPopUpButton(frame: .zero, pullsDown: false)
        native.translatesAutoresizingMaskIntoConstraints = false
        native.controlSize = .small
        native.font = .systemFont(ofSize: 11)
        native.removeAllItems()

        native.addItem(withTitle: "FX Off")
        native.lastItem?.tag = FXMenuMode.offTag
        native.lastItem?.representedObject = "off"
        if let url = ClassicResources.bundle.url(forResource: "SoundIcon", withExtension: "png"),
           let image = NSImage(contentsOf: url) {
            image.size = NSSize(width: 16, height: 16)
            native.lastItem?.image = image
        }

        native.addItem(withTitle: "Equalizer")
        native.lastItem?.tag = FXMenuMode.equalizerTag
        native.lastItem?.representedObject = "equalizer"

        native.menu?.addItem(.separator())
        for effect in weirdPresets {
            native.addItem(withTitle: effect.title)
            native.lastItem?.tag = FXMenuMode.weirdTag(for: effect)
            native.lastItem?.representedObject = effect.rawValue
        }

        native.menu?.addItem(.separator())
        native.addItem(withTitle: "Reset")
        native.lastItem?.tag = FXMenuMode.resetTag

        if let item = native.menu?.items.first(where: { $0.tag == fxMenuMode.menuTag }) {
            native.select(item)
        }
        native.target = self
        native.action = #selector(nativeFXMenuChanged(_:))
        return native
    }

    private func makeEQSlider(classic: Bool, band: Int) -> NSControl {
        let control: NSControl
        if classic {
            control = ClassicSlider()
        } else {
            let slider = NSSlider(value: 0, minValue: -12, maxValue: 12, target: nil, action: nil)
            slider.isContinuous = true
            slider.controlSize = .mini
            slider.translatesAutoresizingMaskIntoConstraints = false
            slider.heightAnchor.constraint(equalToConstant: 14).isActive = true
            control = slider
        }
        control.tag = band
        control.target = self
        control.action = #selector(eqBandChanged(_:))
        return control
    }

    private func applyFXMenuMode(_ mode: FXMenuMode, rebuildPanel: Bool) {
        fxMenuMode = mode
        defaults.set(mode.persistenceValue, forKey: "fxMenuMode")

        switch mode {
        case .off:
            playback.setWeirdEffect(.off)
            defaults.set(WeirdEffect.off.rawValue, forKey: "weirdEffect")
        case .equalizer:
            playback.setWeirdEffect(.off)
            defaults.set(WeirdEffect.off.rawValue, forKey: "weirdEffect")
        case .weird(let effect):
            playback.setWeirdEffect(effect)
            defaults.set(effect.rawValue, forKey: "weirdEffect")
        }

        if rebuildPanel {
            rebuild(invalidateHostLayout: true)
        }
    }

    @objc private func classicFXMenuChanged(_ sender: ClassicPopupButton) {
        if sender.selectedTag == FXMenuMode.resetTag {
            sender.selectedTag = fxMenuMode.menuTag
            resetEQ()
            return
        }
        guard let mode = FXMenuMode.from(tag: sender.selectedTag) else {
            sender.selectedTag = fxMenuMode.menuTag
            return
        }
        applyFXMenuMode(mode, rebuildPanel: true)
    }

    @objc private func nativeFXMenuChanged(_ sender: NSPopUpButton) {
        let tag = sender.selectedItem?.tag ?? FXMenuMode.offTag
        if tag == FXMenuMode.resetTag {
            if let item = sender.menu?.items.first(where: { $0.tag == fxMenuMode.menuTag }) {
                sender.select(item)
            }
            resetEQ()
            return
        }
        guard let mode = FXMenuMode.from(tag: tag) else { return }
        applyFXMenuMode(mode, rebuildPanel: true)
    }

    @objc private func eqBandChanged(_ sender: NSControl) {
        let band = sender.tag
        let value = Float(sender.doubleValue)
        playback.setEQGain(band: band, db: value)
        persistEQGains()
    }

    @objc private func resetEQ() {
        playback.resetEQ()
        persistEQGains()
        for (index, slider) in eqSliders.enumerated() {
            let value = Double(playback.eqGains[safe: index] ?? 0)
            if let classic = slider as? ClassicSlider {
                classic.doubleValue = value
            } else if let native = slider as? NSSlider {
                native.doubleValue = value
            }
        }
    }

    private func restoreAudioSettings() {
        // Prefer fxMenuMode; migrate older weirdEffect-only prefs.
        if defaults.string(forKey: "fxMenuMode") == nil,
           let raw = defaults.string(forKey: "weirdEffect"),
           let effect = WeirdEffect(rawValue: raw),
           effect != .off {
            fxMenuMode = .weird(effect)
            defaults.set(fxMenuMode.persistenceValue, forKey: "fxMenuMode")
        } else {
            fxMenuMode = FXMenuMode.from(persistence: defaults.string(forKey: "fxMenuMode"))
        }

        switch fxMenuMode {
        case .off, .equalizer:
            playback.setWeirdEffect(.off)
        case .weird(let effect):
            playback.setWeirdEffect(effect)
        }

        if let raw = defaults.string(forKey: "eqGains") {
            let parts = raw.split(separator: ",").compactMap { Float($0) }
            if parts.count == MusicPlayback.eqBandCount {
                playback.setEQGains(parts)
            }
        }
    }

    private func persistEQGains() {
        let encoded = playback.eqGains.map { String(format: "%.2f", $0) }.joined(separator: ",")
        defaults.set(encoded, forKey: "eqGains")
    }

    @objc private func playlistClicked() {
        guard let row = playlistTable?.selectedRow, tracks.indices.contains(row) else { return }
        playTrack(at: row, autoplay: true)
    }

    private func loadFolder(_ url: URL, play: Bool) {
        folderURL = url
        tracks = FolderMusicLibrary.tracks(in: url)
        rebuildOrder(preserveCurrent: false)
        cursor = 0
        playback.stop()
        if tracks.isEmpty {
            refreshChrome()
            return
        }
        if play {
            playCurrent()
        } else {
            refreshChrome()
        }
    }

    private func rebuildOrder(preserveCurrent: Bool) {
        let current = playback.currentURL ?? tracks[safe: order[safe: cursor] ?? -1]
        if prefersShuffle {
            order = Array(tracks.indices).shuffled()
        } else {
            order = Array(tracks.indices)
        }
        if preserveCurrent, let current, let idx = tracks.firstIndex(of: current), let pos = order.firstIndex(of: idx) {
            cursor = pos
        } else {
            cursor = 0
        }
    }

    private func playCurrent() {
        guard !tracks.isEmpty, !order.isEmpty else {
            refreshChrome()
            return
        }
        if cursor >= order.count {
            cursor = 0
            if shuffleEnabled { order.shuffle() }
        }
        playTrack(at: order[cursor], autoplay: true)
    }

    private func playTrack(at index: Int, autoplay: Bool) {
        guard tracks.indices.contains(index) else { return }
        if let pos = order.firstIndex(of: index) {
            cursor = pos
        } else {
            order = Array(tracks.indices)
            cursor = index
        }
        let url = tracks[index]
        do {
            try playback.play(url, autoplay: autoplay)
            refreshChrome()
        } catch {
            refreshChrome()
            if autoplay { playNext(auto: true) }
        }
    }

    private func playNext(auto: Bool) {
        guard !tracks.isEmpty else { return }
        cursor += 1
        if cursor >= order.count {
            cursor = 0
            if shuffleEnabled { order.shuffle() }
        }
        if auto || playback.isPlaying || playback.currentURL != nil {
            playCurrent()
        } else {
            playback.stop()
            refreshChrome()
        }
    }

    private var shuffleEnabled: Bool {
        shuffleButton.map { $0.state == .on } ?? prefersShuffle
    }

    private var prefersShuffle: Bool {
        if defaults.string(forKey: "shuffle") == nil { return true }
        return defaults.bool(forKey: "shuffle")
    }

    private func selectCurrentPlaylistRow() {
        guard let table = playlistTable else { return }
        let index: Int?
        if let url = playback.currentURL {
            index = tracks.firstIndex(of: url)
        } else if !order.isEmpty, tracks.indices.contains(order[safe: cursor] ?? -1) {
            index = order[cursor]
        } else {
            index = nil
        }
        if let index {
            table.selectRowIndexes(IndexSet(integer: index), byExtendingSelection: false)
            table.scrollRowToVisible(index)
        } else {
            table.deselectAll(nil)
        }
    }

    private func makeEQBandLabel(_ text: String, classic: Bool) -> NSView {
        if classic {
            let label = ClassicMenuLabel()
            label.stringValue = text
            label.font = ClassicTypography.geneva(ofSize: 16)
            label.usesCrispText = true
            label.textColor = ClassicColors.standard.bodyText
            label.lineBreakMode = .byClipping
            label.showsMarker = false
            label.heightAnchor.constraint(equalToConstant: 13).isActive = true
            return label
        }
        let field = NSTextField(labelWithString: text)
        field.font = .systemFont(ofSize: 10)
        field.textColor = .secondaryLabelColor
        field.alignment = .right
        field.translatesAutoresizingMaskIntoConstraints = false
        return field
    }

    private func makeLabel(_ text: String, classic: Bool, primary: Bool) -> LabelSurface {
        MarqueeLabel(text, classic: classic, primary: primary)
    }

    private func makeScrubber(classic: Bool) -> NSControl {
        if classic {
            return ClassicSlider()
        }
        let slider = NSSlider(value: 0, minValue: 0, maxValue: 1, target: nil, action: nil)
        slider.isContinuous = true
        slider.controlSize = .small
        slider.translatesAutoresizingMaskIntoConstraints = false
        slider.heightAnchor.constraint(equalToConstant: 16).isActive = true
        return slider
    }

    private func makeIconButton(symbol: String, tooltip: String, classic: Bool) -> NSButton {
        if classic {
            return ClassicIconButton(symbolName: symbol, toolTip: tooltip)
        }
        let button = NSButton(image: symbolImage(symbol), target: nil, action: nil)
        button.imagePosition = .imageOnly
        button.bezelStyle = .smallSquare
        button.controlSize = .small
        button.toolTip = tooltip
        button.translatesAutoresizingMaskIntoConstraints = false
        NSLayoutConstraint.activate([
            button.widthAnchor.constraint(equalToConstant: 24),
            button.heightAnchor.constraint(equalToConstant: 22),
        ])
        return button
    }

    private func symbolImage(_ name: String) -> NSImage {
        NSImage(systemSymbolName: name, accessibilityDescription: name) ?? NSImage()
    }

    public func numberOfRows(in tableView: NSTableView) -> Int {
        tracks.count
    }

    public func tableView(_ tableView: NSTableView, viewFor tableColumn: NSTableColumn?, row: Int) -> NSView? {
        let id = NSUserInterfaceItemIdentifier("trackCell")
        let cell: NSTableCellView
        let label: ClassicMenuLabel
        if let existing = tableView.makeView(withIdentifier: id, owner: nil) as? NSTableCellView,
           let existingLabel = existing.subviews.compactMap({ $0 as? ClassicMenuLabel }).first {
            cell = existing
            label = existingLabel
        } else {
            cell = NSTableCellView()
            cell.identifier = id
            label = ClassicMenuLabel()
            label.lineBreakMode = .byTruncatingTail
            cell.addSubview(label)
            NSLayoutConstraint.activate([
                label.leadingAnchor.constraint(equalTo: cell.leadingAnchor, constant: 0),
                label.trailingAnchor.constraint(equalTo: cell.trailingAnchor, constant: -2),
                label.topAnchor.constraint(equalTo: cell.topAnchor),
                label.bottomAnchor.constraint(equalTo: cell.bottomAnchor),
            ])
        }

        guard tracks.indices.contains(row) else { return cell }
        let url = tracks[row]
        let title = url.deletingPathExtension().lastPathComponent
        let selected = tableView.selectedRowIndexes.contains(row)
        let playing = playback.currentURL == url
        stylePlaylistLabel(label, title: title, selected: selected, playing: playing)
        return cell
    }

    public func tableView(_ tableView: NSTableView, rowViewForRow row: Int) -> NSTableRowView? {
        appearance == .classic ? ClassicMenuListRowView() : NSTableRowView()
    }

    public func tableViewSelectionDidChange(_ notification: Notification) {
        guard let table = playlistTable else { return }
        table.enumerateAvailableRowViews { rowView, row in
            guard let cell = rowView.view(atColumn: 0) as? NSTableCellView,
                  let label = cell.subviews.compactMap({ $0 as? ClassicMenuLabel }).first,
                  tracks.indices.contains(row) else { return }
            let title = tracks[row].deletingPathExtension().lastPathComponent
            let playing = playback.currentURL == tracks[row]
            stylePlaylistLabel(label, title: title, selected: rowView.isSelected, playing: playing)
        }
    }

    private func stylePlaylistLabel(_ field: ClassicMenuLabel, title: String, selected: Bool, playing: Bool) {
        _ = playing
        if appearance == .classic {
            field.font = ClassicTypography.charcoal(ofSize: BananaPlayerTypeTuning.playlistSize)
            field.letterSpacing = BananaPlayerTypeTuning.playlistTracking
            field.usesCrispText = false
            field.lineBreakMode = .byTruncatingTail
            field.stringValue = title
            field.textColor = selected
                ? ClassicColors.standard.selectedText
                : ClassicColors.standard.bodyText
            field.showsMarker = false
        } else {
            field.font = .systemFont(ofSize: 11)
            field.stringValue = title
            field.textColor = .labelColor
            field.showsMarker = false
        }
    }
}

/// Shared text surface for classic and current labels.
protocol LabelSurface: NSView {
    var stringValue: String { get set }
    /// When false, a truncated title sits at the start instead of scrolling.
    var isMarqueeEnabled: Bool { get set }
}

/// Single-line track title that marquees right → left when wider than its container.
private final class MarqueeLabel: NSView, LabelSurface {
    private let primaryLabel: NSTextField
    private let repeatLabel: NSTextField
    private var timer: Timer?
    private var offsetX: CGFloat = 0
    private var lastTick: Date?
    var isMarqueeEnabled = false {
        didSet {
            guard isMarqueeEnabled != oldValue else { return }
            if !isMarqueeEnabled {
                resetScroll()
            }
            syncScrolling()
        }
    }

    init(_ text: String, classic: Bool, primary: Bool) {
        primaryLabel = Self.makeField(text, classic: classic, primary: primary)
        repeatLabel = Self.makeField(text, classic: classic, primary: primary)
        super.init(frame: .zero)
        wantsLayer = true
        layer?.masksToBounds = true
        translatesAutoresizingMaskIntoConstraints = false
        primaryLabel.translatesAutoresizingMaskIntoConstraints = true
        repeatLabel.translatesAutoresizingMaskIntoConstraints = true
        addSubview(primaryLabel)
        addSubview(repeatLabel)
        setContentHuggingPriority(.defaultLow, for: .horizontal)
        setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        setContentHuggingPriority(.required, for: .vertical)
        setContentCompressionResistancePriority(.required, for: .vertical)
    }

    private static func makeField(_ text: String, classic: Bool, primary: Bool) -> NSTextField {
        if classic {
            let field = ClassicLabel(text)
            field.lineBreakMode = .byClipping
            field.maximumNumberOfLines = 1
            field.usesSingleLineMode = true
            if !primary {
                field.textColor = ClassicColors.standard.bodyText.withAlphaComponent(0.75)
            }
            return field
        }
        let field = NSTextField(labelWithString: text)
        field.isEditable = false
        field.isSelectable = false
        field.isBezeled = false
        field.isBordered = false
        field.drawsBackground = false
        field.lineBreakMode = .byClipping
        field.maximumNumberOfLines = 1
        field.usesSingleLineMode = true
        field.font = primary ? .systemFont(ofSize: 12, weight: .semibold) : .systemFont(ofSize: 10)
        field.textColor = primary ? .labelColor : .secondaryLabelColor
        return field
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    deinit {
        timer?.invalidate()
    }

    var stringValue: String {
        get { primaryLabel.stringValue }
        set {
            guard newValue != primaryLabel.stringValue else { return }
            primaryLabel.stringValue = newValue
            repeatLabel.stringValue = newValue
            resetScroll()
            needsLayout = true
        }
    }

    override var intrinsicContentSize: NSSize {
        NSSize(width: NSView.noIntrinsicMetric, height: max(1, primaryLabel.intrinsicContentSize.height))
    }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        if window == nil {
            stopTimer()
        } else {
            needsLayout = true
        }
    }

    override func layout() {
        super.layout()
        positionLabels()
        syncScrolling()
    }

    private func textWidth() -> CGFloat {
        ceil(primaryLabel.sizeThatFits(NSSize(width: CGFloat.greatestFiniteMagnitude, height: bounds.height)).width)
    }

    private func cycleWidth() -> CGFloat {
        textWidth() + TrackTitleMarqueeConfig.loopGap
    }

    private func needsMarquee() -> Bool {
        isMarqueeEnabled && textWidth() - bounds.width > 0.5
    }

    private func positionLabels() {
        let height = max(bounds.height, primaryLabel.intrinsicContentSize.height)
        let width = max(textWidth(), 1)
        let scrolling = needsMarquee()
        primaryLabel.frame = CGRect(x: scrolling ? offsetX : 0, y: 0, width: width, height: height)
        if scrolling {
            repeatLabel.isHidden = false
            repeatLabel.frame = CGRect(
                x: offsetX + cycleWidth(),
                y: 0,
                width: width,
                height: height
            )
        } else {
            repeatLabel.isHidden = true
        }
    }

    private func resetScroll() {
        offsetX = 0
        lastTick = nil
        positionLabels()
    }

    private func syncScrolling() {
        if needsMarquee() {
            startTimer()
        } else {
            offsetX = 0
            stopTimer()
            positionLabels()
        }
    }

    private func startTimer() {
        guard timer == nil else { return }
        let timer = Timer(timeInterval: 1.0 / 30.0, repeats: true) { [weak self] _ in
            self?.tick()
        }
        RunLoop.main.add(timer, forMode: .common)
        self.timer = timer
    }

    private func stopTimer() {
        timer?.invalidate()
        timer = nil
        lastTick = nil
    }

    private func tick() {
        guard needsMarquee() else {
            offsetX = 0
            stopTimer()
            positionLabels()
            return
        }

        let now = Date()
        let dt: CGFloat
        if let lastTick {
            dt = CGFloat(now.timeIntervalSince(lastTick))
        } else {
            dt = 1.0 / 30.0
        }
        lastTick = now

        offsetX -= TrackTitleMarqueeConfig.pointsPerSecond * dt
        let cycle = cycleWidth()
        // Wrap seamlessly — never jump back to a static start.
        while offsetX <= -cycle {
            offsetX += cycle
        }
        positionLabels()
    }
}

private extension Array {
    subscript(safe index: Int) -> Element? {
        guard indices.contains(index) else { return nil }
        return self[index]
    }
}
