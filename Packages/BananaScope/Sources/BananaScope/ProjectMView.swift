import AppKit
import AppPlugins
import OpenGL
import ProjectM

/// OpenGL-backed MilkDrop / projectM surface.
final class ProjectMView: NSOpenGLView {
    var onDoubleClick: (() -> Void)?
    var onMouseActivity: (() -> Void)?
    var syncToMusic = false
    /// Last preset filename (with or without `.milk`) to restore on start.
    var preferredPresetName: String?
    /// Absolute path of a previously resolved CotC (or other) `.milk` file.
    var preferredPresetFilePath: String?

    private var engine: ProjectMEngine?
    private var displayLink: CVDisplayLink?
    private var tracking: NSTrackingArea?
    /// Coalesce CVDisplayLink callbacks so the main queue can't back up with renders.
    private var renderQueued = false
    /// When true, skip OpenGL work (e.g. while a popup menu needs the main thread).
    private var renderingSuspended = false

    var onPresetChanged: (() -> Void)?

    override var acceptsFirstResponder: Bool { true }
    override var isOpaque: Bool { true }

    override init(frame frameRect: NSRect) {
        let attrs: [NSOpenGLPixelFormatAttribute] = [
            UInt32(NSOpenGLPFADoubleBuffer),
            UInt32(NSOpenGLPFAColorSize), 24,
            UInt32(NSOpenGLPFAAlphaSize), 8,
            UInt32(NSOpenGLPFADepthSize), 16,
            UInt32(NSOpenGLPFAOpenGLProfile),
            UInt32(NSOpenGLProfileVersion3_2Core),
            0,
        ]
        let format = NSOpenGLPixelFormat(attributes: attrs)!
        super.init(frame: frameRect, pixelFormat: format)!
        wantsBestResolutionOpenGLSurface = true
        openGLContext?.setValues([1] as [GLint], for: .swapInterval)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    deinit {
        stop()
    }

    func start() {
        guard engine == nil else {
            resume()
            return
        }
        openGLContext?.makeCurrentContext()
        guard let engine = ProjectMEngine() else {
            NSLog("BananaScope: projectM create failed (OpenGL context?)")
            return
        }
        if let textures = Bundle.module.url(forResource: "textures", withExtension: nil, subdirectory: "MilkDrop")?.path {
            engine.setTextureSearchPaths([textures])
        }
        self.engine = engine
        var loaded = false
        if let path = preferredPresetFilePath,
           FileManager.default.fileExists(atPath: path)
        {
            engine.loadPresetFile(at: path, smoothTransition: false)
            loaded = true
            NSLog("BananaScope: loaded MilkDrop preset file")
        } else if let name = preferredPresetName, !name.isEmpty {
            // Legacy: small bundled playlist folder (may be empty — .keep only).
            if let presets = Bundle.module.url(forResource: "presets", withExtension: nil, subdirectory: "MilkDrop")?.path {
                loaded = engine.loadPlaylist(from: presets, preferredPresetName: name) > 0
            }
        }
        if !loaded {
            // No .milk on disk yet (CotC downloads on demand). Keep the engine alive but
            // leave the playlist disconnected so projectM cannot abort on auto-advance.
            NSLog("BananaScope: MilkDrop started with no local presets — open Presets… to download one")
        }
        resizeEngine()
        startDisplayLink()
        onPresetChanged?()
    }

    func stop() {
        stopDisplayLink()
        engine = nil
    }

    func pause() {
        stopDisplayLink()
        isHidden = true
        renderingSuspended = false
    }

    func resume() {
        isHidden = false
        renderingSuspended = false
        if engine == nil {
            start()
        } else {
            startDisplayLink()
        }
    }

    /// Freeze OpenGL without hiding — used while chrome menus are open.
    func setRenderingSuspended(_ suspended: Bool) {
        renderingSuspended = suspended
        if suspended {
            renderQueued = false
        }
    }

    func playNext() {
        engine?.playNext(hardCut: false)
        onPresetChanged?()
    }

    func playPrevious() {
        engine?.playPrevious(hardCut: false)
        onPresetChanged?()
    }

    func playPreset(named name: String) {
        preferredPresetName = name
        if let engine {
            _ = engine.playPreset(named: name)
            onPresetChanged?()
        }
    }

    func loadPresetFile(at path: String, displayName: String? = nil) {
        preferredPresetFilePath = path
        if let displayName {
            preferredPresetName = displayName
        } else {
            preferredPresetName = ProjectMEngine.displayName(forPath: path)
        }
        if let engine {
            engine.loadPresetFile(at: path, smoothTransition: false)
            onPresetChanged?()
        } else {
            start()
        }
    }

    var currentPresetName: String {
        if let engine {
            let name = engine.currentPresetName
            if name != "—" { return name }
        }
        return preferredPresetName
            ?? "MilkDrop"
    }

    override func prepareOpenGL() {
        super.prepareOpenGL()
        openGLContext?.makeCurrentContext()
    }

    override func reshape() {
        super.reshape()
        resizeEngine()
    }

    override func draw(_ dirtyRect: NSRect) {
        if !renderingSuspended {
            renderFrame()
        }
    }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        updateTracking()
        if window != nil, !isHidden {
            resume()
        } else {
            stopDisplayLink()
        }
    }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        updateTracking()
    }

    override func mouseDown(with event: NSEvent) {
        if event.clickCount == 2 {
            onDoubleClick?()
        }
        onMouseActivity?()
        super.mouseDown(with: event)
    }

    override func mouseMoved(with event: NSEvent) {
        onMouseActivity?()
        super.mouseMoved(with: event)
    }

    override func mouseEntered(with event: NSEvent) {
        onMouseActivity?()
        super.mouseEntered(with: event)
    }

    // MARK: - Private

    private func resizeEngine() {
        guard let engine else { return }
        openGLContext?.makeCurrentContext()
        let size = convertToBacking(bounds).size
        engine.resize(width: Int(size.width.rounded()), height: Int(size.height.rounded()))
    }

    private func enqueueRender() {
        guard !renderingSuspended else { return }
        if renderQueued { return }
        renderQueued = true
        DispatchQueue.main.async { [weak self] in
            guard let self else { return }
            self.renderQueued = false
            self.renderFrame()
        }
    }

    private func renderFrame() {
        guard !renderingSuspended else { return }
        guard let engine, let context = openGLContext else { return }
        context.makeCurrentContext()
        if syncToMusic {
            let pcm = AudioSpectrumBus.shared.drainPCM()
            if !pcm.isEmpty {
                engine.addPCM(pcm)
            }
        } else {
            // Idle motion: soft synthetic tone so the preset still breathes.
            let t = Float(CACurrentMediaTime())
            var idle = [Float](repeating: 0, count: 512)
            for i in 0..<idle.count {
                idle[i] = 0.15 * sin(t * 8 + Float(i) * 0.04)
            }
            engine.addPCM(idle)
        }
        engine.render()
        context.flushBuffer()
    }

    private func startDisplayLink() {
        stopDisplayLink()
        var link: CVDisplayLink?
        CVDisplayLinkCreateWithActiveCGDisplays(&link)
        guard let link else { return }
        displayLink = link
        let callback: CVDisplayLinkOutputCallback = { _, _, _, _, _, userInfo in
            guard let userInfo else { return kCVReturnSuccess }
            let view = Unmanaged<ProjectMView>.fromOpaque(userInfo).takeUnretainedValue()
            view.enqueueRender()
            return kCVReturnSuccess
        }
        let pointer = Unmanaged.passUnretained(self).toOpaque()
        CVDisplayLinkSetOutputCallback(link, callback, pointer)
        CVDisplayLinkStart(link)
    }

    private func stopDisplayLink() {
        if let displayLink {
            CVDisplayLinkStop(displayLink)
        }
        displayLink = nil
        renderQueued = false
    }

    private func updateTracking() {
        if let tracking {
            removeTrackingArea(tracking)
        }
        let area = NSTrackingArea(
            rect: bounds,
            options: [.activeInKeyWindow, .mouseMoved, .mouseEnteredAndExited, .inVisibleRect],
            owner: self,
            userInfo: nil
        )
        addTrackingArea(area)
        tracking = area
    }
}
