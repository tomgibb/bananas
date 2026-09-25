import Foundation
import Observation

/// Navigation, fetch, and parsed document state for BananaBrowse 2.2.
@MainActor
@Observable
public final class BananaBoatState {
    public static let vintageUserAgent = "Mozilla/3.0 (Win95; I)"
    public static let maxDownloadBytes = 512_000

    public var currentURL: String = ""
    public var historyStack: [String] = []
    public var forwardStack: [String] = []
    public var isFetching: Bool = false
    /// Human-readable phase while loading (hydrating scripts, distilling, etc.).
    public var loadPhase: String = "Ready."
    public var currentFragments: [BoatFragment] = []
    public var renderModel: BoatRenderModel = .empty
    /// Bumps whenever the viewport should rebuild.
    public private(set) var documentGeneration: Int = 0

    @ObservationIgnored
    public var onChange: (() -> Void)?

    @ObservationIgnored
    private var fetchTask: Task<Void, Never>?
    @ObservationIgnored
    private let session: URLSession

    public init(session: URLSession? = nil) {
        if let session {
            self.session = session
        } else {
            let config = URLSessionConfiguration.ephemeral
            config.timeoutIntervalForRequest = 20
            config.timeoutIntervalForResource = 30
            config.httpAdditionalHeaders = ["User-Agent": Self.vintageUserAgent]
            config.requestCachePolicy = .reloadIgnoringLocalCacheData
            self.session = URLSession(configuration: config)
        }
    }

    /// Raw bytes fetch — fallback when the JS hydrator cannot run.
    public func fetchHTML(from urlString: String) async throws -> String {
        guard let url = Self.normalizedURL(from: urlString) else {
            throw BananaBoatError.invalidURL(urlString)
        }
        guard let scheme = url.scheme?.lowercased(), scheme == "http" || scheme == "https" else {
            throw BananaBoatError.unsupportedScheme(url.scheme ?? "")
        }

        var request = URLRequest(url: url)
        request.setValue(Self.vintageUserAgent, forHTTPHeaderField: "User-Agent")
        request.timeoutInterval = 20

        let (data, response) = try await session.data(for: request)
        if let http = response as? HTTPURLResponse, !(200 ... 299).contains(http.statusCode) {
            throw BananaBoatError.httpStatus(http.statusCode)
        }
        let clipped = data.count > Self.maxDownloadBytes
            ? data.prefix(Self.maxDownloadBytes)
            : data
        return Self.decodeHTML(Data(clipped))
    }

    public func load(url: String) {
        let trimmed = url.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }

        fetchTask?.cancel()
        BoatDOMHydrator.shared.cancel()

        let previous = currentURL
        if !previous.isEmpty, previous != trimmed {
            historyStack.append(previous)
        }
        forwardStack.removeAll(keepingCapacity: true)
        currentURL = trimmed
        isFetching = true
        loadPhase = "Contacting host…"
        notify()

