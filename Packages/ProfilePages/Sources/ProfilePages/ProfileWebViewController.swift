import AppKit
import ChatCore
import WebKit

public enum ProfilePageAction: Sendable, Equatable {
    case add
    case chat
    case chatWithFriend(Username)
}

/// Profile page view. JS is off; http(s) image subresources are allowed for CSS backgrounds.
/// `split-profile://add` / `split-profile://chat` links are intercepted for native actions.
/// Friend tiles use `split-profile://chat?user=` and open chat on double-click.
public final class ProfileWebViewController: NSViewController, WKNavigationDelegate {
    public var onAction: ((ProfilePageAction) -> Void)?
    /// Document size of the loaded page (not the WKWebView viewport).
    public var onDocumentSize: ((NSSize) -> Void)?

    private let webView: WKWebView
    private var loadGeneration = 0
    private var pendingFriendChat: (username: Username, time: TimeInterval)?
    private var clickMonitor: Any?

    public init() {
        let config = WKWebViewConfiguration()
        config.websiteDataStore = .nonPersistent()
        config.preferences.javaScriptCanOpenWindowsAutomatically = false
        if #available(macOS 11.0, *) {
            config.defaultWebpagePreferences.allowsContentJavaScript = false
        }
        let view = WKWebView(frame: .zero, configuration: config)
        view.setValue(false, forKey: "drawsBackground")
        self.webView = view
        super.init(nibName: nil, bundle: nil)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    public override func loadView() {
        webView.navigationDelegate = self
        view = webView
    }

    public override func viewDidAppear() {
        super.viewDidAppear()
        guard clickMonitor == nil else { return }
        clickMonitor = NSEvent.addLocalMonitorForEvents(matching: .leftMouseDown) { [weak self] event in
            self?.handlePossibleFriendDoubleClick(event)
            return event
        }
    }

    public override func viewWillDisappear() {
        if let clickMonitor {
            NSEvent.removeMonitor(clickMonitor)
            self.clickMonitor = nil
        }
        super.viewWillDisappear()
    }

    public func loadHTML(_ html: String, baseURL: URL? = ProfilePageHTML.fontBaseURL) {
        loadGeneration += 1
        pendingFriendChat = nil
        webView.loadHTMLString(html, baseURL: baseURL)
    }

