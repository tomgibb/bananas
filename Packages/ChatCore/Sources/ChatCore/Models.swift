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