        fetchTask = Task { [weak self] in
            await self?.navigate(to: trimmed)
        }
    }

    public func back() {
        guard let destination = historyStack.popLast() else { return }
        fetchTask?.cancel()
        BoatDOMHydrator.shared.cancel()
        if !currentURL.isEmpty {
            forwardStack.append(currentURL)
        }
        currentURL = destination
        isFetching = true
        loadPhase = "Going back…"
        notify()
        fetchTask = Task { [weak self] in
            await self?.navigate(to: destination)
        }
    }

    public func forward() {
        guard let destination = forwardStack.popLast() else { return }
        fetchTask?.cancel()
        BoatDOMHydrator.shared.cancel()
        if !currentURL.isEmpty {
            historyStack.append(currentURL)
        }
        currentURL = destination
        isFetching = true
        loadPhase = "Going forward…"
        notify()
        fetchTask = Task { [weak self] in
            await self?.navigate(to: destination)
        }
    }

    public func stop() {
        fetchTask?.cancel()
        fetchTask = nil
        BoatDOMHydrator.shared.cancel()
        isFetching = false
        loadPhase = "Stopped."
        notify()
    }

    private func navigate(to urlString: String) async {
        guard let url = Self.normalizedURL(from: urlString) else {
            applyError("Invalid URL: \(urlString)")
            return
        }

        loadPhase = "Fetching feed…"
        notify()

        let html: String
        let baseURL: String

        do {
            let feed = try await BoatFeed.load(from: url)
            guard !Task.isCancelled else { return }
            html = feed.html
            baseURL = feed.baseURLString
        } catch is CancellationError {
            return
        } catch {
            guard !Task.isCancelled else { return }
            applyError(error.localizedDescription)
            return
        }

        guard !Task.isCancelled else { return }

        let model = await Task.detached(priority: .userInitiated) {
            BoatParser().renderModel(from: html, baseURLString: baseURL)
        }.value

        guard !Task.isCancelled else { return }
        apply(model: model)
    }

    private func applyError(_ message: String) {
        apply(
            model: BoatRenderModel(
                runs: [
                    BoatRenderRun(
                        text: "Network error: \(message)",
                        isShattered: true
                    ),
                ],
                fragmentCount: 1,
                hasBlink: false,
                hasShatter: true,
                hasImages: false,
                baseURLString: ""
            )
        )
        loadPhase = "Error."
    }

    private func apply(model: BoatRenderModel) {
        renderModel = model
        currentFragments = model.runs.enumerated().map { index, run in
            BoatFragment(
                id: index,
                text: run.text,
                isBold: run.isBold,
                isItalic: run.isItalic,
                isCentered: run.isCentered,
                isBlinking: run.isBlinking,
                isPreformatted: run.isPreformatted,
                isTeletype: run.isTeletype,
                isLink: run.isLink,
                textColor: run.textColor,
                linkURL: run.linkURL,
                imageURL: run.imageURL,
                imageAlt: run.imageAlt,
                imageWidth: run.imageWidth,
                imageHeight: run.imageHeight,
                headingLevel: run.headingLevel,
                isShattered: run.isShattered,
                layoutQuirkTriggered: run.layoutQuirkTriggered
            )
        }
        documentGeneration &+= 1
        isFetching = false
        loadPhase = model.hasImages
            ? "Document: done (\(model.fragmentCount) runs, loading images…)"
            : "Document: done (\(model.fragmentCount) runs)."
        notify()
    }

    private func notify() {
        onChange?()
    }

    /// Prepend harvested site-nav links as an in-page link bar before the article body.
    nonisolated static func embeddingSiteNav(_ links: [BoatNavLink], into html: String) -> String {
        guard !links.isEmpty else { return html }
        var seenTitles = Set<String>()
        var bar = "<p><b>Site:</b> "
        var wrote = 0
        for link in links.prefix(40) {
            let title = collapseDoubledLabel(link.title)
            let key = title.lowercased()
            guard title.count >= 2, !seenTitles.contains(key) else { continue }
            seenTitles.insert(key)
            if wrote > 0 { bar += " | " }
            bar += "<a href=\"\(escapeHTMLAttribute(link.url))\">\(escapeHTML(title))</a>"
            wrote += 1
            if wrote >= 24 { break }
        }
        guard wrote > 0 else { return html }
        bar += "</p><hr>\n"

        if let bodyRange = html.range(of: "<body", options: [.caseInsensitive]) {
            if let close = html[bodyRange.upperBound...].firstIndex(of: ">") {
                let insertAt = html.index(after: close)
                return html[..<insertAt] + "\n" + bar + html[insertAt...]
            }
        }
        return bar + html
    }

    /// ESPN-style a11y duplicates: "SportsSports" → "Sports".
    nonisolated static func collapseDoubledLabel(_ title: String) -> String {
        let t = title.replacingOccurrences(of: "\\s+", with: " ", options: .regularExpression)
            .trimmingCharacters(in: .whitespacesAndNewlines)
        guard t.count >= 4, t.count.isMultiple(of: 2) else { return t }
        let half = t.count / 2
        let a = String(t.prefix(half))
        let b = String(t.suffix(half))
        if a.compare(b, options: [.caseInsensitive, .diacriticInsensitive]) == .orderedSame {
            return a
        }
        return t
    }

    nonisolated private static func escapeHTML(_ value: String) -> String {
        value
            .replacingOccurrences(of: "&", with: "&amp;")
            .replacingOccurrences(of: "<", with: "&lt;")
            .replacingOccurrences(of: ">", with: "&gt;")
    }

    nonisolated private static func escapeHTMLAttribute(_ value: String) -> String {
        escapeHTML(value).replacingOccurrences(of: "\"", with: "&quot;")
    }

    private static func normalizedURL(from string: String) -> URL? {
        let trimmed = string.trimmingCharacters(in: .whitespacesAndNewlines)
        if let url = URL(string: trimmed), url.scheme != nil {
            return url
        }
        return URL(string: "http://\(trimmed)")
    }

    private static func decodeHTML(_ data: Data) -> String {
        if let utf8 = String(data: data, encoding: .utf8) {
            return utf8
        }
        return String(data: data, encoding: .isoLatin1) ?? ""
    }
}

public enum BananaBoatError: Error, LocalizedError, Equatable {
    case invalidURL(String)
    case unsupportedScheme(String)
    case httpStatus(Int)

    public var errorDescription: String? {
        switch self {
        case .invalidURL(let value):
            return "Invalid URL: \(value)"
        case .unsupportedScheme(let scheme):
            return "Unsupported scheme: \(scheme)"
        case .httpStatus(let code):
            return "HTTP \(code)"
        }
    }
}
