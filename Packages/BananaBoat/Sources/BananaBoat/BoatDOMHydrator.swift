import AppKit
import Foundation
import WebKit

/// Result of loading a live page (JS allowed) and extracting a distilled DOM snapshot.
public struct BoatHydrationResult: Sendable {
    public var html: String
    public var finalURLString: String
    /// Links pulled from `<nav>` / header chrome; rendered as an in-page link bar.
    public var navLinks: [BoatNavLink]

    public init(html: String, finalURLString: String, navLinks: [BoatNavLink] = []) {
        self.html = html
        self.finalURLString = finalURLString
        self.navLinks = navLinks
    }
}

/// Offscreen WKWebView that runs modern pages, then exports a flat HTML snapshot for BoatParser.
/// Keeps headings, links, and buttons. Does not run Readability.
@MainActor
public final class BoatDOMHydrator: NSObject, WKNavigationDelegate {
    public static let shared = BoatDOMHydrator()

    private var webView: WKWebView?
    private var hostWindow: NSWindow?
    private var continuation: CheckedContinuation<BoatHydrationResult, Error>?
    private var settleTask: Task<Void, Never>?
    private var timeoutTask: Task<Void, Never>?
    private var didFinishOnce = false

    /// Brief pause after `didFinish` so the first paint can land.
    public var settleNanoseconds: UInt64 = 250_000_000
    public var navigationTimeoutNanoseconds: UInt64 = 20_000_000_000

    override public init() {
        super.init()
    }

    public func cancel() {
        settleTask?.cancel()
        settleTask = nil
        timeoutTask?.cancel()
        timeoutTask = nil
        webView?.stopLoading()
        failPending(BoatHydratorError.cancelled)
    }

