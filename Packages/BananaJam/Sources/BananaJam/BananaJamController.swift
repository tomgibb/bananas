import AppKit
import AppPlugins
import ChatCore

/// Hosts the scaled BananaJam faceplate canvas inside the plugin window body.
public final class BananaJamController: NSViewController, PluginContentControlling {
    private static let instrumentStateKey = "instrumentState"

    private var appearance: Appearance
    private let defaults: PluginDefaults

    private var canvasView: BananaJamCanvasView?
    private let engine = BananaJamEngine()
    private var playheadTimer: Timer?
    private var persistWork: DispatchWorkItem?

    public init(appearance: Appearance, defaults: PluginDefaults) {
        self.appearance = appearance
        self.defaults = defaults
        super.init(nibName: nil, bundle: nil)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    deinit {
        persistWork?.cancel()
        playheadTimer?.invalidate()
        engine.stop()
    }

    public override func loadView() {
        view = NSView(frame: NSRect(x: 0, y: 0, width: 759, height: 518))
        view.wantsLayer = true
        view.layer?.backgroundColor = NSColor.black.cgColor
    }

    public override func viewDidLoad() {
        super.viewDidLoad()
        rebuild()
    }

    public override func viewDidAppear() {
        super.viewDidAppear()
        view.window?.makeFirstResponder(canvasView)
        engine.start()
        if let canvas = canvasView {
            engine.apply(canvas.instrumentState)
        }
        startPlayheadTimer()
    }

    public override func viewWillDisappear() {
        super.viewWillDisappear()
        playheadTimer?.invalidate()
        playheadTimer = nil
        persistNow()
        engine.stop()
    }

    public func applyAppearance(_ appearance: Appearance) {
        self.appearance = appearance
        view.layer?.backgroundColor = NSColor.black.cgColor
    }

    private func rebuild() {
        view.subviews.forEach { $0.removeFromSuperview() }
        canvasView = nil

        let canvas = BananaJamCanvasView(faceplate: BananaJamAssets.faceplate)
        // Load before wiring the change callback so restore doesn't write-through.
        canvas.instrumentState = loadState()
        canvas.onInstrumentChange = { [weak self] state in
            guard let self else { return }
            self.engine.apply(state)
            if let note = state.pressedKeyIndex {
                self.engine.noteOn(note)
            } else {
                self.engine.noteOff()
            }
            self.schedulePersist(state)
        }
        canvas.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(canvas)
        canvasView = canvas

        NSLayoutConstraint.activate([
            canvas.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            canvas.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            canvas.topAnchor.constraint(equalTo: view.topAnchor),
            canvas.bottomAnchor.constraint(equalTo: view.bottomAnchor),
        ])

        engine.apply(canvas.instrumentState)
    }

    private func startPlayheadTimer() {
        playheadTimer?.invalidate()
        playheadTimer = Timer.scheduledTimer(withTimeInterval: 1.0 / 30.0, repeats: true) { [weak self] _ in
            self?.syncPlayhead()
        }
    }

    private func syncPlayhead() {
        guard let canvas = canvasView else { return }
        let step = engine.currentPlayheadStep()
        canvas.setPlayheadStep(step >= 0 ? step : nil)
    }

    // MARK: - Persistence

    private func loadState() -> BananaJamState {
        guard let raw = defaults.string(forKey: Self.instrumentStateKey),
              let data = raw.data(using: .utf8),
              var state = try? JSONDecoder().decode(BananaJamState.self, from: data)
        else {
            return Self.demoState()
        }
        // Always reopen silent; pattern/controls restore.
        state.isPlaying = false
        state.pressedKeyIndex = nil
        state.playheadStep = nil
        return state
    }

    private static func demoState() -> BananaJamState {
        var state = BananaJamState.default
        state.lanes[0].paintSound = .a
        state.lanes[0].steps[0] = .a
        state.lanes[0].steps[4] = .a
        state.lanes[0].steps[8] = .b
        state.lanes[0].steps[12] = .a
        state.lanes[1].paintSound = .b
        state.lanes[1].steps[4] = .b
        state.lanes[1].steps[12] = .a
        state.lanes[2].steps[0] = .a
        state.lanes[2].steps[2] = .a
        state.lanes[2].steps[4] = .b
        state.lanes[2].steps[6] = .a
        state.lanes[2].steps[8] = .a
        state.lanes[2].steps[10] = .b
        state.lanes[2].steps[12] = .a
        state.lanes[2].steps[14] = .a
        state.lanes[3].steps[14] = .b
        return state
    }

    private func schedulePersist(_ state: BananaJamState) {
        persistWork?.cancel()
        let work = DispatchWorkItem { [weak self] in
            self?.writeState(state)
        }
        persistWork = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.35, execute: work)
    }

    private func persistNow() {
        persistWork?.cancel()
        guard let state = canvasView?.instrumentState else { return }
        writeState(state)
    }

    private func writeState(_ state: BananaJamState) {
        guard let data = try? JSONEncoder().encode(state),
              let raw = String(data: data, encoding: .utf8)
        else { return }
        defaults.set(raw, forKey: Self.instrumentStateKey)
    }
}
