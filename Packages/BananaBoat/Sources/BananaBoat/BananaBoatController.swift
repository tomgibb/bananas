import AppKit
import AppPlugins
import ChatCore
import ClassicUI
import Foundation
import WebKit

/// BananaBrowse 2.2 chrome: Classic toolbar + single-viewport text layout.
public final class BananaBoatController: NSViewController, PluginContentControlling, NSTextViewDelegate, WKNavigationDelegate, NSTableViewDataSource, NSTableViewDelegate, NSWindowDelegate {
    private static let navButtonSize: CGFloat = 22
    private static let addBookmarkTag = -100
    private static let editBookmarksTag = -200
    private static let netscapeGray = NSColor(calibratedRed: 192 / 255, green: 192 / 255, blue: 192 / 255, alpha: 1)

    private var appearance: Appearance
    private let state = BananaBoatState()
    private let pluginDefaults: PluginDefaults
    private let bookmarks: BananaBoatBookmarkManager

    private var addressField: ClassicTextField?
    private var backButton: NSButton?
    private var forwardButton: NSButton?
    private var stopButton: NSButton?
    private var goButton: NSButton?
    private var bookmarkButton: NSButton?
    private var bookmarkEditor: NSWindow?
    private var bookmarkTable: NSTableView?
    private var homeEditor: NSWindow?
    private var homeField: ClassicTextField?
    private var statusLabel: NSTextField?
    private var scrollView: ClassicScrollView?
    private var pageView: ClassicTextView?
    private var webPage: WKWebView?
    private var spinner: NSProgressIndicator?

    private var blinkTimer: Timer?
    private var blinkVisible = true
    private var bookmarkList: [BananaBoatBookmark] = []
    private var lastDocumentGeneration = -1
    private var blinkRanges: [NSRange] = []
    private var imageLoadTask: Task<Void, Never>?

    private static let bodyFont = NSFont(name: "Times New Roman", size: 14)
        ?? NSFont(name: "Times", size: 14)
        ?? NSFont(name: "Courier", size: 13)
        ?? .systemFont(ofSize: 14)
    private static let monoFont = NSFont(name: "Courier", size: 13)
        ?? NSFont.userFixedPitchFont(ofSize: 13)
        ?? .systemFont(ofSize: 13)
    private static let headingSizes: [CGFloat] = [0, 28, 22, 18, 16, 14, 13]

