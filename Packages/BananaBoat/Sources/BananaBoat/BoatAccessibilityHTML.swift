import AppKit
import WebKit

/// Turns the live accessibility tree (the same one VoiceOver reads) into simple HTML.
enum BoatAccessibilityHTML {
    struct Snapshot {
        var html: String
        var nav: [BoatNavLink]
        var itemCount: Int
    }

    static func snapshot(of view: NSView) -> Snapshot? {
        let builder = Builder()
        builder.walk(view, landmark: .other, depth: 0)
        guard builder.itemCount > 0 else { return nil }
        return Snapshot(html: builder.html(), nav: builder.nav, itemCount: builder.itemCount)
    }

    private enum Landmark {
        case navigation
        case main
        case skip
        case other
    }

    private final class Builder {
        private var body: [String] = []
        private var seenContent: Set<String> = []
        private var seenNav: Set<String> = []
        var nav: [BoatNavLink] = []
        var itemCount = 0
        private var nodes = 0

        func walk(_ object: AnyObject, landmark: Landmark, depth: Int) {
            guard depth < 14, nodes < 2500, itemCount < 100 else { return }
            nodes += 1
            guard let element = object as? NSObject else { return }

            let role = roleString(element)
            let next = childLandmark(role, current: landmark)
            if next == .skip { return }

            if isHeading(role) {
                emitHeading(element, role: role, landmark: next)
            } else if isLink(role) {
                emitLink(element, landmark: next, asHeading: false)
            } else if isButton(role) {
                emitButton(element, landmark: next)
            }

            for child in children(of: element) {
                walk(child, landmark: next, depth: depth + 1)
            }
        }

        private func emitHeading(_ element: NSObject, role: String, landmark: Landmark) {
            guard landmark != .navigation else { return }
            let label = visibleLabel(element)
            guard label.count >= 8 else { return }
            let level = headingLevel(element, role: role)
            let tag = "h\(min(max(level, 1), 4))"
            if let url = linkURL(element) ?? firstLinkURL(element) {
                append("<\(tag)><a href=\"\(escape(url.absoluteString))\">\(escape(label))</a></\(tag)>", key: label)
            } else {
                append("<\(tag)>\(escape(label))</\(tag)>", key: label)
            }
        }

        private func emitLink(_ element: NSObject, landmark: Landmark, asHeading: Bool) {
            let label = visibleLabel(element)
            guard label.count >= 2, label.count <= 180 else { return }
            guard let url = linkURL(element) else { return }
            if landmark == .navigation {
                let key = label.lowercased()
                guard label.count <= 40, !seenNav.contains(key), nav.count < 24 else { return }
                seenNav.insert(key)
                nav.append(BoatNavLink(title: label, url: url.absoluteString))
                return
            }
            let tagOpen = asHeading ? "<h3>" : "<p>"
            let tagClose = asHeading ? "</h3>" : "</p>"
            append(
                "\(tagOpen)<a href=\"\(escape(url.absoluteString))\">\(escape(label))</a>\(tagClose)",
                key: label
            )
        }

        private func emitButton(_ element: NSObject, landmark: Landmark) {
            guard landmark != .navigation else { return }
            if let url = linkURL(element) ?? firstLinkURL(element) {
                emitLinkStandIn(label: visibleLabel(element), url: url)
                return
            }
            let label = visibleLabel(element)
            guard label.count >= 2, label.count <= 60 else { return }
            append("<p><b>\(escape(label))</b></p>", key: label)
        }

        private func emitLinkStandIn(label: String, url: URL) {
            guard label.count >= 2, label.count <= 180 else { return }
            append("<p><a href=\"\(escape(url.absoluteString))\">\(escape(label))</a></p>", key: label)
        }

        private func append(_ html: String, key: String) {
            let folded = key.lowercased()
            guard !seenContent.contains(folded) else { return }
            seenContent.insert(folded)
            body.append(html)
            itemCount += 1
        }

        func html() -> String {
            "<html><head></head><body>\(body.joined())</body></html>"
        }

        private func childLandmark(_ role: String, current: Landmark) -> Landmark {
            let value = role.lowercased()
            if value.contains("navigation") { return .navigation }
            if value.contains("main") { return .main }
            if value.contains("banner") || value.contains("contentinfo") || value.contains("complementary") {
                return .skip
            }
            return current
        }

