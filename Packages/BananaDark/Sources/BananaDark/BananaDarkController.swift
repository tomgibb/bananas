import AppKit
import AppPlugins
import ChatCore
import ClassicUI
import WebKit

public final class BananaDarkController: NSViewController, PluginContentControlling {
    public static let launcherSize = NSSize(width: 360, height: 140)

    private static let sceneKey = "scene"

    private var appearance: Appearance
    private let defaults: PluginDefaults
    private var scene: BananaDarkScene

    private let launcherRoot = NSView()
    private var titleLabel: NSTextField?
    private var taglineLabel: NSTextField?
    private var launchButton: NSButton?
    private var creditsButton: NSButton?

    private var webView: WKWebView?
    private var eventMonitor: Any?
    private var fullscreenWindow: NSWindow?
    private var isFullscreen = false
    private var didAutoLaunch = false

    public init(appearance: Appearance, defaults: PluginDefaults) {
        self.appearance = appearance
        self.defaults = defaults
        self.scene = BananaDarkScene.available.first ?? .flyingToasters
        defaults.set(self.scene.rawValue, forKey: Self.sceneKey)
        super.init(nibName: nil, bundle: nil)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    deinit {
        tearDown()
    }

    public override func loadView() {
        view = NSView(frame: NSRect(origin: .zero, size: Self.launcherSize))
        view.wantsLayer = true
    }

    public override func viewDidLoad() {
        super.viewDidLoad()
        buildLauncher()
        applyAppearance(appearance)
    }

    public override func viewDidAppear() {
        super.viewDidAppear()
        installKeyMonitor()
        guard !didAutoLaunch else { return }
        didAutoLaunch = true
        // Wait a tick so the host window exists, then cover the screen.
        DispatchQueue.main.async { [weak self] in
            self?.launchFromMenu()
        }
    }

    public override func viewWillDisappear() {
        super.viewWillDisappear()
        if !isFullscreen {
            exitFullscreen()
            removeKeyMonitor()
        }
    }

    public func applyAppearance(_ appearance: Appearance) {
        self.appearance = appearance
        let classic = appearance == .classic
        if classic {
            view.layer?.backgroundColor = ClassicColors.standard.windowBackground.cgColor
            titleLabel?.textColor = ClassicColors.standard.bodyText
            taglineLabel?.textColor = ClassicColors.standard.bodyText
        } else {
            view.layer?.backgroundColor = NSColor.windowBackgroundColor.cgColor
            titleLabel?.textColor = .labelColor
            taglineLabel?.textColor = .secondaryLabelColor
        }
        titleLabel?.font = ClassicTypography.charcoal(ofSize: 22)
        taglineLabel?.font = ClassicTypography.genevaExact(ofSize: 14)
        rebuildLauncherButtons(classic: classic)
    }

    func tearDown() {
        removeKeyMonitor()
        exitFullscreen()
        webView?.navigationDelegate = nil
        webView?.loadHTMLString("", baseURL: nil)
        webView = nil
    }

    // MARK: - Launcher

    private func buildLauncher() {
        launcherRoot.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(launcherRoot)
        NSLayoutConstraint.activate([
            launcherRoot.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            launcherRoot.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            launcherRoot.topAnchor.constraint(equalTo: view.topAnchor),
            launcherRoot.bottomAnchor.constraint(equalTo: view.bottomAnchor),
        ])

        let title = NSTextField(labelWithString: "BananaDark")
        title.translatesAutoresizingMaskIntoConstraints = false
        title.alignment = .center
        title.font = ClassicTypography.charcoal(ofSize: 22)
        launcherRoot.addSubview(title)
        titleLabel = title

        let tagline = NSTextField(labelWithString: "Only you can save your screen.")
        tagline.translatesAutoresizingMaskIntoConstraints = false
        tagline.alignment = .center
        tagline.font = ClassicTypography.genevaExact(ofSize: 14)
        launcherRoot.addSubview(tagline)
        taglineLabel = tagline

        NSLayoutConstraint.activate([
            title.centerXAnchor.constraint(equalTo: launcherRoot.centerXAnchor),
            title.topAnchor.constraint(equalTo: launcherRoot.topAnchor, constant: 14),
            title.leadingAnchor.constraint(greaterThanOrEqualTo: launcherRoot.leadingAnchor, constant: 12),
            title.trailingAnchor.constraint(lessThanOrEqualTo: launcherRoot.trailingAnchor, constant: -12),

            tagline.centerXAnchor.constraint(equalTo: launcherRoot.centerXAnchor),
            tagline.topAnchor.constraint(equalTo: title.bottomAnchor, constant: 6),
            tagline.leadingAnchor.constraint(greaterThanOrEqualTo: launcherRoot.leadingAnchor, constant: 12),
            tagline.trailingAnchor.constraint(lessThanOrEqualTo: launcherRoot.trailingAnchor, constant: -12),
        ])

        rebuildLauncherButtons(classic: appearance == .classic)
    }

    private func rebuildLauncherButtons(classic: Bool) {
        launchButton?.removeFromSuperview()
        creditsButton?.removeFromSuperview()

        let launch = makeBarButton(title: "Launch", classic: classic, action: #selector(launchClicked(_:)))
        let credits = makeBarButton(title: "Credits", classic: classic, action: #selector(creditsClicked(_:)))
        launchButton = launch
        creditsButton = credits
        launcherRoot.addSubview(launch)
        launcherRoot.addSubview(credits)

        NSLayoutConstraint.activate([
            launch.trailingAnchor.constraint(equalTo: launcherRoot.centerXAnchor, constant: -5),
            launch.bottomAnchor.constraint(equalTo: launcherRoot.bottomAnchor, constant: -18),

            credits.leadingAnchor.constraint(equalTo: launcherRoot.centerXAnchor, constant: 5),
            credits.centerYAnchor.constraint(equalTo: launch.centerYAnchor),
        ])
    }

    private func makeBarButton(title: String, classic: Bool, action: Selector) -> NSButton {
        let geneva = ClassicTypography.genevaExact(ofSize: 18)
        if classic {
            let button = ClassicButton(title: title)
            button.font = geneva
            button.target = self
            button.action = action
            return button
        }
        let button = NSButton(title: title, target: self, action: action)
        button.translatesAutoresizingMaskIntoConstraints = false
        button.controlSize = .regular
        button.font = geneva
        button.bezelStyle = .rounded
        return button
    }

    // MARK: - Saver stage

    private func ensureWebView() -> WKWebView {
        if let webView { return webView }
        let config = WKWebViewConfiguration()
        let web = WKWebView(frame: .zero, configuration: config)
        web.translatesAutoresizingMaskIntoConstraints = false
        if #available(macOS 12.0, *) {
            web.underPageBackgroundColor = .black
        }
        web.setValue(true, forKey: "drawsBackground")
        web.navigationDelegate = self
        webView = web
        return web
    }

    private func loadScene() {
        let web = ensureWebView()
        guard let root = Self.resourcesRoot else {
            web.loadHTMLString(
                "<html><body style='background:#111;color:#fff;font:18px sans-serif;padding:24px'>BananaDark resources missing.</body></html>",
                baseURL: nil
            )
            return
        }
        let html = root
            .appendingPathComponent("all", isDirectory: true)
            .appendingPathComponent("\(scene.rawValue).html", isDirectory: false)
        guard FileManager.default.fileExists(atPath: html.path) else {
            web.loadHTMLString(
                "<html><body style='background:#111;color:#fff;font:18px sans-serif;padding:24px'>Missing \(scene.htmlFileName)</body></html>",
                baseURL: nil
            )
            return
        }
        // Read access to the after-dark root so `../img/…`, `../fonts/…`, and `base.css` resolve.
        web.loadFileURL(html, allowingReadAccessTo: root)
    }

    /// Vendored after-dark-css root (`all/`, `img/`, `fonts/`) inside the module bundle.
    private static let resourcesRoot: URL? = {
        if let url = Bundle.module.url(forResource: "after-dark", withExtension: nil) {
            return url
        }
        guard let resourceURL = Bundle.module.resourceURL else { return nil }
        let copied = resourceURL.appendingPathComponent("after-dark", isDirectory: true)
        if FileManager.default.fileExists(atPath: copied.appendingPathComponent("all").path) {
            return copied
        }
        return nil
    }()

    // MARK: - Actions

    /// Menu or Launch: start on the first available module full screen.
    func launchFromMenu() {
        scene = BananaDarkScene.available.first ?? .flyingToasters
        defaults.set(scene.rawValue, forKey: Self.sceneKey)
        if isFullscreen {
            loadScene()
        } else {
            enterFullscreen()
        }
    }

    @objc private func launchClicked(_ sender: Any?) {
        launchFromMenu()
    }

    @objc private func creditsClicked(_ sender: Any?) {
        let alert = NSAlert()
        alert.messageText = "BananaDark"
        alert.informativeText = """
        CSS recreations by Bryan Braun (after-dark-css, MIT License).
        https://github.com/bryanbraun/after-dark-css

        This plugin vendors that package and shows it in WKWebView.

        Inspired by the original After Dark screensavers.
        After Dark and its artwork are © Berkeley Systems Inc.
        """
        alert.alertStyle = .informational
        alert.addButton(withTitle: "OK")
        if let window = fullscreenWindow ?? view.window {
            alert.beginSheetModal(for: window)
        } else {
            alert.runModal()
        }
    }

    private func applyScene(_ next: BananaDarkScene) {
        guard next != scene else { return }
        scene = next
        defaults.set(next.rawValue, forKey: Self.sceneKey)
        if isFullscreen {
            loadScene()
        }
    }

    private func stepScene(by delta: Int) {
        let scenes = BananaDarkScene.available
        guard !scenes.isEmpty else { return }
        let index = scenes.firstIndex(of: scene) ?? 0
        let next = (index + delta + scenes.count) % scenes.count
        applyScene(scenes[next])
    }

    // MARK: - Fullscreen

    private func installKeyMonitor() {
        removeKeyMonitor()
        eventMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
            guard let self else { return event }
            let ours = self.view.window?.isKeyWindow == true || self.fullscreenWindow?.isKeyWindow == true
            guard ours else { return event }

            if self.isFullscreen {
                // Left / Right arrows cycle available savers.
                if event.keyCode == 123 {
                    self.stepScene(by: -1)
                    return nil
                }
                if event.keyCode == 124 {
                    self.stepScene(by: 1)
                    return nil
                }
                if event.keyCode == 53 {
                    self.exitFullscreen()
                    return nil
                }
            } else if event.keyCode == 36 || event.keyCode == 49 {
                // Return / Space launches from the small window.
                self.enterFullscreen()
                return nil
            }
            return event
        }
    }

    private func removeKeyMonitor() {
        if let eventMonitor {
            NSEvent.removeMonitor(eventMonitor)
            self.eventMonitor = nil
        }
    }

    private func enterFullscreen() {
        guard !isFullscreen else { return }
        let screen = view.window?.screen ?? NSScreen.main
        guard let screen else { return }

        let active = BananaDarkScene.available
        if !active.contains(scene), let first = active.first {
            scene = first
            defaults.set(scene.rawValue, forKey: Self.sceneKey)
        }

        let web = ensureWebView()
        loadScene()

        let window = NSWindow(
            contentRect: screen.frame,
            styleMask: .borderless,
            backing: .buffered,
            defer: false
        )
        window.isOpaque = true
        window.backgroundColor = .black
        window.level = NSWindow.Level(rawValue: Int(CGWindowLevelForKey(.mainMenuWindow)) + 1)
        window.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]

        let content = NSView(frame: screen.frame)
        content.wantsLayer = true
        content.layer?.backgroundColor = NSColor.black.cgColor
        window.contentView = content
        content.addSubview(web)
        web.translatesAutoresizingMaskIntoConstraints = false
        NSLayoutConstraint.activate([
            web.leadingAnchor.constraint(equalTo: content.leadingAnchor),
            web.trailingAnchor.constraint(equalTo: content.trailingAnchor),
            web.topAnchor.constraint(equalTo: content.topAnchor),
            web.bottomAnchor.constraint(equalTo: content.bottomAnchor),
        ])

        window.makeKeyAndOrderFront(nil)
        fullscreenWindow = window
        isFullscreen = true
        window.makeFirstResponder(web)
        view.window?.orderBack(nil)
    }

    private func exitFullscreen() {
        guard isFullscreen else { return }
        webView?.removeFromSuperview()
        fullscreenWindow?.orderOut(nil)
        fullscreenWindow = nil
        isFullscreen = false
        view.window?.makeKeyAndOrderFront(nil)
        view.window?.makeFirstResponder(launchButton)
    }
}

extension BananaDarkController: WKNavigationDelegate {
    public func webView(
        _ webView: WKWebView,
        decidePolicyFor navigationAction: WKNavigationAction,
        decisionHandler: @escaping (WKNavigationActionPolicy) -> Void
    ) {
        if navigationAction.navigationType == .linkActivated {
            decisionHandler(.cancel)
            return
        }
        decisionHandler(.allow)
    }
}
