import ChatCore
import Foundation

public protocol MessageStore: Sendable {
    func save(_ message: Message) throws
    func recentMessages(with counterpart: Username, limit: Int) throws -> [Message]
}

/// Temporary store until GRDB lands in M4.
public final class EphemeralMessageStore: MessageStore, @unchecked Sendable {
    private var messages: [Message] = []
    private let lock = NSLock()

    public init() {}

    public func save(_ message: Message) throws {
        lock.lock()
        defer { lock.unlock() }
        if let stanzaID = message.stanzaID,
           messages.contains(where: { $0.stanzaID == stanzaID }) {
            return
        }
        messages.removeAll { $0.id == message.id }
        messages.append(message)
    }

    public func recentMessages(with counterpart: Username, limit: Int) throws -> [Message] {
        lock.lock()
        defer { lock.unlock() }
        return messages
            .filter { $0.counterpart == counterpart }
            .sorted { $0.createdAt < $1.createdAt }
            .suffix(limit)
            .map { $0 }
    }
}