    public init(appearance: Appearance, defaults: PluginDefaults) {
        self.appearance = appearance
        self.pluginDefaults = defaults
        self.bookmarks = BananaBoatBookmarkManager(defaults: defaults)
        super.init(nibName: nil, bundle: nil)
        state.onChange = { [weak self] in
            self?.handleStateChange()
        }
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    deinit {
        blinkTimer?.invalidate()
        imageLoadTask?.cancel()
    }

    public override func loadView() {
        view = NSView(frame: NSRect(x: 0, y: 0, width: 640, height: 420))
        view.wantsLayer = false
    }

    public override func viewDidLoad() {
        super.viewDidLoad()
        bookmarkList = bookmarks.load()
        rebuild()
        loadAddress(BananaBoatHomePage.urlString(in: pluginDefaults))
    }

    public override func viewWillAppear() {
        super.viewWillAppear()
        handleStateChange()
    }

    public override func viewWillDisappear() {
        super.viewWillDisappear()
        stopBlinkTimer()
        imageLoadTask?.cancel()
        imageLoadTask = nil
    }

    public func applyAppearance(_ appearance: Appearance) {
        self.appearance = appearance
        rebuild()
    }

    private func handleStateChange() {
        refreshChrome()
        if state.documentGeneration != lastDocumentGeneration {
            renderDocument()
        }
    }

    private func rebuild() {
        view.subviews.forEach { $0.removeFromSuperview() }
        addressField = nil
        backButton = nil
        forwardButton = nil
        stopButton = nil
        goButton = nil
        bookmarkButton = nil
        statusLabel = nil
        scrollView = nil
        pageView = nil
        spinner = nil
        stopBlinkTimer()

        if appearance == .classic {
            ClassicLayout.paintWindowBackground(view)
        } else {
            view.wantsLayer = true
            view.layer?.backgroundColor = NSColor.windowBackgroundColor.cgColor
        }

        let back = navButton(named: "nav-back", label: "Back", action: #selector(backClicked))
        let forward = navButton(named: "nav-forward", label: "Forward", action: #selector(forwardClicked))
        let dice = navButton(named: "nav-dice", label: "Random", action: #selector(diceClicked))
        let stop = navButton(named: "nav-stop", label: "Stop", action: #selector(stopClicked))
        let go = navButton(named: "nav-go", label: "Go", action: #selector(goClicked), keyEquivalent: "\r")
        let bookmark = navButton(named: "nav-bookmark", label: "Bookmarks", action: #selector(bookmarkClicked(_:)))
        let cog = navButton(named: "nav-cog", label: "Home Page", action: #selector(cogClicked))

        let field = ClassicTextField(placeholder: "http://")
        field.stringValue = state.currentURL
        field.translatesAutoresizingMaskIntoConstraints = false
        field.target = self
        field.action = #selector(goClicked)

        let status = NSTextField(labelWithString: "Ready.")
        status.font = ClassicTypography.charcoal(ofSize: 11)
        status.textColor = appearance == .classic
            ? ClassicColors().bodyText
            : .secondaryLabelColor
        status.translatesAutoresizingMaskIntoConstraints = false
        status.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)

        let web = ensureWebPage()
        web.translatesAutoresizingMaskIntoConstraints = false

        let spin = NSProgressIndicator()
        spin.style = .spinning
        spin.controlSize = .small
        spin.isDisplayedWhenStopped = false
        spin.translatesAutoresizingMaskIntoConstraints = false

        view.addSubview(back)
        view.addSubview(forward)
        view.addSubview(dice)
        view.addSubview(stop)
        view.addSubview(field)
        view.addSubview(go)
        view.addSubview(bookmark)
        view.addSubview(cog)
        view.addSubview(web)
        view.addSubview(status)
        view.addSubview(spin)

        NSLayoutConstraint.activate([
            back.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 12),
            back.topAnchor.constraint(equalTo: view.topAnchor, constant: 12),

            forward.leadingAnchor.constraint(equalTo: back.trailingAnchor, constant: 8),
            forward.centerYAnchor.constraint(equalTo: back.centerYAnchor),

            dice.leadingAnchor.constraint(equalTo: forward.trailingAnchor, constant: 8),
            dice.centerYAnchor.constraint(equalTo: back.centerYAnchor),

            stop.leadingAnchor.constraint(equalTo: dice.trailingAnchor, constant: 8),
            stop.centerYAnchor.constraint(equalTo: back.centerYAnchor),

            field.leadingAnchor.constraint(equalTo: stop.trailingAnchor, constant: 12),
            field.centerYAnchor.constraint(equalTo: back.centerYAnchor),
            field.heightAnchor.constraint(equalToConstant: 24),

            go.leadingAnchor.constraint(equalTo: field.trailingAnchor, constant: 8),
            go.centerYAnchor.constraint(equalTo: back.centerYAnchor),

            bookmark.leadingAnchor.constraint(equalTo: go.trailingAnchor, constant: 8),
            bookmark.centerYAnchor.constraint(equalTo: back.centerYAnchor),

            cog.leadingAnchor.constraint(equalTo: bookmark.trailingAnchor, constant: 8),
            cog.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -12),
            cog.centerYAnchor.constraint(equalTo: back.centerYAnchor),

            web.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 12),
            web.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -12),
            web.topAnchor.constraint(equalTo: back.bottomAnchor, constant: 12),
            web.bottomAnchor.constraint(equalTo: status.topAnchor, constant: -8),

            status.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 12),
            status.trailingAnchor.constraint(lessThanOrEqualTo: spin.leadingAnchor, constant: -8),
            status.bottomAnchor.constraint(equalTo: view.bottomAnchor, constant: -10),

            spin.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -12),
            spin.centerYAnchor.constraint(equalTo: status.centerYAnchor),
            spin.widthAnchor.constraint(equalToConstant: 16),
            spin.heightAnchor.constraint(equalToConstant: 16),
        ])

        backButton = back
        forwardButton = forward
        stopButton = stop
        goButton = go
        bookmarkButton = bookmark
        addressField = field
        statusLabel = status
        webPage = web
        spinner = spin

        lastDocumentGeneration = -1
        reloadBookmarkMenu()
        handleStateChange()
    }

    private func renderDocument() {
        guard let page = pageView else { return }
        lastDocumentGeneration = state.documentGeneration
        imageLoadTask?.cancel()

        let model = state.renderModel
        let baseURL = URL(string: model.baseURLString)
        let built = Self.attributedDocument(from: model.runs, baseURL: baseURL)
        blinkRanges = built.blinkRanges
        page.textStorage?.setAttributedString(built.document)

        if model.hasBlink {
            startBlinkTimer()
            applyBlinkVisibility()
        } else {
            stopBlinkTimer()
        }

        if model.hasImages {
            loadImages(for: built.attachments, generation: state.documentGeneration)
        }
    }

    private func startBlinkTimer() {
        guard blinkTimer == nil else { return }
        blinkTimer = Timer.scheduledTimer(withTimeInterval: 0.5, repeats: true) { [weak self] _ in
            Task { @MainActor in
                guard let self else { return }
                self.blinkVisible.toggle()
                self.applyBlinkVisibility()
            }
        }
    }

    private func stopBlinkTimer() {
        blinkTimer?.invalidate()
        blinkTimer = nil
        blinkVisible = true
    }

    private func applyBlinkVisibility() {
        guard let storage = pageView?.textStorage, !blinkRanges.isEmpty else { return }
        let color = NSColor.black.withAlphaComponent(blinkVisible ? 1 : 0)
        storage.beginEditing()
        for range in blinkRanges where NSMaxRange(range) <= storage.length {
            storage.addAttribute(.foregroundColor, value: color, range: range)
        }
        storage.endEditing()
    }

    private func loadImages(for attachments: [BoatImageAttachment], generation: Int) {
        guard !attachments.isEmpty else { return }
        imageLoadTask = Task { [weak self] in
            await withTaskGroup(of: Void.self) { group in
                for attachment in attachments {
                    group.addTask {
                        guard let url = attachment.remoteURL else { return }
                        var request = URLRequest(url: url)
                        request.timeoutInterval = 15
                        request.setValue(BananaBoatState.vintageUserAgent, forHTTPHeaderField: "User-Agent")
                        guard let (data, _) = try? await URLSession.shared.data(for: request),
                              let image = NSImage(data: data)
                        else { return }
                        let target = Self.clampedImageSize(
                            htmlWidth: attachment.htmlWidth,
                            htmlHeight: attachment.htmlHeight,
                            intrinsic: image.size
                        )
                        let fitted = Self.fittedImage(image, to: target)
                        await MainActor.run {
                            guard let self,
                                  self.state.documentGeneration == generation
                            else { return }
                            attachment.image = fitted
                            attachment.bounds = NSRect(origin: .zero, size: target)
                            self.pageView?.needsDisplay = true
                        }
                    }
                }
            }
        }
    }

    /// Prefer HTML width/height when present; otherwise intrinsic. Always clamp to the max box.
    nonisolated static func clampedImageSize(
        htmlWidth: Int?,
        htmlHeight: Int?,
        intrinsic: NSSize?
    ) -> NSSize {
        let maxWidth: CGFloat = 280
        let maxHeight: CGFloat = 200
        var width = CGFloat(htmlWidth ?? 0)
        var height = CGFloat(htmlHeight ?? 0)

        if width <= 0, height <= 0, let intrinsic, intrinsic.width > 0, intrinsic.height > 0 {
            width = intrinsic.width
            height = intrinsic.height
        } else if width > 0, height <= 0 {
            if let intrinsic, intrinsic.width > 0 {
                height = width * (intrinsic.height / intrinsic.width)
            } else {
                height = width * 0.75
            }
        } else if height > 0, width <= 0 {
            if let intrinsic, intrinsic.height > 0 {
                width = height * (intrinsic.width / intrinsic.height)
            } else {
                width = height * 1.33
            }
        } else if width <= 0 || height <= 0 {
            width = 120
            height = 72
        }

        let scale = min(1, min(maxWidth / max(width, 1), maxHeight / max(height, 1)))
        return NSSize(width: max(1, (width * scale).rounded()), height: max(1, (height * scale).rounded()))
    }

    nonisolated private static func fittedImage(_ image: NSImage, to target: NSSize) -> NSImage {
        let size = image.size
        if abs(size.width - target.width) < 0.5, abs(size.height - target.height) < 0.5 {
            return image
        }
        let rep = NSBitmapImageRep(
            bitmapDataPlanes: nil,
            pixelsWide: max(1, Int(target.width)),
            pixelsHigh: max(1, Int(target.height)),
            bitsPerSample: 8,
            samplesPerPixel: 4,
            hasAlpha: true,
            isPlanar: false,
            colorSpaceName: .deviceRGB,
            bytesPerRow: 0,
            bitsPerPixel: 0
        )
        guard let rep else { return image }
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
        image.draw(
            in: NSRect(origin: .zero, size: target),
            from: .zero,
            operation: .copy,
            fraction: 1
        )
        NSGraphicsContext.restoreGraphicsState()
        let out = NSImage(size: target)
        out.addRepresentation(rep)
        return out
    }

    private static func attributedDocument(
        from runs: [BoatRenderRun],
        baseURL: URL?
    ) -> (document: NSAttributedString, blinkRanges: [NSRange], attachments: [BoatImageAttachment]) {
        let result = NSMutableAttributedString()
        result.beginEditing()
        var blinkRanges: [NSRange] = []
        var attachments: [BoatImageAttachment] = []
        blinkRanges.reserveCapacity(4)

        let plainFont = bodyFont
        var boldFont = NSFontManager.shared.convert(bodyFont, toHaveTrait: .boldFontMask)
        var italicFont = NSFontManager.shared.convert(bodyFont, toHaveTrait: .italicFontMask)
        var boldItalicFont = NSFontManager.shared.convert(bodyFont, toHaveTrait: [.boldFontMask, .italicFontMask])
        if boldFont == plainFont { boldFont = plainFont }
        if italicFont == plainFont { italicFont = plainFont }
        if boldItalicFont == plainFont { boldItalicFont = plainFont }

        for run in runs {
            if let src = run.imageURL, !src.isEmpty {
                let display = Self.clampedImageSize(
                    htmlWidth: run.imageWidth,
                    htmlHeight: run.imageHeight,
                    intrinsic: nil
                )
                let attachment = BoatImageAttachment()
                attachment.htmlWidth = run.imageWidth
                attachment.htmlHeight = run.imageHeight
                attachment.image = Self.placeholderImage(alt: run.imageAlt ?? "[image]", size: display)
                attachment.bounds = NSRect(origin: .zero, size: display)
                if let absolute = URL(string: src, relativeTo: baseURL)?.absoluteURL {
                    attachment.remoteURL = absolute
                    attachments.append(attachment)
                }
                result.append(NSAttributedString(attachment: attachment))
                if !run.text.isEmpty {
                    result.append(NSAttributedString(string: run.text, attributes: [.font: plainFont]))
                }
                continue
            }

            var font: NSFont
            if run.isPreformatted || run.isTeletype {
                font = monoFont
            } else if run.headingLevel > 0 {
                let size = headingSizes[min(run.headingLevel, headingSizes.count - 1)]
                font = NSFont(name: "Times New Roman", size: size)
                    ?? NSFont(name: "Times", size: size)
                    ?? .systemFont(ofSize: size, weight: .bold)
                font = NSFontManager.shared.convert(font, toHaveTrait: .boldFontMask)
            } else {
                switch (run.isBold, run.isItalic) {
                case (true, true): font = boldItalicFont
                case (true, false): font = boldFont
                case (false, true): font = italicFont
                case (false, false): font = plainFont
                }
            }

            var attributes: [NSAttributedString.Key: Any] = [.font: font]

            if run.isShattered {
                attributes[.foregroundColor] = NSColor.red
            } else if run.layoutQuirkTriggered {
                attributes[.foregroundColor] = ClassicColors().errorText
            } else if let named = run.textColor, let color = color(from: named) {
                attributes[.foregroundColor] = color
            } else if run.isLink {
                attributes[.foregroundColor] = NSColor.blue
                attributes[.underlineStyle] = NSUnderlineStyle.single.rawValue
            } else {
                attributes[.foregroundColor] = NSColor.black
            }

            if run.isCentered || run.headingLevel > 0 {
                let style = NSMutableParagraphStyle()
                style.alignment = run.isCentered ? .center : .left
                if run.headingLevel > 0 {
                    style.paragraphSpacingBefore = 2
                    style.paragraphSpacing = 2
                }
                attributes[.paragraphStyle] = style
            }

            if let link = run.linkURL, let url = URL(string: link, relativeTo: baseURL)?.absoluteURL {
                attributes[.link] = url
            }

            let start = result.length
            result.append(NSAttributedString(string: run.text, attributes: attributes))
            if run.isBlinking {
                blinkRanges.append(NSRange(location: start, length: (run.text as NSString).length))
            }
        }

        result.endEditing()
        return (result, blinkRanges, attachments)
    }

    private static func placeholderImage(alt: String, size: NSSize) -> NSImage {
        let image = NSImage(size: size)
        image.lockFocus()
        NSColor(calibratedWhite: 0.85, alpha: 1).setFill()
        NSRect(origin: .zero, size: size).fill()
        NSColor.darkGray.setStroke()
        let path = NSBezierPath(rect: NSRect(origin: .zero, size: size).insetBy(dx: 0.5, dy: 0.5))
        path.lineWidth = 1
        path.stroke()
        let label = alt.isEmpty ? "[image]" : alt
        let attrs: [NSAttributedString.Key: Any] = [
            .font: NSFont.systemFont(ofSize: 10),
            .foregroundColor: NSColor.darkGray,
        ]
        let textSize = (label as NSString).size(withAttributes: attrs)
        let origin = NSPoint(
            x: max(4, (size.width - textSize.width) / 2),
            y: max(4, (size.height - textSize.height) / 2)
        )
        (label as NSString).draw(at: origin, withAttributes: attrs)
        image.unlockFocus()
        return image
    }

    private func refreshChrome() {
        backButton?.isEnabled = webPage?.canGoBack ?? false
        forwardButton?.isEnabled = webPage?.canGoForward ?? false
        stopButton?.isEnabled = webPage?.isLoading ?? false
        backButton?.needsDisplay = true
        forwardButton?.needsDisplay = true
        stopButton?.needsDisplay = true
        if addressField?.currentEditor() == nil, let url = webPage?.url?.absoluteString, !url.isEmpty {
            addressField?.stringValue = url
        }
        if webPage?.isLoading == true {
            statusLabel?.stringValue = "Loading…"
            spinner?.isHidden = false
            spinner?.startAnimation(nil)
        } else {
            spinner?.stopAnimation(nil)
            spinner?.isHidden = true
            statusLabel?.stringValue = webPage?.url?.host ?? "Ready."
        }
    }

    private func ensureWebPage() -> WKWebView {
        if let webPage { return webPage }
        let config = WKWebViewConfiguration()
        config.websiteDataStore = .nonPersistent()
        let script = WKUserScript(
            source: Self.vintageStyleScript(),
            injectionTime: .atDocumentEnd,
            forMainFrameOnly: false
        )
        config.userContentController.addUserScript(script)
        let web = WKWebView(frame: .zero, configuration: config)
        web.navigationDelegate = self
        web.allowsBackForwardNavigationGestures = true
        webPage = web
        return web
    }

    /// Real page, worse materials: BananaPublic Charcoal, and color pictures saved like a bad JPEG.
    private static func vintageStyleScript() -> String {
        let face = pixeltaFontFaceCSS()
        let css = """
        \(face)
        * {
          font-family: "Pixelta", monospace !important;
          font-weight: normal !important;
          -webkit-font-smoothing: none !important;
        }
        img, video, canvas, svg:not(#bananabrowse-filters) {
          filter: url(#bananabrowse-90s) contrast(1.22) saturate(1.08) !important;
        }
        """
        let literal = css
            .replacingOccurrences(of: "\\", with: "\\\\")
            .replacingOccurrences(of: "`", with: "\\`")
            .replacingOccurrences(of: "${", with: "\\${")
        return """
        (function () {
          var css = `\(literal)`;
          function filters() {
            if (document.getElementById('bananabrowse-90s')) return;
            var svg = document.createElementNS('http://www.w3.org/2000/svg', 'svg');
            svg.id = 'bananabrowse-filters';
            svg.setAttribute('aria-hidden', 'true');
            svg.style.cssText = 'position:absolute;width:0;height:0;overflow:hidden';
            var filter = document.createElementNS('http://www.w3.org/2000/svg', 'filter');
            filter.id = 'bananabrowse-90s';
            filter.setAttribute('color-interpolation-filters', 'sRGB');
            var transfer = document.createElementNS('http://www.w3.org/2000/svg', 'feComponentTransfer');
            ['R', 'G', 'B'].forEach(function (channel) {
              var fn = document.createElementNS('http://www.w3.org/2000/svg', 'feFunc' + channel);
              fn.setAttribute('type', 'discrete');
              fn.setAttribute('tableValues', '0 0.14 0.28 0.42 0.57 0.71 0.85 1');
              transfer.appendChild(fn);
            });
            filter.appendChild(transfer);
            svg.appendChild(filter);
            document.documentElement.appendChild(svg);
          }
          function apply() {
            filters();
            var style = document.getElementById('bananabrowse-vintage');
            if (!style) {
              style = document.createElement('style');
              style.id = 'bananabrowse-vintage';
              (document.head || document.documentElement).appendChild(style);
            }
            style.textContent = css;
            scaleType();
          }
          function scaleType() {
            var nodes = document.querySelectorAll('html, body, body *');
            var sizes = [];
            var lines = [];
            for (var i = 0; i < nodes.length; i++) {
              var el = nodes[i];
              if (el.dataset && el.dataset.bbSized) {
                sizes.push(0);
                lines.push(0);
                continue;
              }
              var computed = getComputedStyle(el);
              sizes.push(parseFloat(computed.fontSize) || 0);
              var line = parseFloat(computed.lineHeight);
              lines.push(line || 0);
            }
            for (var j = 0; j < nodes.length; j++) {
              if (!sizes[j]) continue;
              nodes[j].style.setProperty('font-size', Math.round(sizes[j] * 1.5) + 'px', 'important');
              if (lines[j]) {
                nodes[j].style.setProperty('line-height', Math.round(lines[j] * 1.5) + 'px', 'important');
              }
              if (nodes[j].dataset) nodes[j].dataset.bbSized = '1';
            }
          }
          apply();
        })();
        """
    }

    /// Pixelta, the display face BananaPublic already ships.
    private static func pixeltaFontFaceCSS() -> String {
        guard let root = ClassicResources.resourceDirectoryURL else { return "" }
        let url = root.appendingPathComponent("Pixelta.ttf")
        guard let data = try? Data(contentsOf: url), !data.isEmpty else { return "" }
        let encoded = data.base64EncodedString()
        return """
        @font-face {
          font-family: "Pixelta";
          src: url(data:font/truetype;base64,\(encoded)) format("truetype");
          font-weight: normal;
          font-style: normal;
        }
        """
    }

    public func webView(_ webView: WKWebView, didStartProvisionalNavigation navigation: WKNavigation!) {
        refreshChrome()
    }

    public func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
        refreshChrome()
    }

