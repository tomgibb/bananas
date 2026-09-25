import AppKit
import ChatCore
import ClassicUI
import ProfilePages

/// Core profile viewer — always available; does not require the edit plugin.
final class ProfileViewController: NSViewController {
    var onAction: ((ProfilePageAction) -> Void)? {
        get { web.onAction }
        set { web.onAction = newValue }
    }

    var onDocumentSize: ((NSSize) -> Void)? {
        didSet { web.onDocumentSize = onDocumentSize }
    }

    private let web = ProfileWebViewController()
    private let status = ClassicLabel("Loading…")

    override func loadView() {
        let root = NSView()
        status.translatesAutoresizingMaskIntoConstraints = false
        status.font = ClassicTypography.geneva(ofSize: 16)
        status.textColor = ClassicColors.standard.bodyText
        status.usesSingleLineMode = true
        web.view.translatesAutoresizingMaskIntoConstraints = false
        addChild(web)
        web.onDocumentSize = onDocumentSize
        root.addSubview(web.view)
        root.addSubview(status)
        NSLayoutConstraint.activate([
            web.view.leadingAnchor.constraint(equalTo: root.leadingAnchor),
            web.view.trailingAnchor.constraint(equalTo: root.trailingAnchor),
            web.view.topAnchor.constraint(equalTo: root.topAnchor),
            web.view.bottomAnchor.constraint(equalTo: root.bottomAnchor),
            status.centerXAnchor.constraint(equalTo: root.centerXAnchor),
            status.centerYAnchor.constraint(equalTo: root.centerYAnchor),
        ])
        view = root
    }

    func showLoading() {
        status.stringValue = "Loading…"
        status.isHidden = false
    }

    func showError(_ message: String) {
        status.stringValue = message
        status.isHidden = false
    }

    func show(html: String) {
        status.isHidden = true
        web.loadHTML(html)
    }
}
