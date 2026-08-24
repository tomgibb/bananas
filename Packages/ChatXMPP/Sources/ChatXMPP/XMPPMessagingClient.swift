import ChatCore
import ChatMessaging
import Foundation

/// XMPP adapter shell. Real XMPPFramework wiring arrives in M5.
public final class XMPPMessagingClient: MessagingClient, @unchecked Sendable {
    public let events: AsyncStream<MessagingEvent>
    private let continuation: AsyncStream<MessagingEvent>.Continuation

    public init() {
        let stream = AsyncStream<MessagingEvent>.makeStream()
        self.events = stream.stream
        self.continuation = stream.continuation
    }

    public func connect() async throws {
        throw MessagingClientError("XMPP adapter is not implemented yet.")
    }

    public func disconnect() async {}

    public func register(
        username: Username,
        password: String,
        displayName: DisplayName,
        inviteToken: String
    ) async throws {
        throw MessagingClientError("XMPP adapter is not implemented yet.")
    }

    public func authenticate(username: Username, password: String) async throws {
        throw MessagingClientError("XMPP adapter is not implemented yet.")
    }

    public func sendMessage(to counterpart: Username, text: String, localID: MessageID) async throws {
        throw MessagingClientError("XMPP adapter is not implemented yet.")
    }

    public func addBuddy(username: Username) async throws {
        throw MessagingClientError("XMPP adapter is not implemented yet.")
    }

    public func acceptRequest(_ username: Username) async throws {
        throw MessagingClientError("XMPP adapter is not implemented yet.")
    }

    public func declineRequest(_ username: Username) async throws {
        throw MessagingClientError("XMPP adapter is not implemented yet.")
    }

    public func removeBuddy(_ username: Username) async throws {
        throw MessagingClientError("XMPP adapter is not implemented yet.")
    }

    public func block(_ username: Username) async throws {
        throw MessagingClientError("XMPP adapter is not implemented yet.")
    }

    public func setPresence(_ presence: Presence, statusText: String) async throws {
        throw MessagingClientError("XMPP adapter is not implemented yet.")
    }
}