    public func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: Error) {
        statusLabel?.stringValue = error.localizedDescription
        refreshChrome()
    }

    public func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: Error) {
        statusLabel?.stringValue = error.localizedDescription
        refreshChrome()
    }

    private func loadAddress(_ raw: String) {
        guard let withScheme = Self.normalizedAddress(raw),
              let url = URL(string: withScheme)
        else { return }
        webPage?.load(URLRequest(url: url))
    }

    /// Adds `https://` when the text has no scheme. Empty and unparsable text yield nil.
    private static func normalizedAddress(_ raw: String) -> String? {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }
        let withScheme = trimmed.contains("://") ? trimmed : "https://\(trimmed)"
        guard URL(string: withScheme) != nil else { return nil }
        return withScheme
    }

    // MARK: - NSTextViewDelegate (in-app navigation)

    public func textView(_ textView: NSTextView, clickedOnLink link: Any, at charIndex: Int) -> Bool {
        let urlString: String?
        if let url = link as? URL {
            urlString = url.absoluteString
        } else if let string = link as? String {
            urlString = string
        } else {
            urlString = nil
        }
        guard let urlString, !urlString.isEmpty else { return false }
        loadAddress(urlString)
        return true
    }

    private func navButton(
        named name: String,
        label: String,
        action: Selector,
        keyEquivalent: String = ""
    ) -> NSButton {
        let button = PixelNavButton()
        button.image = Self.navImage(named: name)
        button.target = self
        button.action = action
        button.keyEquivalent = keyEquivalent
        button.toolTip = label
        button.setAccessibilityLabel(label)
        let pixelSize = button.image?.representations.first?.size ?? NSSize(width: Self.navButtonSize, height: Self.navButtonSize)
        let aspect = pixelSize.height > 0 ? pixelSize.width / pixelSize.height : 1
        button.translatesAutoresizingMaskIntoConstraints = false
        button.widthAnchor.constraint(equalToConstant: (Self.navButtonSize * aspect).rounded()).isActive = true
        button.heightAnchor.constraint(equalToConstant: Self.navButtonSize).isActive = true
        return button
    }

    private static func navImage(named name: String) -> NSImage? {
        guard let url = Bundle.module.url(forResource: name, withExtension: "png"),
              let image = NSImage(contentsOf: url)
        else { return nil }
        let pixels = image.representations.first?.size ?? image.size
        let aspect = pixels.height > 0 ? pixels.width / pixels.height : 1
        image.size = NSSize(width: (navButtonSize * aspect).rounded(), height: navButtonSize)
        image.isTemplate = false
        return image
    }

    private func reloadBookmarkMenu() {
        bookmarkList = bookmarks.load()
        bookmarkTable?.reloadData()
    }

    @objc private func bookmarkClicked(_ sender: NSButton) {
        bookmarkList = bookmarks.load()
        var items: [ClassicPopupItem] = [
            ClassicPopupItem(title: "Add Bookmark", tag: Self.addBookmarkTag),
        ]
        if !bookmarkList.isEmpty {
            items.append(.separator())
            for (index, bookmark) in bookmarkList.enumerated() {
                items.append(ClassicPopupItem(title: bookmark.title, tag: index + 1))
            }
        }
        items.append(.separator())
        items.append(ClassicPopupItem(title: "Edit Bookmarks…", tag: Self.editBookmarksTag))

        guard let window = sender.window else { return }
        let buttonScreen = window.convertToScreen(sender.convert(sender.bounds, to: nil))
        ClassicPopupMenu.present(
            items: items,
            selectedTag: 0,
            at: NSPoint(x: buttonScreen.minX, y: buttonScreen.minY),
            isCompact: true,
            font: ClassicTypography.charcoal(ofSize: 12),
            minWidth: 180,
            onPick: { [weak self] tag in
                self?.bookmarkPicked(tag)
            }
        )
    }

    private func bookmarkPicked(_ tag: Int) {
        if tag == Self.addBookmarkTag {
            addCurrentBookmark()
            return
        }
        if tag == Self.editBookmarksTag {
            editBookmarksClicked()
            return
        }
        guard tag >= 1, tag <= bookmarkList.count else { return }
        let urlString = bookmarkList[tag - 1].urlString
        addressField?.stringValue = urlString
        loadAddress(urlString)
    }

    @objc private func editBookmarksClicked() {
        bookmarkList = bookmarks.load()
        if let bookmarkEditor {
            bookmarkTable?.reloadData()
            bookmarkEditor.makeKeyAndOrderFront(nil)
            return
        }

        let panel = ClassicWindow(title: "Bookmarks", contentSize: NSSize(width: 360, height: 280))
        panel.isUserResizable = false
        panel.isReleasedWhenClosed = false
        panel.delegate = self

        let table = NSTableView()
        table.headerView = nil
        table.rowHeight = 22
        table.allowsEmptySelection = true
        table.dataSource = self
        table.delegate = self
        let column = NSTableColumn(identifier: NSUserInterfaceItemIdentifier("bookmark"))
        column.width = 320
        table.addTableColumn(column)

        let scroll = ClassicScrollView()
        scroll.documentView = table
        scroll.hasVerticalScroller = true

        let delete = ClassicButton(title: "Delete")
        delete.target = self
        delete.action = #selector(deleteSelectedBookmark)
        delete.translatesAutoresizingMaskIntoConstraints = false

        let close = ClassicButton(title: "Close")
        close.target = self
        close.action = #selector(closeBookmarkEditor)
        close.translatesAutoresizingMaskIntoConstraints = false

        let content = panel.bodyView
        ClassicLayout.paintWindowBackground(content)
        content.addSubview(scroll)
        content.addSubview(delete)
        content.addSubview(close)

        NSLayoutConstraint.activate([
            scroll.leadingAnchor.constraint(equalTo: content.leadingAnchor, constant: 12),
            scroll.trailingAnchor.constraint(equalTo: content.trailingAnchor, constant: -12),
            scroll.topAnchor.constraint(equalTo: content.topAnchor, constant: 12),
            scroll.bottomAnchor.constraint(equalTo: delete.topAnchor, constant: -12),

            delete.leadingAnchor.constraint(equalTo: content.leadingAnchor, constant: 12),
            delete.bottomAnchor.constraint(equalTo: content.bottomAnchor, constant: -12),

            close.trailingAnchor.constraint(equalTo: content.trailingAnchor, constant: -12),
            close.centerYAnchor.constraint(equalTo: delete.centerYAnchor),
        ])

        bookmarkEditor = panel
        bookmarkTable = table
        table.reloadData()
        panel.center()
        panel.makeKeyAndOrderFront(nil)
    }

    @objc private func deleteSelectedBookmark() {
        guard let row = bookmarkTable?.selectedRow, bookmarkList.indices.contains(row) else { return }
        bookmarks.remove(id: bookmarkList[row].id)
        bookmarkList = bookmarks.load()
        bookmarkTable?.reloadData()
    }

    @objc private func closeBookmarkEditor() {
        bookmarkEditor?.close()
    }

    @objc private func backClicked() { webPage?.goBack() }
    @objc private func forwardClicked() { webPage?.goForward() }
    @objc private func stopClicked() { webPage?.stopLoading() }

    /// Wiby's surprise page meta-refreshes to a different indie site on each request.
    @objc private func diceClicked() {
        guard let url = URL(string: "https://wiby.me/surprise/") else { return }
        let request = URLRequest(
            url: url,
            cachePolicy: .reloadIgnoringLocalCacheData,
            timeoutInterval: 60
        )
        webPage?.load(request)
    }

    @objc private func cogClicked() {
        if let homeEditor {
            homeField?.stringValue = BananaBoatHomePage.urlString(in: pluginDefaults)
            homeEditor.makeKeyAndOrderFront(nil)
            return
        }

        let panel = ClassicWindow(title: "Home Page", contentSize: NSSize(width: 340, height: 120))
        panel.isUserResizable = false
        panel.isReleasedWhenClosed = false
        panel.delegate = self

        let label = ClassicLabel("Home website")
        let field = ClassicTextField(placeholder: BananaBoatHomePage.defaultURLString)
        field.stringValue = BananaBoatHomePage.urlString(in: pluginDefaults)
        field.target = self
        field.action = #selector(saveHomeClicked)

        let cancel = ClassicButton(title: "Cancel")
        cancel.target = self
        cancel.action = #selector(closeHomeEditor)

        let ok = ClassicButton(title: "OK", keyEquivalent: "\r")
        ok.target = self
        ok.action = #selector(saveHomeClicked)

        let content = panel.bodyView
        ClassicLayout.paintWindowBackground(content)
        content.addSubview(label)
        content.addSubview(field)
        content.addSubview(cancel)
        content.addSubview(ok)

        NSLayoutConstraint.activate([
            label.leadingAnchor.constraint(equalTo: content.leadingAnchor, constant: 12),
            label.trailingAnchor.constraint(equalTo: content.trailingAnchor, constant: -12),
            label.topAnchor.constraint(equalTo: content.topAnchor, constant: 12),

            field.leadingAnchor.constraint(equalTo: content.leadingAnchor, constant: 12),
            field.trailingAnchor.constraint(equalTo: content.trailingAnchor, constant: -12),
            field.topAnchor.constraint(equalTo: label.bottomAnchor, constant: 8),
            field.heightAnchor.constraint(equalToConstant: 24),

            ok.trailingAnchor.constraint(equalTo: content.trailingAnchor, constant: -12),
            ok.topAnchor.constraint(equalTo: field.bottomAnchor, constant: 12),

            cancel.trailingAnchor.constraint(equalTo: ok.leadingAnchor, constant: -8),
            cancel.centerYAnchor.constraint(equalTo: ok.centerYAnchor),
        ])

        homeEditor = panel
        homeField = field
        panel.defaultButtonCell = ok.cell as? NSButtonCell
        panel.center()
        panel.makeKeyAndOrderFront(nil)
        panel.makeFirstResponder(field)
    }

    @objc private func closeHomeEditor() {
        homeEditor?.close()
    }

    @objc private func saveHomeClicked() {
        guard homeEditor != nil else { return }
        let raw = homeField?.stringValue ?? ""
        if raw.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            BananaBoatHomePage.save("", defaults: pluginDefaults)
            homeField?.stringValue = BananaBoatHomePage.defaultURLString
            homeEditor?.close()
            statusLabel?.stringValue = "Home page set."
            return
        }
        guard let url = Self.normalizedAddress(raw) else {
            NSSound.beep()
            return
        }
        BananaBoatHomePage.save(url, defaults: pluginDefaults)
        homeField?.stringValue = url
        homeEditor?.close()
        statusLabel?.stringValue = "Home page set."
    }

    @objc private func goClicked() {
        loadAddress(addressField?.stringValue ?? "")
    }

    @objc private func addBookmarkClicked() {
        addCurrentBookmark()
    }

    private func addCurrentBookmark() {
        let url = webPage?.url?.absoluteString ?? addressField?.stringValue ?? ""
        guard !url.isEmpty else { return }
        let title = URL(string: url)?.host ?? url
        bookmarks.add(title: title, urlString: url)
        reloadBookmarkMenu()
        statusLabel?.stringValue = "Bookmark added."
    }

    private static func color(from raw: String) -> NSColor? {
        let value = raw.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        switch value {
        case "red": return .red
        case "blue": return .blue
        case "green": return .green
        case "black": return .black
        case "white": return .white
        case "gray", "grey": return .gray
        case "yellow": return .yellow
        case "purple": return .purple
        case "orange": return .orange
        default: break
        }
        if value.hasPrefix("#"), value.count == 7, let int = UInt32(value.dropFirst(), radix: 16) {
            let r = CGFloat((int >> 16) & 0xFF) / 255
            let g = CGFloat((int >> 8) & 0xFF) / 255
            let b = CGFloat(int & 0xFF) / 255
            return NSColor(calibratedRed: r, green: g, blue: b, alpha: 1)
        }
        return nil
    }

    public func windowWillClose(_ notification: Notification) {
        guard let window = notification.object as? NSWindow else { return }
        if window === bookmarkEditor {
            bookmarkEditor = nil
            bookmarkTable = nil
        }
        if window === homeEditor {
            homeEditor = nil
            homeField = nil
        }
    }

    public func numberOfRows(in tableView: NSTableView) -> Int {
        bookmarkList.count
    }

    public func tableView(_ tableView: NSTableView, viewFor tableColumn: NSTableColumn?, row: Int) -> NSView? {
        guard bookmarkList.indices.contains(row) else { return nil }
        let bookmark = bookmarkList[row]
        let id = NSUserInterfaceItemIdentifier("bookmark-cell")
        let cell = tableView.makeView(withIdentifier: id, owner: self) as? NSTableCellView ?? {
            let view = NSTableCellView()
            view.identifier = id
            let label = NSTextField(labelWithString: "")
            label.font = ClassicTypography.charcoal(ofSize: 12)
            label.textColor = ClassicColors.standard.bodyText
            label.translatesAutoresizingMaskIntoConstraints = false
            label.lineBreakMode = .byTruncatingTail
            view.addSubview(label)
            view.textField = label
            NSLayoutConstraint.activate([
                label.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 4),
                label.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -4),
                label.centerYAnchor.constraint(equalTo: view.centerYAnchor),
            ])
            return view
        }()
        cell.textField?.stringValue = bookmark.title
        cell.textField?.textColor = ClassicColors.standard.bodyText
        cell.textField?.toolTip = bookmark.urlString
        return cell
    }
}

/// Pixel toolbar button. Draws the bitmap with nearest-neighbor so the squares stay sharp.
private final class PixelNavButton: NSButton {
    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        isBordered = false
        imagePosition = .imageOnly
        setButtonType(.momentaryChange)
        focusRingType = .none
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func draw(_ dirtyRect: NSRect) {
        guard let image else { return }
        NSGraphicsContext.current?.imageInterpolation = .none
        var rect = bounds
        if isHighlighted {
            let down: CGFloat = isFlipped ? 2 : -2
            rect.origin.x += 2
            rect.origin.y += down
        }
        let fraction: CGFloat = isEnabled ? 1 : 0.72
        image.draw(in: rect, from: .zero, operation: .sourceOver, fraction: fraction)
    }
}

/// Remote `<img>` placeholder that swaps in once bytes arrive.
private final class BoatImageAttachment: NSTextAttachment {
    var remoteURL: URL?
    var htmlWidth: Int?
    var htmlHeight: Int?
}
