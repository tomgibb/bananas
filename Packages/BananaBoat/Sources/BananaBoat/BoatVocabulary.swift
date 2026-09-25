import Foundation

/// Maps modern / semantic HTML names onto BananaBoat's HTML 2–era vocabulary
/// so `<h1>`, `<strong>`, etc. still produce useful layout instead of vanishing.
public enum BoatSemanticMap {
    /// Returns the vintage tag name BananaBoat should treat this as.
    public static func canonical(_ rawName: String) -> String {
        switch rawName.lowercased() {
        case "strong":
            return "b"
        case "em", "cite", "dfn", "var":
            return "i"
        case "s", "strike", "del":
            return "i"
        case "code", "kbd", "samp":
            return "tt"
        case "th":
            return "td"
        case "image":
            return "img"
        // Transparent wrappers — content still flows; tags themselves are ignored.
        case "div", "span", "section", "article", "main", "header", "footer",
             "nav", "aside", "figure", "figcaption", "picture", "source",
             "label", "form", "fieldset", "legend", "button", "input",
             "textarea", "select", "option", "iframe", "video", "audio",
             "canvas", "object", "embed", "link", "meta", "title", "head",
             "base", "noscript":
            return "unknownTag"
        default:
            return rawName.lowercased()
        }
    }
}

/// Tags BananaBoat understands after semantic mapping (HTML 2 + early Netscape).
public enum BoatTag: String, Sendable, Equatable, CaseIterable {
    case html, body, p, b, i, center, blink
    case table, tr, td, font, br, hr
    case h1, h2, h3, h4, h5, h6
    case img, a, ul, ol, li, pre, tt, blockquote
    case unknownTag

    public init(rawName: String) {
        let key = BoatSemanticMap.canonical(rawName)
        switch key {
        case "html": self = .html
        case "body": self = .body
        case "p": self = .p
        case "b": self = .b
        case "i": self = .i
        case "center": self = .center
        case "blink": self = .blink
        case "table": self = .table
        case "tr": self = .tr
        case "td": self = .td
        case "font": self = .font
        case "br": self = .br
        case "hr": self = .hr
        case "h1": self = .h1
        case "h2": self = .h2
        case "h3": self = .h3
        case "h4": self = .h4
        case "h5": self = .h5
        case "h6": self = .h6
        case "img": self = .img
        case "a": self = .a
        case "ul": self = .ul
        case "ol": self = .ol
        case "li": self = .li
        case "pre": self = .pre
        case "tt": self = .tt
        case "blockquote": self = .blockquote
        default: self = .unknownTag
        }
    }

    public var closesParagraphImplicitly: Bool {
        switch self {
        case .table, .tr, .center, .hr, .html, .body,
             .h1, .h2, .h3, .h4, .h5, .h6, .ul, .ol, .pre, .blockquote:
            return true
        default:
            return false
        }
    }

    public var headingLevel: Int {
        switch self {
        case .h1: return 1
        case .h2: return 2
        case .h3: return 3
        case .h4: return 4
        case .h5: return 5
        case .h6: return 6
        default: return 0
        }
    }
}

/// Mutable formatting / table / paragraph flags while scanning linearly.
public struct BoatOpenState: Equatable, Sendable {
    public var isBold = false
    public var isItalic = false
    public var isCentered = false
    public var isBlinking = false
    public var isPreformatted = false
    public var isTeletype = false
    public var isLink = false
    public var textColor: String?
    public var linkURL: String?
    public var headingLevel = 0
    public var paragraphOpen = false
    public var tableDepth = 0
    public var listDepth = 0
    public var gridRow = 0
    public var gridColumn = 0

    public init() {}

    public var inTable: Bool { tableDepth > 0 }
}

/// One linear render token. IDs are cheap monotonic ints (no UUID allocation).
public struct BoatFragment: Identifiable, Equatable, Sendable {
    public let id: Int
    public var text: String
    public var isBold: Bool
    public var isItalic: Bool
    public var isCentered: Bool
    public var isBlinking: Bool
    public var isPreformatted: Bool
    public var isTeletype: Bool
    public var isLink: Bool
    public var textColor: String?
    public var linkURL: String?
    public var imageURL: String?
    public var imageAlt: String?
    public var imageWidth: Int?
    public var imageHeight: Int?
    public var headingLevel: Int
    public var inTable: Bool
    public var gridRow: Int
    public var gridColumn: Int
    public var isShattered: Bool
    public var layoutQuirkTriggered: Bool

