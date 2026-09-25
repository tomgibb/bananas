import Foundation

/// A site's RSS or Atom feed, rendered as simple HTML.
struct BoatFeedDocument: Sendable {
    var html: String
    var baseURLString: String
}

enum BoatFeed {
    private static let userAgent =
        "Mozilla/5.0 (Macintosh; Intel Mac OS X 14_0) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/17.0 Safari/605.1.15"
    private static let probeBytes = 120_000
    private static let feedBytes = 800_000

    static func load(from pageURL: URL) async throws -> BoatFeedDocument {
        let (data, response) = try await fetch(pageURL, limit: probeBytes)
        let body = String(data: data, encoding: .utf8) ?? String(data: data, encoding: .isoLatin1) ?? ""
        let finalURL = response.url ?? pageURL
        let contentType = (response as? HTTPURLResponse)?.value(forHTTPHeaderField: "Content-Type") ?? ""

        if isFeed(contentType: contentType, body: body, url: finalURL) {
            let parsed = parse(xml: body, feedURL: finalURL)
            if !parsed.items.isEmpty { return document(parsed, feedURL: finalURL) }
        }

        if let feedURL = discoverFeedURL(in: body, base: finalURL) ?? knownFeedURL(for: finalURL) {
            if let document = try? await loadFeed(feedURL) {
                return document
            }
        }

        for guess in guessedFeedURLs(for: finalURL) {
            if let document = try? await loadFeed(guess) {
                return document
            }
        }

        if let headlines = headlineDocument(html: body, base: finalURL) {
            return headlines
        }

        throw BoatFeedError.noFeed
    }

    /// Publishers that still ship a feed without advertising it on the page.
    static func knownFeedURL(for pageURL: URL) -> URL? {
        let host = (pageURL.host ?? "").lowercased().replacingOccurrences(of: "www.", with: "")
        let table: [String: String] = [
            "nytimes.com": "https://rss.nytimes.com/services/xml/rss/nyt/HomePage.xml",
            "espn.com": "https://www.espn.com/espn/rss/news",
            "bbc.com": "https://feeds.bbci.co.uk/news/rss.xml",
            "bbc.co.uk": "https://feeds.bbci.co.uk/news/rss.xml",
            "theguardian.com": "https://www.theguardian.com/world/rss",
            "npr.org": "https://feeds.npr.org/1001/rss.xml",
            "washingtonpost.com": "https://feeds.washingtonpost.com/rss/national",
        ]
        guard let raw = table[host] else { return nil }
        return URL(string: raw)
    }

    static func guessedFeedURLs(for pageURL: URL) -> [URL] {
        guard var parts = URLComponents(url: pageURL, resolvingAgainstBaseURL: false) else { return [] }
        parts.query = nil
        parts.fragment = nil
        let paths = ["/feed", "/rss", "/feed.xml", "/rss.xml", "/atom.xml"]
        return paths.compactMap { path in
            parts.path = path
            return parts.url
        }
    }

