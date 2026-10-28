import AppKit
import ChatCore
import ClassicUI

/// Hosts a persistent content view in either a native window or Classic chrome.
final class AppWindowController: NSWindowController, NSWindowDelegate {
    let content: NSView
    private(set) var appearance: Appearance
    var onDidClose: (() -> Void)?
    /// Fired when this window becomes key.
    var onDidBecomeKey: (() -> Void)?
    /// Fired after the window frame changes (move/resize), including Classic grow-box drags.
    var onFrameChanged: (() -> Void)?
    /// When true, resize/move callbacks are ignored (programmatic frame setup).
    var suppressFrameCallbacks = false
    /// When set, Classic collapse calls this instead of windowshade if it returns `true`.
    var onCollapse: (() -> Bool)? {
        didSet { applyCollapseHook() }
    }

    private var isRestyling = false
    private let minContentSize: NSSize
    private let contentAspectRatio: NSSize?
    private let isResizable: Bool
    private var storedFrameAutosaveName: String?
    private var titleAvatarImage: NSImage?
    private var titleAvatarInitials = ""
    private var titleAvatarAccessory: NSTitlebarAccessoryViewController?

    init(
        title: String,
        content: NSView,
        appearance: Appearance,
        contentSize: NSSize,
        minSize: NSSize,
        contentAspectRatio: NSSize? = nil,
        isResizable: Bool = true
    ) {
        self.content = content
        self.appearance = appearance
        self.minContentSize = minSize
        self.contentAspectRatio = contentAspectRatio
        self.isResizable = isResizable
        let window = AppWindowController.makeWindow(
            title: title,
            content: content,
            appearance: appearance,
            contentSize: contentSize,
            minSize: minSize,
            contentAspectRatio: contentAspectRatio,
            isResizable: isResizable
        )
        super.init(window: window)
        window.delegate = self
        window.isReleasedWhenClosed = false
    }

