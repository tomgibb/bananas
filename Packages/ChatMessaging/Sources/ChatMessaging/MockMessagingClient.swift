import ChatCore
import Foundation

/// In-memory client used until the XMPP adapter is wired in M5.
public final class MockMessagingClient: MessagingClient, @unchecked Sendable {
    private let continuation: AsyncStream<MessagingEvent>.Continuation
    public let events: AsyncStream<MessagingEvent>
    public private(set) var connectionState: ConnectionState = .offline
    public private(set) var buddies: [Buddy] = []
    private var profiles: [String: UserProfile] = [:]
    private var ownDisplayName: DisplayName?
    private var signedInUsername: Username?

    public init() {
        let stream = AsyncStream<MessagingEvent>.makeStream()
        self.events = stream.stream
        self.continuation = stream.continuation
        self.buddies = MockMessagingClient.sampleBuddies()
        if let adam = Username("adam") {
            profiles[adam.rawValue] = UserProfile(
                about: "gone to get hamburgers",
                mood: "hungry",
                location: "the diner",
                topFriends: ["greg", "mike"].compactMap(Username.init(_:))
            )
        }
    }

    public func connect() async throws {
        connectionState = .online
        continuation.yield(.connectionStateChanged(.online))
        continuation.yield(.rosterUpdated(buddies))
        if let adam = Username("adam") {
            continuation.yield(.messageReceived(Message(
                counterpart: adam,
                direction: .incoming,
                body: "you there?",
                stanzaID: "mock.adam.hello"
            )))
        }
    }

    public func disconnect() async {
        connectionState = .offline
        continuation.yield(.connectionStateChanged(.offline))
    }

    public func register(
        username: Username,
        password: String,
        displayName: DisplayName,
        inviteToken: String
    ) async throws {
        guard !InviteToken.normalize(inviteToken).isEmpty else {
            throw MessagingClientError("Invite required.")
        }
        try await authenticate(username: username, password: password)
    }

    public func authenticate(username: Username, password: String) async throws {
        guard !password.isEmpty else {
            throw MessagingClientError("Password required.")
        }
        signedInUsername = username
        connectionState = .online
        continuation.yield(.connectionStateChanged(.online))
        continuation.yield(.rosterUpdated(buddies))
    }

    public func createInvite() async throws -> Invite {
        let token = "mock-invite-\(UUID().uuidString.prefix(8))"
        return Invite(
            token: token,
            uri: "xmpp:localhost?register;preauth=\(token)",
            expiresAt: Date().addingTimeInterval(7 * 24 * 60 * 60)
        )
    }

    public func sendMessage(to counterpart: Username, text: String, localID: MessageID) async throws {
        continuation.yield(.messageSendStateChanged(localID, .sent))
        guard let buddy = buddies.first(where: { $0.username == counterpart }),
              buddy.presence != .offline else {
            return
        }
        let reply = MockMessagingClient.reply(from: counterpart)
        try await Task.sleep(nanoseconds: 450_000_000)
        continuation.yield(.messageReceived(Message(
            counterpart: counterpart,
            direction: .incoming,
            body: reply
        )))
    }

    public func addBuddy(username: Username) async throws {
        if buddies.contains(where: { $0.username == username }) { return }
        guard let name = DisplayName(username.rawValue) else { return }
        buddies.append(Buddy(username: username, displayName: name, presence: .offline))
        continuation.yield(.rosterUpdated(buddies))
    }

    public func acceptRequest(_ username: Username) async throws {
        try await addBuddy(username: username)
    }

    public func declineRequest(_ username: Username) async throws {}

    public func removeBuddy(_ username: Username) async throws {
        buddies.removeAll { $0.username == username }
        continuation.yield(.rosterUpdated(buddies))
    }

    public func block(_ username: Username) async throws {
        try await removeBuddy(username)
    }

    public func setPresence(_ presence: Presence, statusText: String) async throws {
        continuation.yield(.connectionStateChanged(.online))
    }

    public func publishAvatar(_ jpeg: Data) async throws {
        _ = jpeg
    }

    public func publishDisplayName(_ name: DisplayName) async throws {
        ownDisplayName = name
    }

    public func publishProfile(_ profile: UserProfile) async throws {
        guard let signedInUsername else {
            throw MessagingClientError("Not connected.")
        }
        profiles[signedInUsername.rawValue] = profile.clamped()
    }

    public func fetchProfile(for username: Username) async throws -> UserProfile {
        profiles[username.rawValue] ?? UserProfile()
    }

    private static func reply(from counterpart: Username) -> String {
        let lines: [String]
        switch counterpart.rawValue {
        case "adam":
            lines = ["yeah", "brb hamburgers", "ha"]
        case "greg":
            lines = ["hey", "what's up", "ok"]
        case "mike":
            lines = ["in a meeting", "can't talk", "later"]
        default:
            lines = ["ok"]
        }
        return lines.randomElement() ?? "ok"
    }

    private static func sampleBuddies() -> [Buddy] {
        let samples: [(String, String, Presence, String)] = [
            ("adam", "Adam", .online, "gone to get hamburgers"),
            ("greg", "Greg", .online, ""),
            ("mike", "Mike", .away, "in a meeting"),
            ("sarah", "Sarah", .offline, ""),
        ]
        return samples.compactMap { username, display, presence, status in
            guard let user = Username(username), let name = DisplayName(display) else { return nil }
            return Buddy(username: user, displayName: name, presence: presence, statusText: status)
        }
    }
}
