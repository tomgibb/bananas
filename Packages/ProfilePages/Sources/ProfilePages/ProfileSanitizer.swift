import ChatCore
import Foundation

/// Shared allow/deny rules for profile CSS and HTML (app view + future HTTP gateway).
public enum ProfileSanitizer {
    public static func css(_ raw: String) -> String {
        var css = String(raw.prefix(UserProfile.cssMaxLength))
        // Allow http(s) + data:image URLs for backgrounds (WebView may fetch images).
        // Block script/file bindings and non-image data: URLs.
        let blocked: [String] = [
            "@import",
            "expression\\s*\\(",
            "behavior\\s*:",
            "-moz-binding",
            "javascript\\s*:",
            "vbscript\\s*:",
            "url\\s*\\(\\s*['\"]?\\s*file:",
            "url\\s*\\(\\s*['\"]?\\s*data\\s*:\\s*(?!image\\s*/)",
        ]
        for pattern in blocked {
            if let regex = try? NSRegularExpression(pattern: pattern, options: .caseInsensitive) {
                css = regex.stringByReplacingMatches(
                    in: css,
                    options: [],
                    range: NSRange(css.startIndex..., in: css),
                    withTemplate: "/* blocked */"
                )
            }
        }
        return css
    }

    public static func bodyHTML(_ raw: String) -> String {
        var html = String(raw.prefix(UserProfile.bodyHtmlMaxLength))
        let stripTags = ["script", "iframe", "object", "embed", "link", "meta", "base", "form", "input", "button", "textarea", "select"]
        for tag in stripTags {
            if let regex = try? NSRegularExpression(
                pattern: "<\\s*/?\\s*\(tag)\\b[^>]*>",
                options: .caseInsensitive
            ) {
                html = regex.stringByReplacingMatches(
                    in: html,
                    options: [],
                    range: NSRange(html.startIndex..., in: html),
                    withTemplate: ""
                )
            }
        }
        if let regex = try? NSRegularExpression(pattern: "\\son\\w+\\s*=\\s*(\"[^\"]*\"|'[^']*'|[^\\s>]+)", options: .caseInsensitive) {
            html = regex.stringByReplacingMatches(
                in: html,
                options: [],
                range: NSRange(html.startIndex..., in: html),
                withTemplate: ""
            )
        }
        if let regex = try? NSRegularExpression(pattern: "(href|src)\\s*=\\s*([\"'])\\s*(javascript|vbscript|data)\\s*:", options: .caseInsensitive) {
            html = regex.stringByReplacingMatches(
                in: html,
                options: [],
                range: NSRange(html.startIndex..., in: html),
                withTemplate: "$1=$2#"
            )
        }
        return html
    }

    public static func plainText(_ raw: String, maxLength: Int) -> String {
        String(raw.prefix(maxLength))
            .replacingOccurrences(of: "&", with: "&amp;")
            .replacingOccurrences(of: "<", with: "&lt;")
            .replacingOccurrences(of: ">", with: "&gt;")
            .replacingOccurrences(of: "\"", with: "&quot;")
    }
}