    /// Snap restored frames back to the requested body aspect (e.g. square).
    func snapBodyToAspectRatioIfNeeded() {
        guard let ratio = contentAspectRatio, ratio.width > 0, ratio.height > 0 else { return }
        guard let body = bodySize() else { return }
        let targetHeight = body.width * (ratio.height / ratio.width)
        if abs(body.height - targetHeight) < 1 { return }
        setBodySize(NSSize(width: body.width, height: targetHeight))
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    func applyAppearance(_ appearance: Appearance) {
        guard appearance != self.appearance, let oldWindow = window else { return }
        let title = oldWindow.title
        let wasKey = oldWindow.isKeyWindow
        let wasVisible = oldWindow.isVisible
        let topLeft = NSPoint(x: oldWindow.frame.minX, y: oldWindow.frame.maxY)
        let contentSize = content.bounds.size == .zero
            ? oldWindow.contentLayoutRect.size
            : content.bounds.size

        isRestyling = true
        content.removeFromSuperview()
        oldWindow.delegate = nil
        oldWindow.orderOut(nil)

        let newWindow = AppWindowController.makeWindow(
            title: title,
            content: content,
            appearance: appearance,
            contentSize: contentSize,
            minSize: minContentSize,
            contentAspectRatio: contentAspectRatio,
            isResizable: isResizable
        )
        newWindow.delegate = self
        newWindow.isReleasedWhenClosed = false
        if let name = storedFrameAutosaveName {
            newWindow.setFrameAutosaveName(name)
        }
        var frame = newWindow.frame
        frame.origin = NSPoint(x: topLeft.x, y: topLeft.y - frame.height)
        newWindow.setFrame(frame, display: true)
        self.window = newWindow
        self.appearance = appearance

        if wasVisible {
            if wasKey {
                newWindow.makeKeyAndOrderFront(nil)
            } else {
                newWindow.orderFront(nil)
            }
        }
        oldWindow.close()
        isRestyling = false
        applyTitleAvatar()
        applyCollapseHook()
    }

    func setTitleAvatar(image: NSImage?, initials: String) {
        titleAvatarImage = image
        titleAvatarInitials = initials
        applyTitleAvatar()
    }

    func setFrameAutosaveName(_ name: String) {
        storedFrameAutosaveName = name
        window?.setFrameAutosaveName(name)
    }

    private func applyCollapseHook() {
        (window as? ClassicWindow)?.onCollapse = onCollapse
    }

    private func applyTitleAvatar() {
        clearTitleAvatarAccessory()
        let show = titleAvatarImage != nil || !titleAvatarInitials.isEmpty
        guard show, let window else { return }
        switch appearance {
        case .classic:
            (window as? ClassicWindow)?.titleIcon = titleAvatarImage
            (window as? ClassicWindow)?.titleIconInitials = titleAvatarInitials
        case .current:
            let size: CGFloat = 16
            let avatar = AvatarView(frame: NSRect(x: 4, y: 1, width: size, height: size))
            avatar.image = titleAvatarImage
            avatar.initials = titleAvatarInitials
            avatar.classic = false
            let host = NSView(frame: NSRect(x: 0, y: 0, width: size + 8, height: size + 2))
            host.addSubview(avatar)
            let accessory = NSTitlebarAccessoryViewController()
            accessory.layoutAttribute = .left
            accessory.view = host
            window.addTitlebarAccessoryViewController(accessory)
            titleAvatarAccessory = accessory
        }
    }

    private func clearTitleAvatarAccessory() {
        if let accessory = titleAvatarAccessory, let window, let index = window.titlebarAccessoryViewControllers.firstIndex(of: accessory) {
            window.removeTitlebarAccessoryViewController(at: index)
        }
        titleAvatarAccessory = nil
        (window as? ClassicWindow)?.titleIcon = nil
        (window as? ClassicWindow)?.titleIconInitials = ""
    }

    /// Resize so the pinned body matches `documentSize` (Classic side chrome is added).
    func fitBody(to documentSize: NSSize) {
        var size = documentSize
        if appearance == .classic {
            size.width += ClassicMetrics.standard.windowFrameWidth * 2
        }
        // Avoid a 1pt shortfall that would show a scrollbar and wrap the page.
        size.height += 2
        if let visible = window?.screen?.visibleFrame ?? NSScreen.main?.visibleFrame {
            let chrome: CGFloat
            switch appearance {
            case .current:
                chrome = 0
            case .classic:
                chrome = ClassicMetrics.standard.chromeHeight
            }
            size.width = min(max(size.width, 1), visible.width)
            size.height = min(max(size.height, 1), max(1, visible.height - chrome))
        }
        setBodySize(size)
    }

    /// - Parameter locksHeight: Pin the frame height to `size` so the grow box
    ///   only changes width. Playlist / FX panels still resize through this method.
    func setBodySize(_ size: NSSize, minimumSize: NSSize? = nil, locksHeight: Bool = false) {
        guard let window else { return }
        let chrome: CGFloat
        switch appearance {
        case .current:
            chrome = 0
        case .classic:
            chrome = ClassicMetrics.standard.chromeHeight
        }
        let minWidth = minimumSize.map(\.width) ?? min(minContentSize.width, size.width)
        let minHeight = (locksHeight ? size.height : (minimumSize?.height ?? min(minContentSize.height, size.height)))
        window.minSize = NSSize(width: minWidth, height: minHeight + chrome)
        if locksHeight {
            var maxSize = window.maxSize
            maxSize.height = size.height + chrome
            window.maxSize = maxSize
        }
        let oldFrame = window.frame
        var newFrame = oldFrame
        newFrame.size.width = size.width
        newFrame.size.height = size.height + chrome
        newFrame.origin.y = oldFrame.maxY - newFrame.height
        // Ignore sub-point jitter so grow/shrink does not chase the bottom edge.
        if abs(oldFrame.width - newFrame.width) < 1,
           abs(oldFrame.height - newFrame.height) < 1 {
            return
        }
        // setFrame (not setContentSize) — Classic borderless windows were not
        // reliably picking up width from setContentSize alone.
        window.setFrame(newFrame, display: true)
    }

    /// Body size matching `setBodySize` (content area, excluding Classic title/bottom chrome).
    func bodySize() -> NSSize? {
        guard let window else { return nil }
        let chrome: CGFloat
        switch appearance {
        case .current:
            chrome = 0
        case .classic:
            chrome = ClassicMetrics.standard.chromeHeight
        }
        // Prefer frame size — contentLayoutRect is flaky on borderless Classic windows.
        return NSSize(
            width: window.frame.width,
            height: max(window.frame.height - chrome, 1)
        )
    }

    func windowDidResize(_ notification: Notification) {
        guard !isRestyling, !suppressFrameCallbacks else { return }
        onFrameChanged?()
    }

    func windowDidMove(_ notification: Notification) {
        guard !isRestyling, !suppressFrameCallbacks else { return }
        onFrameChanged?()
    }

    func windowWillClose(_ notification: Notification) {
        guard !isRestyling else { return }
        onDidClose?()
    }

    func windowDidBecomeKey(_ notification: Notification) {
        guard !isRestyling else { return }
        onDidBecomeKey?()
    }

    private static func makeWindow(
        title: String,
        content: NSView,
        appearance: Appearance,
        contentSize: NSSize,
        minSize: NSSize,
        contentAspectRatio: NSSize?,
        isResizable: Bool
    ) -> NSWindow {
        content.translatesAutoresizingMaskIntoConstraints = false
        switch appearance {
        case .current:
            var styleMask: NSWindow.StyleMask = [.titled, .closable, .miniaturizable]
            if isResizable {
                styleMask.insert(.resizable)
            }
            let window = NSWindow(
                contentRect: NSRect(origin: .zero, size: contentSize),
                styleMask: styleMask,
                backing: .buffered,
                defer: false
            )
            window.title = title
            window.minSize = minSize
            window.tabbingMode = .automatic
            if let contentAspectRatio {
                window.contentAspectRatio = contentAspectRatio
            }
            let host = NSView(frame: NSRect(origin: .zero, size: contentSize))
            host.translatesAutoresizingMaskIntoConstraints = false
            window.contentView = host
            pin(content, to: host)
            return window
        case .classic:
            let window = ClassicWindow(title: title, contentSize: contentSize)
            window.tabbingMode = .disallowed
            window.isUserResizable = isResizable
            let chrome = ClassicMetrics.standard.chromeHeight
            window.minSize = NSSize(width: minSize.width, height: minSize.height + chrome)
            window.bodyAspectRatio = contentAspectRatio
            pin(content, to: window.bodyView)
            return window
        }
    }

    private static func pin(_ content: NSView, to host: NSView) {
        host.addSubview(content)
        NSLayoutConstraint.activate([
            content.leadingAnchor.constraint(equalTo: host.leadingAnchor),
            content.trailingAnchor.constraint(equalTo: host.trailingAnchor),
            content.topAnchor.constraint(equalTo: host.topAnchor),
            content.bottomAnchor.constraint(equalTo: host.bottomAnchor),
        ])
    }
}
