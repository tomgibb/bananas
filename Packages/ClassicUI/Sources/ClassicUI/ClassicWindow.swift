import AppKit

/// Borderless `NSWindow` with Platinum chrome drawn in the content view.
/// Close, zoom, and collapse are Classic widgets — not traffic lights.
public final class ClassicWindow: NSWindow {
    public let chrome: ClassicChromeView
    public private(set) var isShaded = false

    /// When set, grow-box and zoom keep the body at this aspect (width:height of the body).
    public var bodyAspectRatio: NSSize? {
        didSet { chrome.growBox.bodyAspectRatio = bodyAspectRatio }
    }

    /// When this returns `true`, the collapse widget skips windowshade.
    public var onCollapse: (() -> Bool)?

    /// Fixed-size windows drop the grow box and zoom box, and ignore `zoom(_:)`.
    /// Collapse stays — Platinum kept it on windows that could not be resized.
    public var isUserResizable = true {
        didSet {
            chrome.showsGrowBox = isUserResizable
            chrome.titleBar.showsZoomWidget = isUserResizable
        }
    }

    private var unshadedFrame: NSRect?
    private var userFrameBeforeZoom: NSRect?
    private var isZoomedOut = false
    private var classicFieldEditor: ClassicTextView?
    private var minSizeBeforeShade: NSSize?

    public var appearanceTokens: ClassicAppearance {
        get { chrome.appearanceTokens }
        set {
            chrome.appearanceTokens = newValue
            backgroundColor = newValue.colors.windowBackground
        }
    }

    public var bodyView: NSView { chrome.bodyView }

    public convenience init(
        title: String,
        contentSize: NSSize,
        appearance: ClassicAppearance = .standard
    ) {
        let chromeHeight = appearance.metrics.titleBarHeight + appearance.metrics.windowFrameWidth
        let contentRect = NSRect(
            origin: .zero,
            size: NSSize(width: contentSize.width, height: contentSize.height + chromeHeight)
        )
        self.init(
            contentRect: contentRect,
            styleMask: [.borderless, .miniaturizable],
            backing: .buffered,
            defer: false,
            appearance: appearance
        )
        self.title = title
    }

    public init(
        contentRect: NSRect,
        styleMask style: NSWindow.StyleMask,
        backing backingStoreType: NSWindow.BackingStoreType,
        defer flag: Bool,
        appearance: ClassicAppearance
    ) {
        let chrome = ClassicChromeView(title: "", appearance: appearance)
        self.chrome = chrome
        super.init(contentRect: contentRect, styleMask: style, backing: backingStoreType, defer: flag)
        applyClassicChrome(appearance: appearance)
        contentView = chrome
        squareCorners()
    }

    public override var canBecomeKey: Bool { true }
    public override var canBecomeMain: Bool { true }

    public override var title: String {
        get { super.title }
        set {
            super.title = newValue
            chrome.titleBar.title = newValue
        }
    }

    public var titleIcon: NSImage? {
        get { chrome.titleBar.titleIcon }
        set { chrome.titleBar.titleIcon = newValue }
    }

    public var titleIconInitials: String {
        get { chrome.titleBar.titleIconInitials }
        set { chrome.titleBar.titleIconInitials = newValue }
    }

    public override func sendEvent(_ event: NSEvent) {
        if event.type == .leftMouseDown, !isKeyWindow {
            makeKeyAndOrderFront(nil)
        }
        super.sendEvent(event)
    }

    /// Field editors for Classic text fields draw without font smoothing.
    /// Secure fields must keep AppKit’s secure editor so passwords stay masked.
    public override func fieldEditor(_ createFlag: Bool, for object: Any?) -> NSText? {
        if object is ClassicSecureTextField {
            return super.fieldEditor(createFlag, for: object)
        }
        if object is ClassicTextField {
            if classicFieldEditor == nil, createFlag {
                let editor = ClassicTextView(frame: .zero)
                editor.isFieldEditor = true
                classicFieldEditor = editor
            }
            return classicFieldEditor
        }
        return super.fieldEditor(createFlag, for: object)
    }

    public override func performClose(_ sender: Any?) {
        close()
    }