    public func load(url: URL) async throws -> BoatHydrationResult {
        settleTask?.cancel()
        settleTask = nil
        timeoutTask?.cancel()
        timeoutTask = nil
        webView?.stopLoading()
        failPending(BoatHydratorError.cancelled)

        ensureWebView()

        return try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { (cont: CheckedContinuation<BoatHydrationResult, Error>) in
                self.continuation = cont
                self.didFinishOnce = false
                guard let webView = self.webView else {
                    cont.resume(throwing: BoatHydratorError.setupFailed)
                    self.continuation = nil
                    return
                }
                var request = URLRequest(url: url)
                request.timeoutInterval = 20
                webView.load(request)

                self.timeoutTask = Task { @MainActor in
                    try? await Task.sleep(nanoseconds: self.navigationTimeoutNanoseconds)
                    guard !Task.isCancelled else { return }
                    if self.continuation != nil {
                        self.failPending(BoatHydratorError.timeout)
                    }
                }
            }
        } onCancel: {
            Task { @MainActor in
                BoatDOMHydrator.shared.cancel()
            }
        }
    }

    private func ensureWebView() {
        if webView != nil, hostWindow != nil { return }

        let config = WKWebViewConfiguration()
        config.defaultWebpagePreferences.allowsContentJavaScript = true
        config.suppressesIncrementalRendering = false
        config.websiteDataStore = .default()

        let frame = NSRect(x: 0, y: 0, width: 800, height: 600)
        let view = WKWebView(frame: frame, configuration: config)
        view.navigationDelegate = self
        view.customUserAgent = Self.modernUserAgent

        let window = NSWindow(
            contentRect: NSRect(x: -4000, y: -4000, width: 800, height: 600),
            styleMask: [.borderless],
            backing: .buffered,
            defer: false
        )
        window.isReleasedWhenClosed = false
        window.contentView = view
        window.orderBack(nil)

        webView = view
        hostWindow = window
    }

    private func failPending(_ error: Error) {
        settleTask?.cancel()
        settleTask = nil
        timeoutTask?.cancel()
        timeoutTask = nil
        continuation?.resume(throwing: error)
        continuation = nil
    }

    private func succeedPending(_ result: BoatHydrationResult) {
        settleTask?.cancel()
        settleTask = nil
        timeoutTask?.cancel()
        timeoutTask = nil
        continuation?.resume(returning: result)
        continuation = nil
    }

    private func snapshotAfterSettle() {
        settleTask?.cancel()
        settleTask = Task { @MainActor in
            try? await Task.sleep(nanoseconds: settleNanoseconds)
            guard !Task.isCancelled else { return }
            await self.exportDistilledHTML()
        }
    }

    private func exportDistilledHTML() async {
        guard let webView, continuation != nil else { return }

        if let tree = BoatAccessibilityHTML.snapshot(of: webView), tree.itemCount >= 3 {
            let finalURL = webView.url?.absoluteString ?? ""
            succeedPending(
                BoatHydrationResult(
                    html: tree.html,
                    finalURLString: finalURL,
                    navLinks: tree.nav
                )
            )
            return
        }

        do {
            var payload: DistillPayload?
            for attempt in 0 ..< 5 {
                if attempt > 0 {
                    try? await Task.sleep(nanoseconds: 450_000_000)
                    guard !Task.isCancelled, continuation != nil else { return }
                }
                let value = try await webView.evaluateJavaScript(Self.distillJavaScript)
                let json = (value as? String) ?? ""
                guard let data = json.data(using: .utf8) else { continue }
                let decoded = try JSONDecoder().decode(DistillPayload.self, from: data)
                payload = decoded
                if decoded.itemCount >= 3 { break }
            }
            guard let payload, !payload.html.isEmpty else {
                failPending(BoatHydratorError.emptyDocument)
                return
            }
            let finalURL = webView.url?.absoluteString ?? ""
            succeedPending(
                BoatHydrationResult(
                    html: payload.html,
                    finalURLString: finalURL,
                    navLinks: payload.nav
                )
            )
        } catch {
            failPending(error)
        }
    }

    // MARK: - WKNavigationDelegate

    public func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
        guard continuation != nil else { return }
        guard !didFinishOnce else { return }
        didFinishOnce = true
        snapshotAfterSettle()
    }

    public func webView(
        _ webView: WKWebView,
        didFail navigation: WKNavigation!,
        withError error: Error
    ) {
        guard continuation != nil else { return }
        failPending(error)
    }

    public func webView(
        _ webView: WKWebView,
        didFailProvisionalNavigation navigation: WKNavigation!,
        withError error: Error
    ) {
        guard continuation != nil else { return }
        failPending(error)
    }

    public static let modernUserAgent =
        "Mozilla/5.0 (Macintosh; Intel Mac OS X 14_0) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/17.0 Safari/605.1.15"

    private struct DistillPayload: Decodable {
        var html: String
        var nav: [BoatNavLink]
        var itemCount: Int = 0
    }

    /// Flatten the live page: headings, paragraphs, links, buttons, images.
    private static let distillJavaScript = #"""
    (function () {
      function abs(u) {
        try { return new URL(u, document.baseURI).href; } catch (e) { return u; }
      }
      function esc(s) {
        return String(s || '').replace(/&/g,'&amp;').replace(/</g,'&lt;').replace(/>/g,'&gt;');
      }
      function collapseDoubled(s) {
        var t = String(s || '').replace(/\s+/g, ' ').trim();
        if (t.length >= 4 && t.length % 2 === 0) {
          var half = t.length / 2;
          if (t.slice(0, half).toLowerCase() === t.slice(half).toLowerCase()) return t.slice(0, half);
        }
        return t;
      }
      function labelOf(el) {
        var aria = (el.getAttribute('aria-label') || '').replace(/\s+/g, ' ').trim();
        if (aria) return collapseDoubled(aria);
        var text = '';
        function walk(n) {
          if (!n) return;
          if (n.nodeType === 3) { text += n.nodeValue; return; }
          if (n.nodeType !== 1) return;
          if (n.getAttribute && n.getAttribute('aria-hidden') === 'true') return;
          var cls = (typeof n.className === 'string' ? n.className : '').toLowerCase();
          if (/(sr-only|visually-hidden|screen-reader)/.test(cls)) return;
          for (var c = n.firstChild; c; c = c.nextSibling) walk(c);
        }
        walk(el);
        return collapseDoubled(text);
      }

      document.querySelectorAll('a[href]').forEach(function (a) {
        var href = a.getAttribute('href');
        if (href && href.indexOf('javascript:') !== 0) a.setAttribute('href', abs(href));
      });

      var nav = [];
      var seenNav = {};
      document.querySelectorAll('nav a[href], [role="navigation"] a[href], header a[href]').forEach(function (a) {
        if (nav.length >= 20) return;
        var href = a.getAttribute('href') || '';
        var text = labelOf(a);
        if (!href || text.length < 2 || text.length > 36) return;
        var key = text.toLowerCase();
        if (seenNav[key]) return;
        seenNav[key] = 1;
        nav.push({ title: text, url: href });
      });

      var parts = ['<html><head></head><body>'];
      var seen = {};
      var count = 0;
      function pushLink(href, text, asHeading) {
        text = (text || '').replace(/\s+/g, ' ').trim();
        if (text.length < 8 || text.length > 200) return;
        var key = text.toLowerCase();
        if (seen[key]) return;
        seen[key] = 1;
        var safeHref = esc(href || '#');
        var safeText = esc(text.slice(0, 180));
        if (asHeading) parts.push('<h3><a href="' + safeHref + '">' + safeText + '</a></h3>');
        else parts.push('<p><a href="' + safeHref + '">' + safeText + '</a></p>');
        count++;
      }

      // Story links live all over NYT/ESPN, often not inside h1/p.
      var anchors = document.querySelectorAll('a[href]');
      for (var i = 0; i < anchors.length && count < 80; i++) {
        var a = anchors[i];
        var text = labelOf(a);
        var inChrome = !!a.closest('nav, footer, [role="navigation"], [role="contentinfo"]');
        if (inChrome && text.length < 28) continue;
        if (text.length < 24) continue;
        pushLink(a.getAttribute('href'), text, text.length >= 36);
      }

      // Visible lines, in case headlines are not anchors.
      if (count < 8 && document.body) {
        var lines = (document.body.innerText || '').split(/\n+/);
        for (var n = 0; n < lines.length && count < 80; n++) {
          var line = lines[n].replace(/\s+/g, ' ').trim();
          if (line.length < 28 || line.length > 180) continue;
          var lineKey = line.toLowerCase();
          if (seen[lineKey]) continue;
          seen[lineKey] = 1;
          parts.push('<p>' + esc(line) + '</p>');
          count++;
        }
      }

      if (count === 0) {
        parts.push('<h1>' + esc((document.title || location.hostname || 'Empty page').slice(0, 120)) + '</h1>');
      }
      parts.push('</body></html>');
      var html = parts.join('');
      if (html.length > 120000) html = html.slice(0, 120000) + '</body></html>';
      return JSON.stringify({ html: html, nav: nav, itemCount: count });
    })()
    """#
}

public enum BoatHydratorError: Error, LocalizedError, Equatable {
    case cancelled
    case timeout
    case emptyDocument
    case setupFailed

    public var errorDescription: String? {
        switch self {
        case .cancelled: return "Hydration cancelled"
        case .timeout: return "Page load timed out"
        case .emptyDocument: return "Empty document after scripts"
        case .setupFailed: return "Could not create browser engine"
        }
    }
}
