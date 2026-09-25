import Foundation

public enum Presence: String, Sendable, Hashable, Codable {
    case online
    case away
    case idle
    case busy
    case offline
}

public enum Appearance: String, Sendable, Hashable, Codable {
    case current
    case classic
}

public enum ConnectionState: String, Sendable, Hashable, Codable {
    case offline
    case connecting
    case authenticating
    case online
    case reconnecting
    case authenticationFailed
}

public enum MessageDirection: String, Sendable, Hashable, Codable {
    case incoming
    case outgoing
}

public enum MessageSendState: String, Sendable, Hashable, Codable {
    case sending
    case sent
    case failed
}

public struct MessageID: Hashable, Sendable, RawRepresentable, Codable {
    public let rawValue: String

    public init(rawValue: String) {
        self.rawValue = rawValue
    }

    public init() {
        self.rawValue = UUID().uuidString
    }
}

public struct Message: Hashable, Sendable, Identifiable {
    public var id: MessageID
    public var counterpart: Username
    public var direction: MessageDirection
    public var body: String
    public var createdAt: Date
    public var state: MessageSendState
    public var stanzaID: String?
    public var originID: String?

    public init(
        id: MessageID = MessageID(),
        counterpart: Username,
        direction: MessageDirection,
        body: String,
        createdAt: Date = Date(),
        state: MessageSendState = .sent,
        stanzaID: String? = nil,
        originID: String? = nil
    ) {
        self.id = id
        self.counterpart = counterpart
        self.direction = direction
        self.body = body
        self.createdAt = createdAt
        self.state = state
        self.stanzaID = stanzaID
        self.originID = originID
    }
}

public struct Buddy: Hashable, Sendable, Identifiable {
    public var id: Username { username }
    public var username: Username
    public var displayName: DisplayName
    public var presence: Presence
    public var statusText: String
    public var blocked: Bool

    public init(
        username: Username,
        displayName: DisplayName,
        presence: Presence = .offline,
        statusText: String = "",
        blocked: Bool = false
    ) {
        self.username = username
        self.displayName = displayName
        self.presence = presence
        self.statusText = statusText
        self.blocked = blocked
    }
}

/// Registration invite from Prosody (`mod_invites`). Friends paste `token` into Create Account.
public struct Invite: Hashable, Sendable {
    public var token: String
    public var uri: String?
    public var expiresAt: Date?

    public init(token: String, uri: String? = nil, expiresAt: Date? = nil) {
        self.token = token
        self.uri = uri
        self.expiresAt = expiresAt
    }

    /// Prefer the bare token for pasting into Banana; fall back to the full URI.
    public var shareText: String {
        token.isEmpty ? (uri ?? "") : token
    }

    /// Account invites (`register` / `ibr=y`). Contact-only (`roster` without `ibr=y`) cannot create accounts.
    public var allowsRegistration: Bool {
        InviteToken.allowsRegistration(uri ?? token)
    }
}

/// Personal home page document published over PEP (`urn:split:profile:0`).
/// Picture and display name live on vCard; this payload is the rest of the page.
public struct UserProfile: Hashable, Sendable, Codable {
    public static let node = "urn:split:profile:0"
    public static let aboutMaxLength = 2_000
    public static let moodMaxLength = 30
    public static let locationMaxLength = 30
    public static let linkNameMaxLength = 20
    public static let linkURLMaxLength = 500
    public static let cssMaxLength = 64_000
    public static let bodyHtmlMaxLength = 16_000
    public static let topFriendsMaxCount = 9

    public var about: String
    public var mood: String
    public var location: String
    public var linkURL: String
    public var linkName: String
    public var linkURL2: String
    public var linkName2: String
    public var topFriends: [Username]
    public var css: String
    public var bodyHtml: String

    public init(
        about: String = "",
        mood: String = "",
        location: String = "",
        linkURL: String = "",
        linkName: String = "",
        linkURL2: String = "",
        linkName2: String = "",
        topFriends: [Username] = [],
        css: String = "",
        bodyHtml: String = ""
    ) {
        self.about = about
        self.mood = mood
        self.location = location
        self.linkURL = linkURL
        self.linkName = linkName
        self.linkURL2 = linkURL2
        self.linkName2 = linkName2
        self.topFriends = topFriends
        self.css = css
        self.bodyHtml = bodyHtml
    }

