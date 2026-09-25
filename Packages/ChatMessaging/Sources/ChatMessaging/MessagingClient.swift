import ChatCore
import Darwin
import Foundation

public enum MessagingEvent: Sendable {
    case connectionStateChanged(ConnectionState)
    case rosterUpdated([Buddy])
    case buddyPresenceChanged(Buddy)
    case buddyRequestReceived(username: Username, displayName: DisplayName?)
    case messageReceived(Message)
    case messageSendStateChanged(MessageID, MessageSendState)
    case avatarReceived(username: Username, jpeg: Data)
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
    /// Creates a registration invite the signed-in user can copy and share.
    func createInvite() async throws -> Invite
    func sendMessage(to counterpart: Username, text: String, localID: MessageID) async throws
    func addBuddy(username: Username) async throws
    func acceptRequest(_ username: Username) async throws
    func declineRequest(_ username: Username) async throws
    func removeBuddy(_ username: Username) async throws
    func block(_ username: Username) async throws
    func setPresence(_ presence: Presence, statusText: String) async throws
    func publishAvatar(_ jpeg: Data) async throws
    func publishDisplayName(_ name: DisplayName) async throws
    func publishProfile(_ profile: UserProfile) async throws
    func fetchProfile(for username: Username) async throws -> UserProfile
}

public struct MessagingClientError: Error, Equatable, Sendable, LocalizedError {
    public var message: String
    public var detail: String

    public init(_ message: String, detail: String = "") {
        self.message = message
        self.detail = detail
    }

    public var errorDescription: String? { message }

    public var dump: String {
        if detail.isEmpty { return message }
        return "\(message)\n\n\(detail)"
    }
}

/// Multi-line dump of an `Error`, including `NSError` domain, code, and userInfo.
public enum ErrorDump {
    public static func describe(_ error: Error, depth: Int = 0) -> String {
        guard depth < 6 else { return "(nested error omitted)" }
        let indent = String(repeating: "  ", count: depth)
        let ns = error as NSError
        var lines = [
            "\(indent)description: \(error)",
            "\(indent)localized: \(error.localizedDescription)",
            "\(indent)type: \(String(describing: type(of: error)))",
            "\(indent)domain: \(ns.domain)",
            "\(indent)code: \(ns.code)",
        ]
        if ns.domain == NSPOSIXErrorDomain {
            lines.append("\(indent)posix: \(String(cString: strerror(Int32(ns.code))))")
        }
        let userInfo = ns.userInfo
        if !userInfo.isEmpty {
            lines.append("\(indent)userInfo:")
            for key in userInfo.keys.sorted() {
                if key == NSUnderlyingErrorKey { continue }
                lines.append("\(indent)  \(key): \(stringify(userInfo[key] as Any))")
            }
        }
        if let underlying = userInfo[NSUnderlyingErrorKey] as? Error {
            lines.append("\(indent)underlying:")
            lines.append(describe(underlying, depth: depth + 1))
        }
        return lines.joined(separator: "\n")
    }

    private static func stringify(_ value: Any) -> String {
        if let data = value as? Data {
            return "<Data \(data.count) bytes>"
        }
        return String(describing: value)
    }
}