    public func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
        guard !webView.isLoading else { return }
        reportDocumentSize()
    }

    private func reportDocumentSize() {
        let generation = loadGeneration
        let measure = """
        var body = document.body;
        if (!body) return [0, 0];
        var cs = getComputedStyle(body);
        var padL = parseFloat(cs.paddingLeft) || 0;
        var padR = parseFloat(cs.paddingRight) || 0;
        var padT = parseFloat(cs.paddingTop) || 0;
        var padB = parseFloat(cs.paddingBottom) || 0;
        var minTop = Infinity;
        var maxBottom = 0;
        var maxWidth = 0;
        var kids = body.children;
        for (var i = 0; i < kids.length; i++) {
          var el = kids[i];
          var r = el.getBoundingClientRect();
          var w = el.offsetWidth;
          if (w > maxWidth) maxWidth = w;
          if (r.top < minTop) minTop = r.top;
          if (r.bottom > maxBottom) maxBottom = r.bottom;
        }
        if (!isFinite(minTop)) {
          return [Math.ceil(body.offsetWidth), Math.ceil(body.offsetHeight)];
        }
        return [
          Math.ceil(maxWidth + padL + padR),
          Math.ceil((maxBottom - minTop) + padT + padB)
        ];
        """
        let script = """
        if (document.fonts && document.fonts.ready) {
          await document.fonts.ready;
        }
        \(measure)
        """
        webView.callAsyncJavaScript(script, arguments: [:], in: nil, in: .defaultClient) { [weak self] result in
            guard let self, generation == self.loadGeneration else { return }
            switch result {
            case .success(let raw):
                guard let size = Self.documentSize(fromJavaScript: raw) else { return }
                self.onDocumentSize?(size)
            case .failure:
                self.evaluateDocumentSize(measure, generation: generation)
            }
        }
    }

    private func evaluateDocumentSize(_ measure: String, generation: Int) {
        let script = "(function() { \(measure) })()"
        webView.evaluateJavaScript(script, in: nil, in: .defaultClient) { [weak self] result in
            guard let self, generation == self.loadGeneration else { return }
            switch result {
            case .success(let raw):
                guard let size = Self.documentSize(fromJavaScript: raw) else { return }
                self.onDocumentSize?(size)
            case .failure:
                break
            }
        }
    }

    private static func documentSize(fromJavaScript value: Any?) -> NSSize? {
        let numbers: [CGFloat]
        if let array = value as? [NSNumber] {
            numbers = array.map { CGFloat(truncating: $0) }
        } else if let array = value as? NSArray {
            numbers = array.compactMap { ($0 as? NSNumber).map { CGFloat(truncating: $0) } }
        } else {
            return nil
        }
        guard numbers.count == 2, numbers[0] > 0, numbers[1] > 0 else { return nil }
        return NSSize(width: numbers[0], height: numbers[1])
    }

    public func webView(
        _ webView: WKWebView,
        decidePolicyFor navigationAction: WKNavigationAction,
        decisionHandler: @escaping (WKNavigationActionPolicy) -> Void
    ) {
        let url = navigationAction.request.url
        if let url, url.scheme == "split-profile" {
            handleSplitProfileURL(url)
            decisionHandler(.cancel)
            return
        }
        if navigationAction.navigationType == .other
            || url?.absoluteString == "about:blank"
            || url?.scheme == "about" {
            decisionHandler(.allow)
            return
        }
        if navigationAction.navigationType == .linkActivated,
           let url,
           let scheme = url.scheme?.lowercased(),
           scheme == "http" || scheme == "https" {
            NSWorkspace.shared.open(url)
        }
        decisionHandler(.cancel)
    }

    private func handleSplitProfileURL(_ url: URL) {
        let host = (url.host ?? url.path.trimmingCharacters(in: CharacterSet(charactersIn: "/")))
            .lowercased()
        switch host {
        case "add":
            pendingFriendChat = nil
            onAction?(.add)
        case "chat":
            if let friend = friendUsername(from: url) {
                handleFriendChatClick(friend)
            } else {
                pendingFriendChat = nil
                onAction?(.chat)
            }
        default:
            break
        }
    }

    private func friendUsername(from url: URL) -> Username? {
        let items = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems
        guard let raw = items?.first(where: { $0.name == "user" })?.value else { return nil }
        return Username(raw)
    }

    private func handleFriendChatClick(_ friend: Username) {
        let now = ProcessInfo.processInfo.systemUptime
        if let pending = pendingFriendChat,
           pending.username == friend,
           now - pending.time <= NSEvent.doubleClickInterval {
            pendingFriendChat = nil
            onAction?(.chatWithFriend(friend))
            return
        }
        if (NSApp.currentEvent?.clickCount ?? 0) >= 2 {
            pendingFriendChat = nil
            onAction?(.chatWithFriend(friend))
            return
        }
        pendingFriendChat = (friend, now)
    }

    private func handlePossibleFriendDoubleClick(_ event: NSEvent) {
        guard event.clickCount >= 2, event.window === webView.window else { return }
        let point = webView.convert(event.locationInWindow, from: nil)
        guard webView.bounds.contains(point) else { return }
        let x = point.x
        let y = webView.bounds.height - point.y
        let script = String(
            format: """
            (function() {
              var el = document.elementFromPoint(%f, %f);
              while (el && !(el.getAttribute && el.getAttribute('data-username'))) {
                el = el.parentElement;
              }
              return el ? el.getAttribute('data-username') : null;
            })()
            """,
            x,
            y
        )
        webView.evaluateJavaScript(script, in: nil, in: .defaultClient) { [weak self] result in
            guard case .success(let value) = result, let raw = value as? String else { return }
            guard let friend = Username(raw) else { return }
            self?.pendingFriendChat = nil
            self?.onAction?(.chatWithFriend(friend))
        }
    }
}