    public var hasCustomSource: Bool {
        !css.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            || !bodyHtml.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    /// Clamp fields to publishable limits (does not sanitize CSS/HTML).
    public func clamped() -> UserProfile {
        UserProfile(
            about: String(about.prefix(Self.aboutMaxLength)),
            mood: String(mood.prefix(Self.moodMaxLength)),
            location: String(location.prefix(Self.locationMaxLength)),
            linkURL: String(linkURL.prefix(Self.linkURLMaxLength)),
            linkName: String(linkName.prefix(Self.linkNameMaxLength)),
            linkURL2: String(linkURL2.prefix(Self.linkURLMaxLength)),
            linkName2: String(linkName2.prefix(Self.linkNameMaxLength)),
            topFriends: Array(topFriends.prefix(Self.topFriendsMaxCount)),
            css: String(css.prefix(Self.cssMaxLength)),
            bodyHtml: String(bodyHtml.prefix(Self.bodyHtmlMaxLength))
        )
    }

    /// Both empty, both filled with an http(s) URL, or incomplete/invalid.
    public enum LinkPair: Equatable, Sendable {
        case none
        case complete(url: String, name: String)
        case missingName
        case missingURL
        case invalidURL
    }

    public var linkPair: LinkPair {
        Self.evaluateLinkPair(url: linkURL, name: linkName)
    }

    public var linkPair2: LinkPair {
        Self.evaluateLinkPair(url: linkURL2, name: linkName2)
    }

    /// Complete http(s) links, in slot order. Incomplete slots are omitted.
    public var completeLinks: [(url: String, name: String)] {
        [linkPair, linkPair2].compactMap { pair in
            guard case .complete(let url, let name) = pair else { return nil }
            return (url, name)
        }
    }

    public static func evaluateLinkPair(url: String, name: String) -> LinkPair {
        let url = url.trimmingCharacters(in: .whitespacesAndNewlines)
        let name = name.trimmingCharacters(in: .whitespacesAndNewlines)
        switch (url.isEmpty, name.isEmpty) {
        case (true, true):
            return .none
        case (false, true):
            return .missingName
        case (true, false):
            return .missingURL
        case (false, false):
            guard let normalized = Self.normalizedLinkURL(url) else { return .invalidURL }
            return .complete(url: normalized, name: String(name.prefix(Self.linkNameMaxLength)))
        }
    }

    /// http(s) only. Bare hosts get `https://`.
    public static func normalizedLinkURL(_ raw: String) -> String? {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }
        let candidate: String
        if let schemeEnd = trimmed.range(of: "://") {
            let scheme = trimmed[..<schemeEnd.lowerBound].lowercased()
            guard scheme == "http" || scheme == "https" else { return nil }
            candidate = trimmed
        } else {
            candidate = "https://\(trimmed)"
        }
        guard let url = URL(string: candidate),
              let scheme = url.scheme?.lowercased(),
              scheme == "http" || scheme == "https",
              let host = url.host, !host.isEmpty
        else { return nil }
        return url.absoluteString
    }

    private enum CodingKeys: String, CodingKey {
        case v, about, mood, location, linkURL, linkName, linkURL2, linkName2, topFriends, css, bodyHtml
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        about = try container.decodeIfPresent(String.self, forKey: .about) ?? ""
        mood = try container.decodeIfPresent(String.self, forKey: .mood) ?? ""
        location = try container.decodeIfPresent(String.self, forKey: .location) ?? ""
        linkURL = try container.decodeIfPresent(String.self, forKey: .linkURL) ?? ""
        linkName = try container.decodeIfPresent(String.self, forKey: .linkName) ?? ""
        linkURL2 = try container.decodeIfPresent(String.self, forKey: .linkURL2) ?? ""
        linkName2 = try container.decodeIfPresent(String.self, forKey: .linkName2) ?? ""
        let names = try container.decodeIfPresent([String].self, forKey: .topFriends) ?? []
        topFriends = names.compactMap(Username.init(_:))
        css = try container.decodeIfPresent(String.self, forKey: .css) ?? ""
        bodyHtml = try container.decodeIfPresent(String.self, forKey: .bodyHtml) ?? ""
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(1, forKey: .v)
        try container.encode(about, forKey: .about)
        try container.encode(mood, forKey: .mood)
        try container.encode(location, forKey: .location)
        try container.encode(linkURL, forKey: .linkURL)
        try container.encode(linkName, forKey: .linkName)
        try container.encode(linkURL2, forKey: .linkURL2)
        try container.encode(linkName2, forKey: .linkName2)
        try container.encode(topFriends.map(\.rawValue), forKey: .topFriends)
        try container.encode(css, forKey: .css)
        try container.encode(bodyHtml, forKey: .bodyHtml)
    }

    public static func decodeJSON(_ data: Data) throws -> UserProfile {
        try JSONDecoder().decode(UserProfile.self, from: data)
    }

    public func jsonData() throws -> Data {
        try JSONEncoder().encode(clamped())
    }
}

public enum InviteToken {
    /// Accepts a bare Prosody token or an `xmpp:` / HTTPS invite URI with `preauth=`.
    public static func normalize(_ raw: String) -> String {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return "" }
        guard let range = trimmed.range(of: "preauth=", options: .caseInsensitive) else {
            return trimmed
        }
        let after = trimmed[range.upperBound...]
        let end = after.firstIndex(where: { $0 == "&" || $0 == ";" || $0 == "#" }) ?? after.endIndex
        return String(after[..<end]).trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// `true` unless the text is clearly a contact-only roster invite (no `ibr=y`).
    public static func allowsRegistration(_ raw: String) -> Bool {
        let lower = raw.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !lower.isEmpty else { return false }
        if lower.contains("ibr=y") { return true }
        if lower.contains("?register") || lower.contains(";register") { return true }
        if lower.contains("roster") { return false }
        return true
    }
}
