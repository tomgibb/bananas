import Foundation

/// How a background image is fitted onto the profile page.
public enum ProfileBackgroundImageFit: String, Equatable, CaseIterable {
    /// Scale to fill the page (default).
    case cover
    /// Repeat the image at its natural size.
    case tile
    /// Scale to fit inside the page without cropping.
    case contain

    public var title: String {
        switch self {
        case .cover: return "Cover"
        case .tile: return "Tile"
        case .contain: return "Contain"
        }
    }
}

/// Link color pairing for `.profile-link`. The colors themselves are
/// `.profile-link.dark` / `.profile-link.light` in `profile.html`.
public enum ProfileLinkColorScheme: String, Equatable, CaseIterable {
    /// Reads against a light page (stock default).
    case dark
    /// Reads against a dark page.
    case light

    public var title: String {
        switch self {
        case .dark: return "Dark"
        case .light: return "Light"
        }
    }

    /// Class written into `{{LINK_COLOR}}`.
    public var cssClass: String { rawValue }

    /// Hex used by `.profile-link.dark` / `.profile-link.light` in `profile.html`.
    public var hex: String {
        switch self {
        case .dark: return "#0051ff"
        case .light: return "#99ccff"
        }
    }
}

/// Structured BananaPublic style overrides (stored as generated CSS on `UserProfile.css`).
public struct ProfileStyleOverrides: Equatable {
    public var backgroundColor: String
    public var backgroundImageURL: String
    public var backgroundImageFit: ProfileBackgroundImageFit
    public var textColor: String
    public var linkColor: ProfileLinkColorScheme

    public init(
        backgroundColor: String = "",
        backgroundImageURL: String = "",
        backgroundImageFit: ProfileBackgroundImageFit = .cover,
        textColor: String = "",
        linkColor: ProfileLinkColorScheme = .dark
    ) {
        self.backgroundColor = backgroundColor
        self.backgroundImageURL = backgroundImageURL
        self.backgroundImageFit = backgroundImageFit
        self.textColor = textColor
        self.linkColor = linkColor
    }

    public var isEmpty: Bool {
        backgroundColor.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            && backgroundImageURL.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            && textColor.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            && linkColor == .dark
    }
}

/// Encode / decode style overrides for BananaPublic (stock shell stays in `profile.html`).
public enum ProfilePageCSS {
    /// Build sanitized CSS from the style form. Empty form → empty string (not published).
    public static func css(from overrides: ProfileStyleOverrides) -> String {
        var lines: [String] = []
        let bg = normalizeHex(overrides.backgroundColor)
        if !bg.isEmpty {
            lines.append("  background-color: \(bg);")
        }
        let imageURL = normalizeImageURL(overrides.backgroundImageURL)
        if !imageURL.isEmpty {
            let escaped = imageURL
                .replacingOccurrences(of: "\\", with: "\\\\")
                .replacingOccurrences(of: "\"", with: "\\\"")
            lines.append("  background-image: url(\"\(escaped)\");")
            switch overrides.backgroundImageFit {
            case .cover:
                lines.append("  background-size: cover;")
                lines.append("  background-repeat: no-repeat;")
                lines.append("  background-position: center;")
            case .tile:
                // Old-school tile: shrink to a fixed width so the pattern repeats densely.
                lines.append("  background-size: 200px auto;")
                lines.append("  background-repeat: repeat;")
            case .contain:
                lines.append("  background-size: contain;")
                lines.append("  background-repeat: no-repeat;")
                lines.append("  background-position: center;")
            }
        }
        let text = normalizeHex(overrides.textColor)
        if !text.isEmpty {
            lines.append("  color: \(text);")
        }
        // Which `.profile-link` class the page gets. `.dark` is the stock
        // default, so it stays out of the payload.
        if overrides.linkColor != .dark {
            lines.append("  --link-scheme: \(overrides.linkColor.rawValue);")
        }
        guard !lines.isEmpty else { return "" }
        return "body {\n" + lines.joined(separator: "\n") + "\n}\n"
    }