    /// Borderless chrome has no `.closable` bit; enable File → Close / ⌘W anyway.
    public override func validateUserInterfaceItem(_ item: any NSValidatedUserInterfaceItem) -> Bool {
        if item.action == #selector(performClose(_:)) {
            return true
        }
        return super.validateUserInterfaceItem(item)
    }

    public override func zoom(_ sender: Any?) {
        guard isUserResizable else { return }
        if isShaded {
            toggleWindowShade()
        }
        guard let screen else { return }
        if isZoomedOut, let userFrameBeforeZoom {
            setFrame(userFrameBeforeZoom, display: true)
            isZoomedOut = false
            self.userFrameBeforeZoom = nil
            return
        }
        userFrameBeforeZoom = frame
        isZoomedOut = true
        if let ratio = bodyAspectRatio, ratio.width > 0, ratio.height > 0 {
            setFrame(Self.largestAspectFitting(ratio, in: screen.visibleFrame, minSize: minSize), display: true)
        } else {
            var frame = screen.visibleFrame
            let width = min(max(frame.width, minSize.width), maxSize.width)
            let height = min(max(frame.height, minSize.height), maxSize.height)
            frame.origin.y += frame.height - height
            frame.size = NSSize(width: width, height: height)
            setFrame(frame, display: true)
        }
    }

    /// Largest frame whose body matches `ratio`, fitting inside `visible`, above `minSize`.
    public static func largestAspectFitting(
        _ ratio: NSSize,
        in visible: NSRect,
        minSize: NSSize
    ) -> NSRect {
        let chrome = ClassicMetrics.standard.chromeHeight
        let maxBodyW = visible.width
        let maxBodyH = max(1, visible.height - chrome)
        let sideByWidth = maxBodyW
        let sideByHeight = maxBodyH * (ratio.width / ratio.height)
        var bodyW = min(sideByWidth, sideByHeight)
        var bodyH = bodyW * (ratio.height / ratio.width)
        let minBodyW = minSize.width
        let minBodyH = max(1, minSize.height - chrome)
        bodyW = max(bodyW, minBodyW)
        bodyH = max(bodyH, minBodyH)
        // Re-lock after min clamp.
        if ratio.width == ratio.height {
            let side = max(bodyW, bodyH)
            bodyW = side
            bodyH = side
        }
        let frameW = bodyW
        let frameH = bodyH + chrome
        return NSRect(
            x: visible.midX - frameW / 2,
            y: visible.midY - frameH / 2,
            width: frameW,
            height: frameH
        )
    }

    @objc public func toggleWindowShade() {
        if onCollapse?() == true { return }
        if isShaded {
            chrome.setShaded(false)
            if let unshadedFrame {
                setFrame(unshadedFrame, display: true)
            }
            isShaded = false
            self.unshadedFrame = nil
            if let minSizeBeforeShade {
                minSize = minSizeBeforeShade
                self.minSizeBeforeShade = nil
            } else {
                minSize = NSSize(width: 180, height: 80)
            }
            return
        }

        unshadedFrame = frame
        minSizeBeforeShade = minSize
        chrome.setShaded(true)
        var shaded = frame
        let height = chrome.shadedHeight
        shaded.origin.y += shaded.height - height
        shaded.size.height = height
        isShaded = true
        minSize = NSSize(width: 180, height: height)
        setFrame(shaded, display: true)
    }

    private func applyClassicChrome(appearance: ClassicAppearance) {
        isOpaque = true
        hasShadow = true
        isReleasedWhenClosed = false
        isMovable = true
        isMovableByWindowBackground = false
        isExcludedFromWindowsMenu = false
        collectionBehavior = [.managed, .participatesInCycle, .fullScreenNone]
        backgroundColor = appearance.colors.windowBackground
        minSize = NSSize(width: 180, height: 80)
        hidesOnDeactivate = false
        hideNativeButtons()
    }

    private func hideNativeButtons() {
        standardWindowButton(.closeButton)?.isHidden = true
        standardWindowButton(.miniaturizeButton)?.isHidden = true
        standardWindowButton(.zoomButton)?.isHidden = true
        standardWindowButton(.toolbarButton)?.isHidden = true
        standardWindowButton(.documentIconButton)?.isHidden = true
    }

    private func squareCorners() {
        contentView?.wantsLayer = false
        if let frameView = contentView?.superview {
            frameView.wantsLayer = true
            frameView.layer?.cornerRadius = 0
            frameView.layer?.masksToBounds = false
        }
    }
}

public final class ClassicWindowController: NSWindowController, NSWindowDelegate {
    public var classicWindow: ClassicWindow {
        guard let window = window as? ClassicWindow else {
            preconditionFailure("ClassicWindowController requires a ClassicWindow")
        }
        return window
    }

    public var bodyView: NSView { classicWindow.bodyView }

    public convenience init(
        title: String,
        contentSize: NSSize = NSSize(width: 420, height: 320),
        appearance: ClassicAppearance = .standard
    ) {
        let window = ClassicWindow(title: title, contentSize: contentSize, appearance: appearance)
        self.init(window: window)
        window.delegate = self
        window.setContentSize(NSSize(
            width: contentSize.width,
            height: contentSize.height + appearance.metrics.titleBarHeight + appearance.metrics.windowFrameWidth
        ))
        window.center()
    }

    public func windowDidBecomeKey(_ notification: Notification) {
        classicWindow.chrome.titleBar.needsDisplay = true
        classicWindow.chrome.needsDisplay = true
    }

    public func windowDidResignKey(_ notification: Notification) {
        classicWindow.chrome.titleBar.needsDisplay = true
        classicWindow.chrome.needsDisplay = true
    }
}