        private func isLink(_ role: String) -> Bool {
            role.localizedCaseInsensitiveContains("link")
        }

        private func isButton(_ role: String) -> Bool {
            role.localizedCaseInsensitiveContains("button")
        }

        private func isHeading(_ role: String) -> Bool {
            role.localizedCaseInsensitiveContains("heading")
        }

        private func roleString(_ element: NSObject) -> String {
            if let role = stringAttribute(element, "AXRole"), !role.isEmpty {
                return role
            }
            if let role = stringAttribute(element, "AXRole") {
                return role
            }
            return ""
        }

        private func visibleLabel(_ element: NSObject) -> String {
            let candidates = [
                stringAttribute(element, "AXTitle"),
                stringAttribute(element, "AXDescription"),
                stringAttribute(element, "AXTitle"),
                stringAttribute(element, "AXValue"),
            ]
            for candidate in candidates {
                let cleaned = collapseDoubled(candidate ?? "")
                if cleaned.count >= 2 { return cleaned }
            }
            var words: [String] = []
            collectText(element, into: &words, depth: 0)
            return collapseDoubled(words.joined(separator: " "))
        }

        private func collectText(_ element: NSObject, into words: inout [String], depth: Int) {
            guard depth < 4, words.count < 12 else { return }
            let role = roleString(element)
            if role.localizedCaseInsensitiveContains("statictext") || role.isEmpty {
                if let text = stringAttribute(element, "AXValue") ?? stringAttribute(element, "AXDescription") {
                    let cleaned = text.trimmingCharacters(in: .whitespacesAndNewlines)
                    if !cleaned.isEmpty { words.append(cleaned) }
                }
            }
            if isLink(role) || isButton(role) || isHeading(role), depth > 0 { return }
            for child in children(of: element).prefix(8) {
                guard let child = child as? NSObject else { continue }
                collectText(child, into: &words, depth: depth + 1)
            }
        }

        private func linkURL(_ element: NSObject) -> URL? {
            if let url = attribute(element, "AXURL") as? URL { return url }
            if let string = stringAttribute(element, "AXURL") { return URL(string: string) }
            return nil
        }

        private func firstLinkURL(_ element: NSObject) -> URL? {
            for child in children(of: element).prefix(6) {
                guard let child = child as? NSObject else { continue }
                if let url = linkURL(child) { return url }
                if let url = firstLinkURL(child) { return url }
            }
            return nil
        }

        private func headingLevel(_ element: NSObject, role: String) -> Int {
            if let number = attribute(element, "AXHeadingLevel") as? NSNumber {
                return number.intValue
            }
            if let string = stringAttribute(element, "AXHeadingLevel"), let level = Int(string) {
                return level
            }
            return 2
        }

        private func children(of element: NSObject) -> [AnyObject] {
            if let children = attribute(element, "AXChildren") as? [AnyObject], !children.isEmpty {
                return children
            }
            return []
        }

        private func attribute(_ element: NSObject, _ name: String) -> Any? {
            element.accessibilityAttributeValue(NSAccessibility.Attribute(rawValue: name))
        }

        private func stringAttribute(_ element: NSObject, _ name: String) -> String? {
            switch attribute(element, name) {
            case let text as String:
                let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
                return trimmed.isEmpty ? nil : trimmed
            case let text as NSAttributedString:
                let trimmed = text.string.trimmingCharacters(in: .whitespacesAndNewlines)
                return trimmed.isEmpty ? nil : trimmed
            default:
                return nil
            }
        }

        private func collapseDoubled(_ title: String) -> String {
            let trimmed = title.replacingOccurrences(of: "\\s+", with: " ", options: .regularExpression)
                .trimmingCharacters(in: .whitespacesAndNewlines)
            guard trimmed.count >= 4, trimmed.count.isMultiple(of: 2) else { return trimmed }
            let half = trimmed.count / 2
            let left = String(trimmed.prefix(half))
            let right = String(trimmed.suffix(half))
            if left.compare(right, options: [.caseInsensitive, .diacriticInsensitive]) == .orderedSame {
                return left
            }
            return trimmed
        }

        private func escape(_ value: String) -> String {
            value
                .replacingOccurrences(of: "&", with: "&amp;")
                .replacingOccurrences(of: "<", with: "&lt;")
                .replacingOccurrences(of: ">", with: "&gt;")
                .replacingOccurrences(of: "\"", with: "&quot;")
        }
    }
}
