import ChatCore
import Foundation

/// In-memory client used until the XMPP adapter is wired in M5.
public final class MockMessagingClient: MessagingClient, @unchecked Sendable {
    private let continuation: AsyncStream<MessagingEvent>.Continuation
    public let events: AsyncStream<MessagingEvent>
    public private(set) var connectionState: ConnectionState = .offline
    public private(set) var buddies: [Buddy] = []

    public init() {
        let stream = AsyncStream<MessagingEvent>.makeStream()
        self.events = stream.stream
        self.continuation = stream.continuation
        self.buddies = MockMessagingClient.sampleBuddies()
    }

    public func connect() async throws {
        connectionState = .online
        continuation.yield(.connectionStateChanged(.online))
        continuation.yield(.rosterUpdated(buddies))
        if let adam = Username("adam") {
            continuation.yield(.messageReceived(Message(
                counterpart: adam,
                direction: .incoming,
                body: "you there?"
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
        guard !inviteToken.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            throw MessagingClientError("Invite required.")
        }
        try await authenticate(username: username, password: password)
    }

    public func authenticate(username: Username, password: String) async throws {
        guard !password.isEmpty else {
            throw MessagingClientError("Password required.")
        }
        connectionState = .online
        continuation.yield(.connectionStateChanged(.online))
        continuation.yield(.rosterUpdated(buddies))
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

    public func addBuddy(username: Username) async throws {}
    public func acceptRequest(_ username: Username) async throws {}
    public func declineRequest(_ username: Username) async throws {}
    public func removeBuddy(_ username: Username) async throws {}
    public func block(_ username: Username) async throws {}

    public func setPresence(_ presence: Presence, statusText: String) async throws {
        continuation.yield(.connectionStateChanged(.online))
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
