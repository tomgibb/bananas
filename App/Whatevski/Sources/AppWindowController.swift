import AppKit
import ChatCore
import ClassicUI

/// Hosts a persistent content view in either a native window or Classic chrome.
final class AppWindowController: NSWindowController, NSWindowDelegate {
    let content: NSView
    private(set) var appearance: Appearance
    var onDidClose: (() -> Void)?

    private var isRestyling = false
    private let minContentSize: NSSize

    init(
        title: String,
        content: NSView,
        appearance: Appearance,
        contentSize: NSSize,
        minSize: NSSize
    ) {
        self.content = content
        self.appearance = appearance
        self.minContentSize = minSize
        let window = AppWindowController.makeWindow(
            title: title,
            content: content,
            appearance: appearance,
            contentSize: contentSize,
            minSize: minSize
        )
        super.init(window: window)
        window.delegate = self
        window.isReleasedWhenClosed = false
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
            minSize: minContentSize
        )
        newWindow.delegate = self
        newWindow.isReleasedWhenClosed = false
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
    }

    func windowWillClose(_ notification: Notification) {
        guard !isRestyling else { return }
        onDidClose?()
    }

    private static func makeWindow(
        title: String,
        content: NSView,
        appearance: Appearance,
        contentSize: NSSize,
        minSize: NSSize
    ) -> NSWindow {
        content.translatesAutoresizingMaskIntoConstraints = false
        switch appearance {
        case .current:
            let window = NSWindow(
                contentRect: NSRect(origin: .zero, size: contentSize),
                styleMask: [.titled, .closable, .miniaturizable, .resizable],
                backing: .buffered,
                defer: false
            )
            window.title = title
            window.minSize = minSize
            let host = NSView(frame: NSRect(origin: .zero, size: contentSize))
            host.translatesAutoresizingMaskIntoConstraints = false
            window.contentView = host
            pin(content, to: host)
            return window
        case .classic:
            let window = ClassicWindow(title: title, contentSize: contentSize)
            let chrome = ClassicMetrics.standard.titleBarHeight + ClassicMetrics.standard.windowFrameWidth
            window.minSize = NSSize(width: minSize.width, height: minSize.height + chrome)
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