    /// Feed-shaped list from headings and long links already in the HTML.
    static func headlineDocument(html: String, base: URL) -> BoatFeedDocument? {
        var items: [(title: String, href: String?)] = []
        var seen = Set<String>()
        let patterns = [
            (#"<h[1-3]\b[^>]*>(.*?)</h[1-3]>"#, true),
            (#"<a\b[^>]*href\s*=\s*["']([^"']+)["'][^>]*>(.*?)</a>"#, false),
        ]
        for (pattern, isHeading) in patterns {
            guard let regex = try? NSRegularExpression(pattern: pattern, options: [.caseInsensitive, .dotMatchesLineSeparators]) else {
                continue
            }
            let range = NSRange(html.startIndex..., in: html)
            for match in regex.matches(in: html, range: range).prefix(80) {
                let titleRange = Range(match.range(at: isHeading ? 1 : 2), in: html)
                let hrefRange = isHeading ? nil : Range(match.range(at: 1), in: html)
                guard let titleRange else { continue }
                let title = stripTags(String(html[titleRange]))
                guard title.count >= 24, title.count <= 180 else { continue }
                let key = title.lowercased()
                guard !seen.contains(key) else { continue }
                seen.insert(key)
                let href = hrefRange.map { String(html[$0]) }
                items.append((title, href))
                if items.count >= 20 { break }
            }
            if items.count >= 8 { break }
        }
        guard items.count >= 3 else { return nil }
        var parts = ["<html><head></head><body>"]
        parts.append("<h1>\(escape(base.host ?? "Page"))</h1>")
        for item in items {
            if let href = item.href, let absolute = URL(string: href, relativeTo: base)?.absoluteString {
                parts.append("<h2><a href=\"\(escape(absolute))\">\(escape(item.title))</a></h2>")
            } else {
                parts.append("<h2>\(escape(item.title))</h2>")
            }
        }
        parts.append("</body></html>")
        return BoatFeedDocument(html: parts.joined(), baseURLString: base.absoluteString)
    }

    private static func loadFeed(_ feedURL: URL) async throws -> BoatFeedDocument? {
        let (feedData, feedResponse) = try await fetch(feedURL, limit: feedBytes)
        let xml = String(data: feedData, encoding: .utf8)
            ?? String(data: feedData, encoding: .isoLatin1)
            ?? ""
        let resolved = feedResponse.url ?? feedURL
        let parsed = parse(xml: xml, feedURL: resolved)
        guard !parsed.items.isEmpty else { return nil }
        return document(parsed, feedURL: resolved)
    }

    static func discoverFeedURL(in html: String, base: URL) -> URL? {
        let head = html.prefix(80_000)
        let pattern = #"<link\b[^>]*>"#
        guard let regex = try? NSRegularExpression(pattern: pattern, options: [.caseInsensitive]) else {
            return nil
        }
        let ns = String(head)
        let range = NSRange(ns.startIndex..., in: ns)
        for match in regex.matches(in: ns, range: range) {
            guard let tagRange = Range(match.range, in: ns) else { continue }
            let tag = String(ns[tagRange])
            let rel = attribute("rel", in: tag)?.lowercased() ?? ""
            let type = attribute("type", in: tag)?.lowercased() ?? ""
            guard rel.contains("alternate") else { continue }
            guard type.contains("rss") || type.contains("atom") || type.contains("xml") else { continue }
            guard let href = attribute("href", in: tag),
                  let url = URL(string: href, relativeTo: base)?.absoluteURL
            else { continue }
            return url
        }
        return nil
    }

    static func parse(xml: String, feedURL: URL) -> ParsedFeed {
        let parser = FeedParser(feedURL: feedURL)
        let xmlParser = XMLParser(data: Data(xml.utf8))
        xmlParser.delegate = parser
        xmlParser.parse()
        return parser.feed
    }

    private static func document(_ feed: ParsedFeed, feedURL: URL) -> BoatFeedDocument {
        var parts = ["<html><head></head><body>"]
        let title = feed.title.isEmpty ? (feedURL.host ?? "Feed") : feed.title
        parts.append("<h1>\(escape(title))</h1>")
        for item in feed.items.prefix(25) {
            if let image = item.imageURL, !image.isEmpty {
                parts.append("<p><img src=\"\(escape(image))\" alt=\"\"></p>")
            }
            let headline = item.title.isEmpty ? (item.link ?? "Untitled") : item.title
            if let link = item.link, !link.isEmpty {
                parts.append("<h2><a href=\"\(escape(link))\">\(escape(headline))</a></h2>")
            } else {
                parts.append("<h2>\(escape(headline))</h2>")
            }
            if !item.summary.isEmpty {
                parts.append("<p>\(escape(item.summary))</p>")
            }
        }
        parts.append("</body></html>")
        return BoatFeedDocument(html: parts.joined(), baseURLString: feedURL.absoluteString)
    }

    private static func fetch(_ url: URL, limit: Int) async throws -> (Data, URLResponse) {
        var request = URLRequest(url: url)
        request.timeoutInterval = 12
        request.setValue(userAgent, forHTTPHeaderField: "User-Agent")
        let (data, response) = try await URLSession.shared.data(for: request)
        if let http = response as? HTTPURLResponse, !(200 ... 299).contains(http.statusCode) {
            throw BoatFeedError.httpStatus(http.statusCode)
        }
        if data.count > limit {
            return (Data(data.prefix(limit)), response)
        }
        return (data, response)
    }

    private static func isFeed(contentType: String, body: String, url: URL) -> Bool {
        let type = contentType.lowercased()
        if type.contains("rss") || type.contains("atom") || type.contains("xml") { return true }
        let path = url.path.lowercased()
        if path.hasSuffix(".xml") || path.hasSuffix(".rss") || path.contains("/rss") || path.contains("/feed") {
            return true
        }
        let start = body.prefix(400).lowercased()
        return start.contains("<rss") || start.contains("<feed")
    }

    private static func attribute(_ name: String, in tag: String) -> String? {
        let pattern = #"\b\#(name)\s*=\s*("([^"]*)"|'([^']*)')"#
        guard let regex = try? NSRegularExpression(pattern: pattern, options: [.caseInsensitive]) else {
            return nil
        }
        let range = NSRange(tag.startIndex..., in: tag)
        guard let match = regex.firstMatch(in: tag, range: range) else { return nil }
        if let inner = Range(match.range(at: 2), in: tag), !inner.isEmpty {
            return String(tag[inner])
        }
        if let inner = Range(match.range(at: 3), in: tag), !inner.isEmpty {
            return String(tag[inner])
        }
        return nil
    }

    private static func stripTags(_ html: String) -> String {
        html.replacingOccurrences(of: "<[^>]+>", with: " ", options: .regularExpression)
            .replacingOccurrences(of: "&amp;", with: "&")
            .replacingOccurrences(of: "&nbsp;", with: " ")
            .replacingOccurrences(of: "\\s+", with: " ", options: .regularExpression)
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private static func escape(_ value: String) -> String {
        value
            .replacingOccurrences(of: "&", with: "&amp;")
            .replacingOccurrences(of: "<", with: "&lt;")
            .replacingOccurrences(of: ">", with: "&gt;")
            .replacingOccurrences(of: "\"", with: "&quot;")
    }
}

struct ParsedFeed: Sendable {
    var title: String = ""
    var items: [ParsedFeedItem] = []
}

struct ParsedFeedItem: Sendable {
    var title: String = ""
    var link: String?
    var summary: String = ""
    var imageURL: String?
}

enum BoatFeedError: Error, LocalizedError {
    case noFeed
    case httpStatus(Int)

    var errorDescription: String? {
        switch self {
        case .noFeed: return "No RSS or Atom feed on this site."
        case .httpStatus(let code): return "HTTP \(code)"
        }
    }
}

private final class FeedParser: NSObject, XMLParserDelegate {
    var feed = ParsedFeed()
    private let feedURL: URL
    private var stack: [String] = []
    private var text = ""
    private var item: ParsedFeedItem?
    private var inItem = false

    init(feedURL: URL) {
        self.feedURL = feedURL
    }

    func parser(_ parser: XMLParser, didStartElement elementName: String, namespaceURI: String?, qualifiedName qName: String?, attributes attributeDict: [String: String] = [:]) {
        let name = elementName.lowercased()
        stack.append(name)
        text = ""
        if name == "item" || name == "entry" {
            inItem = true
            item = ParsedFeedItem()
        }
        if inItem, name == "link" {
            if let href = attributeDict["href"], !href.isEmpty, item?.link == nil {
                item?.link = absolute(href)
            }
        }
        if inItem, name == "enclosure" || name == "content" || name == "thumbnail" {
            if let url = attributeDict["url"], looksLikeImage(url, type: attributeDict["type"]) {
                item?.imageURL = absolute(url)
            }
        }
    }

    func parser(_ parser: XMLParser, foundCharacters string: String) {
        text += string
    }

    func parser(_ parser: XMLParser, foundCDATA CDATABlock: Data) {
        if let string = String(data: CDATABlock, encoding: .utf8) {
            text += string
        }
    }

    func parser(_ parser: XMLParser, didEndElement elementName: String, namespaceURI: String?, qualifiedName qName: String?) {
        let name = elementName.lowercased()
        let value = text.trimmingCharacters(in: .whitespacesAndNewlines)
        if inItem {
            switch name {
            case "title":
                if item?.title.isEmpty == true { item?.title = strip(value) }
            case "link":
                if item?.link == nil, value.contains("http") { item?.link = absolute(value) }
            case "description", "summary":
                if item?.summary.isEmpty == true {
                    if item?.imageURL == nil, let src = firstImage(in: value) {
                        item?.imageURL = absolute(src)
                    }
                    item?.summary = clip(strip(value))
                }
            case "item", "entry":
                if let item, !item.title.isEmpty || item.link != nil {
                    feed.items.append(item)
                }
                self.item = nil
                inItem = false
            default:
                break
            }
        } else if name == "title", feed.title.isEmpty {
            feed.title = strip(value)
        }
        if stack.last == name { stack.removeLast() }
        text = ""
    }

    private func absolute(_ raw: String) -> String {
        URL(string: raw, relativeTo: feedURL)?.absoluteString ?? raw
    }

    private func looksLikeImage(_ url: String, type: String?) -> Bool {
        let type = (type ?? "").lowercased()
        if type.hasPrefix("image/") { return true }
        let lower = url.lowercased()
        return lower.contains(".jpg") || lower.contains(".jpeg") || lower.contains(".png")
            || lower.contains(".gif") || lower.contains(".webp")
    }

    private func firstImage(in html: String) -> String? {
        guard let regex = try? NSRegularExpression(
            pattern: #"<img\b[^>]*\bsrc\s*=\s*["']([^"']+)["']"#,
            options: [.caseInsensitive]
        ) else { return nil }
        let range = NSRange(html.startIndex..., in: html)
        guard let match = regex.firstMatch(in: html, range: range),
              let src = Range(match.range(at: 1), in: html)
        else { return nil }
        return String(html[src])
    }

    private func strip(_ html: String) -> String {
        var text = html.replacingOccurrences(of: "<[^>]+>", with: " ", options: .regularExpression)
        let entities = ["&nbsp;": " ", "&amp;": "&", "&lt;": "<", "&gt;": ">", "&quot;": "\"", "&#39;": "'"]
        for (entity, plain) in entities {
            text = text.replacingOccurrences(of: entity, with: plain)
        }
        return text.replacingOccurrences(of: "\\s+", with: " ", options: .regularExpression)
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private func clip(_ text: String) -> String {
        if text.count <= 280 { return text }
        return String(text.prefix(277)) + "…"
    }
}