    public init(
        id: Int = 0,
        text: String,
        isBold: Bool = false,
        isItalic: Bool = false,
        isCentered: Bool = false,
        isBlinking: Bool = false,
        isPreformatted: Bool = false,
        isTeletype: Bool = false,
        isLink: Bool = false,
        textColor: String? = nil,
        linkURL: String? = nil,
        imageURL: String? = nil,
        imageAlt: String? = nil,
        imageWidth: Int? = nil,
        imageHeight: Int? = nil,
        headingLevel: Int = 0,
        inTable: Bool = false,
        gridRow: Int = 0,
        gridColumn: Int = 0,
        isShattered: Bool = false,
        layoutQuirkTriggered: Bool = false
    ) {
        self.id = id
        self.text = text
        self.isBold = isBold
        self.isItalic = isItalic
        self.isCentered = isCentered
        self.isBlinking = isBlinking
        self.isPreformatted = isPreformatted
        self.isTeletype = isTeletype
        self.isLink = isLink
        self.textColor = textColor
        self.linkURL = linkURL
        self.imageURL = imageURL
        self.imageAlt = imageAlt
        self.imageWidth = imageWidth
        self.imageHeight = imageHeight
        self.headingLevel = headingLevel
        self.inTable = inTable
        self.gridRow = gridRow
        self.gridColumn = gridColumn
        self.isShattered = isShattered
        self.layoutQuirkTriggered = layoutQuirkTriggered
    }
}

/// Sendable style run produced off the main actor for cheap UI apply.
public struct BoatRenderRun: Sendable, Equatable {
    public var text: String
    public var isBold: Bool
    public var isItalic: Bool
    public var isCentered: Bool
    public var isBlinking: Bool
    public var isPreformatted: Bool
    public var isTeletype: Bool
    public var isLink: Bool
    public var textColor: String?
    public var linkURL: String?
    public var imageURL: String?
    public var imageAlt: String?
    public var imageWidth: Int?
    public var imageHeight: Int?
    public var headingLevel: Int
    public var isShattered: Bool
    public var layoutQuirkTriggered: Bool

    public init(
        text: String,
        isBold: Bool = false,
        isItalic: Bool = false,
        isCentered: Bool = false,
        isBlinking: Bool = false,
        isPreformatted: Bool = false,
        isTeletype: Bool = false,
        isLink: Bool = false,
        textColor: String? = nil,
        linkURL: String? = nil,
        imageURL: String? = nil,
        imageAlt: String? = nil,
        imageWidth: Int? = nil,
        imageHeight: Int? = nil,
        headingLevel: Int = 0,
        isShattered: Bool = false,
        layoutQuirkTriggered: Bool = false
    ) {
        self.text = text
        self.isBold = isBold
        self.isItalic = isItalic
        self.isCentered = isCentered
        self.isBlinking = isBlinking
        self.isPreformatted = isPreformatted
        self.isTeletype = isTeletype
        self.isLink = isLink
        self.textColor = textColor
        self.linkURL = linkURL
        self.imageURL = imageURL
        self.imageAlt = imageAlt
        self.imageWidth = imageWidth
        self.imageHeight = imageHeight
        self.headingLevel = headingLevel
        self.isShattered = isShattered
        self.layoutQuirkTriggered = layoutQuirkTriggered
    }
}

public struct BoatRenderModel: Sendable, Equatable {
    public var runs: [BoatRenderRun]
    public var fragmentCount: Int
    public var hasBlink: Bool
    public var hasShatter: Bool
    public var hasImages: Bool
    public var baseURLString: String

    public static let empty = BoatRenderModel(
        runs: [],
        fragmentCount: 0,
        hasBlink: false,
        hasShatter: false,
        hasImages: false,
        baseURLString: ""
    )
}