    /// Best-effort parse of stored CSS into the style form.
    public static func overrides(from css: String) -> ProfileStyleOverrides {
        let body = ruleBody(selector: "body", in: css)
        return ProfileStyleOverrides(
            backgroundColor: firstMatch(#"background-color\s*:\s*([^;}\n]+)"#, in: body).map(normalizeHex) ?? "",
            backgroundImageURL: extractURL(from: body),
            backgroundImageFit: extractFit(from: body),
            textColor: firstMatch(#"(?<!background-)color\s*:\s*([^;}\n]+)"#, in: body).map(normalizeHex) ?? "",
            linkColor: extractLinkScheme(from: body)
        )
    }

    /// Don’t persist blank overrides.
    public static func forPublish(_ css: String) -> String {
        let overrides = overrides(from: css)
        return Self.css(from: overrides)
    }

    public static func forPublish(overrides: ProfileStyleOverrides) -> String {
        css(from: overrides)
    }

    // MARK: - Parsing helpers

    private static func firstMatch(_ pattern: String, in text: String) -> String? {
        guard let regex = try? NSRegularExpression(pattern: pattern, options: .caseInsensitive) else {
            return nil
        }
        let range = NSRange(text.startIndex..., in: text)
        guard let match = regex.firstMatch(in: text, options: [], range: range),
              match.numberOfRanges > 1,
              let valueRange = Range(match.range(at: 1), in: text)
        else { return nil }
        return String(text[valueRange]).trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// Declarations inside `selector { … }`, so a rule's `color` can't be read as another's.
    private static func ruleBody(selector: String, in css: String) -> String {
        let escaped = NSRegularExpression.escapedPattern(for: selector)
        return firstMatch("(?:^|[};])\\s*\(escaped)\\s*\\{([^}]*)\\}", in: css) ?? ""
    }

    private static func extractLinkScheme(from body: String) -> ProfileLinkColorScheme {
        let raw = firstMatch(#"--link-scheme\s*:\s*([^;}\n]+)"#, in: body)?.lowercased() ?? ""
        return ProfileLinkColorScheme(rawValue: raw) ?? .dark
    }

    private static func extractURL(from css: String) -> String {
        // url("…") / url('…') / url(…)
        let patterns = [
            #"background-image\s*:\s*url\(\s*"([^"]+)"\s*\)"#,
            #"background-image\s*:\s*url\(\s*'([^']+)'\s*\)"#,
            #"background-image\s*:\s*url\(\s*([^\s)]+)\s*\)"#,
        ]
        for pattern in patterns {
            if let value = firstMatch(pattern, in: css) {
                return normalizeImageURL(value)
            }
        }
        return ""
    }

    private static func extractFit(from css: String) -> ProfileBackgroundImageFit {
        let repeatValue = firstMatch(#"background-repeat\s*:\s*([^;}\n]+)"#, in: css)?
            .lowercased() ?? ""
        // Any repeat mode other than no-repeat → tile.
        if !repeatValue.isEmpty, !repeatValue.contains("no-repeat"), repeatValue.contains("repeat") {
            return .tile
        }

        let sizeValue = firstMatch(#"background-size\s*:\s*([^;}\n]+)"#, in: css)?
            .lowercased() ?? ""
        if sizeValue == "contain" {
            return .contain
        }
        // `auto` or a fixed tile size like `200px auto`.
        if sizeValue == "auto" || sizeValue.contains("px") {
            return .tile
        }
        return .cover
    }

    /// Accept `#RGB` / `#RRGGBB` (case-insensitive). Empty or invalid → "".
    public static func normalizeHex(_ raw: String) -> String {
        var value = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        if value.hasPrefix("#") == false, value.range(of: #"^[0-9A-Fa-f]{3}([0-9A-Fa-f]{3})?$"#, options: .regularExpression) != nil {
            value = "#" + value
        }
        guard value.range(of: #"^#[0-9A-Fa-f]{3}([0-9A-Fa-f]{3})?$"#, options: .regularExpression) != nil else {
            return ""
        }
        return value.lowercased()
    }

    /// Allow http(s) image URLs only.
    public static func normalizeImageURL(_ raw: String) -> String {
        let value = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let url = URL(string: value),
              let scheme = url.scheme?.lowercased(),
              scheme == "http" || scheme == "https",
              url.host != nil
        else { return "" }
        return value
    }
}
