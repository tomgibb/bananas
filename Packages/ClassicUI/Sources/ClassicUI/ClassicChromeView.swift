import AppKit

/// Hosts a Classic title bar above an ordinary AppKit body view.
public final class ClassicChromeView: NSView {
    public let titleBar: ClassicTitleBarView
    public let bodyView: ClassicBodyView
    public let growBox: ClassicGrowBoxView
    public var appearanceTokens: ClassicAppearance {
        didSet {
            titleBar.appearanceTokens = appearanceTokens
            bodyView.appearanceTokens = appearanceTokens
            growBox.appearanceTokens = appearanceTokens
            titleHeightConstraint.constant = appearanceTokens.metrics.titleBarHeight
            growSizeConstraint.constant = appearanceTokens.metrics.growBoxSize
            needsDisplay = true
        }
    }

    private let titleHeightConstraint: NSLayoutConstraint
    private let growSizeConstraint: NSLayoutConstraint

    public var shadedHeight: CGFloat {
        appearanceTokens.metrics.shadedWindowHeight
    }

    public init(title: String, appearance: ClassicAppearance = .standard) {
        self.appearanceTokens = appearance
        let titleBar = ClassicTitleBarView(title: title, appearance: appearance)
        let bodyView = ClassicBodyView(appearance: appearance)
        let growBox = ClassicGrowBoxView(appearance: appearance)
        self.titleBar = titleBar
        self.bodyView = bodyView
        self.growBox = growBox
        self.titleHeightConstraint = titleBar.heightAnchor.constraint(equalToConstant: appearance.metrics.titleBarHeight)
        self.growSizeConstraint = growBox.widthAnchor.constraint(equalToConstant: appearance.metrics.growBoxSize)
        super.init(frame: .zero)
        wantsLayer = false

        bodyView.translatesAutoresizingMaskIntoConstraints = false
        titleBar.translatesAutoresizingMaskIntoConstraints = false
        growBox.translatesAutoresizingMaskIntoConstraints = false
        addSubview(titleBar)
        addSubview(bodyView)
        addSubview(growBox)

        let border = appearance.metrics.windowBorderWidth
        let frameWidth = appearance.metrics.windowFrameWidth

        NSLayoutConstraint.activate([
            titleBar.leadingAnchor.constraint(equalTo: leadingAnchor, constant: border),
            titleBar.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -border),
            titleBar.topAnchor.constraint(equalTo: topAnchor, constant: border),
            titleHeightConstraint,

            bodyView.leadingAnchor.constraint(equalTo: leadingAnchor, constant: frameWidth),
            bodyView.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -frameWidth),
            bodyView.topAnchor.constraint(equalTo: titleBar.bottomAnchor),
            bodyView.bottomAnchor.constraint(equalTo: bottomAnchor, constant: -frameWidth),

            growBox.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -border),
            growBox.bottomAnchor.constraint(equalTo: bottomAnchor, constant: -border),
            growSizeConstraint,
            growBox.heightAnchor.constraint(equalTo: growBox.widthAnchor),
        ])
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    deinit {
        NotificationCenter.default.removeObserver(self)
    }

    public override var isOpaque: Bool { true }

    public override func draw(_ dirtyRect: NSRect) {
        ClassicBezel.drawWindowFrame(
            in: bounds,
            flipped: isFlipped,
            colors: appearanceTokens.colors
        )
    }

    public override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        NotificationCenter.default.removeObserver(self)
        if let window {
            let center = NotificationCenter.default
            center.addObserver(
                self,
                selector: #selector(windowKeyStatusChanged),
                name: NSWindow.didBecomeKeyNotification,
                object: window
            )
            center.addObserver(
                self,
                selector: #selector(windowKeyStatusChanged),
                name: NSWindow.didResignKeyNotification,
                object: window
            )
            if !window.title.isEmpty {
                titleBar.title = window.title
            }
        }
        titleBar.needsDisplay = true
        bodyView.needsDisplay = true
        growBox.needsDisplay = true
    }

    @objc private func windowKeyStatusChanged(_ notification: Notification) {
        titleBar.needsDisplay = true
        growBox.needsDisplay = true
        needsDisplay = true
    }
}

public final class ClassicBodyView: NSView {
    public var appearanceTokens: ClassicAppearance {
        didSet { needsDisplay = true }
    }

    public init(appearance: ClassicAppearance = .standard) {
        self.appearanceTokens = appearance
        super.init(frame: .zero)
        wantsLayer = false
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    public override var isOpaque: Bool { true }

    public override func draw(_ dirtyRect: NSRect) {
        appearanceTokens.colors.windowBackground.setFill()
        bounds.fill()
    }
}

public final class ClassicGrowBoxView: NSView {
    public var appearanceTokens: ClassicAppearance {
        didSet { needsDisplay = true }
    }

    public override var isFlipped: Bool { true }
    public override var isOpaque: Bool { true }

    public init(appearance: ClassicAppearance = .standard) {
        self.appearanceTokens = appearance
        super.init(frame: .zero)
        wantsLayer = false
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    public override func draw(_ dirtyRect: NSRect) {
        ClassicBezel.drawGrowBox(in: bounds, flipped: isFlipped, colors: appearanceTokens.colors)
    }

    public override func mouseDown(with event: NSEvent) {
        guard let window, !((window as? ClassicWindow)?.isShaded ?? false) else { return }
        let startScreen = window.convertToScreen(NSRect(origin: event.locationInWindow, size: .zero)).origin
        let startFrame = window.frame
        while let next = window.nextEvent(
            matching: [.leftMouseUp, .leftMouseDragged],
            until: .distantFuture,
            inMode: .eventTracking,
            dequeue: true
        ) {
            if next.type == .leftMouseUp { break }
            let now = window.convertToScreen(NSRect(origin: next.locationInWindow, size: .zero)).origin
            let deltaX = now.x - startScreen.x
            let deltaY = now.y - startScreen.y
            var frame = startFrame
            frame.size.width = max(window.minSize.width, startFrame.width + deltaX)
            frame.size.height = max(window.minSize.height, startFrame.height - deltaY)
            frame.origin.y = startFrame.origin.y + startFrame.height - frame.size.height
            window.setFrame(frame, display: true)
        }
    }
}
