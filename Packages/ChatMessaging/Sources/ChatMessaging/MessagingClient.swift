import ChatCore
import Foundation

public enum MessagingEvent: Sendable {
    case connectionStateChanged(ConnectionState)
    case rosterUpdated([Buddy])
    case buddyPresenceChanged(Buddy)
    case buddyRequestReceived(username: Username, displayName: DisplayName?)
    case messageReceived(Message)
    case messageSendStateChanged(MessageID, MessageSendState)
}

public protocol MessagingClient: AnyObject, Sendable {
    var events: AsyncStream<MessagingEvent> { get }

    func connect() async throws
    func disconnect() async
    func register(
        username: Username,
        password: String,
        displayName: DisplayName,
        inviteToken: String
    ) async throws
    func authenticate(username: Username, password: String) async throws
    func sendMessage(to counterpart: Username, text: String, localID: MessageID) async throws
    func addBuddy(username: Username) async throws
    func acceptRequest(_ username: Username) async throws
    func declineRequest(_ username: Username) async throws
    func removeBuddy(_ username: Username) async throws
    func block(_ username: Username) async throws
    func setPresence(_ presence: Presence, statusText: String) async throws
}

public struct MessagingClientError: Error, Equatable, Sendable {
    public var message: String

    public init(_ message: String) {
        self.message = message
    }
}
