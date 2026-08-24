import AppKit

/// Borderless `NSWindow` with Platinum chrome drawn in the content view.
/// Close, zoom, and collapse are Classic widgets — not traffic lights.
public final class ClassicWindow: NSWindow {
    public let chrome: ClassicChromeView
    public private(set) var isShaded = false

    private var unshadedFrame: NSRect?
    private var userFrameBeforeZoom: NSRect?
    private var isZoomedOut = false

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

    public override func sendEvent(_ event: NSEvent) {
        if event.type == .leftMouseDown, !isKeyWindow {
            chrome.titleBar.swallowWidgetOnThisClick = true
        }
        super.sendEvent(event)
    }

    public override func performClose(_ sender: Any?) {
        close()
    }

    public override func zoom(_ sender: Any?) {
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
        setFrame(screen.visibleFrame, display: true)
    }

    @objc public func toggleWindowShade() {
        if isShaded {
            chrome.bodyView.isHidden = false
            chrome.growBox.isHidden = false
            if let unshadedFrame {
                setFrame(unshadedFrame, display: true)
            }
            isShaded = false
            self.unshadedFrame = nil
            minSize = NSSize(width: 180, height: 80)
            return
        }

        unshadedFrame = frame
        chrome.bodyView.isHidden = true
        chrome.growBox.isHidden = true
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
