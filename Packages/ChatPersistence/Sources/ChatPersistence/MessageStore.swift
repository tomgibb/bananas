import ChatCore
import Foundation

public protocol MessageStore: Sendable {
    /// Returns true when the message was newly stored.
    /// `account` is the signed-in user who sent or received the message.
    func save(_ message: Message, account: Username) throws -> Bool
    /// History for `account` chatting with `counterpart`, merging both sides of the
    /// thread when both accounts have been used on this Mac.
    func recentMessages(account: Username, with counterpart: Username, limit: Int) throws -> [Message]
}

/// Temporary store used when the SQLite file cannot be opened.
public final class EphemeralMessageStore: MessageStore, @unchecked Sendable {
    private struct Entry {
        var account: Username
        var message: Message
    }

    private var entries: [Entry] = []
    private let lock = NSLock()

    public init() {}

    public func save(_ message: Message, account: Username) throws -> Bool {
        lock.lock()
        defer { lock.unlock() }
        if let stanzaID = message.stanzaID,
           entries.contains(where: { $0.message.stanzaID == stanzaID }) {
            return false
        }
        if let index = entries.firstIndex(where: { $0.message.id == message.id }) {
            entries[index] = Entry(account: account, message: message)
            return false
        }
        entries.append(Entry(account: account, message: message))
        return true
    }

    public func recentMessages(account: Username, with counterpart: Username, limit: Int) throws -> [Message] {
        lock.lock()
        defer { lock.unlock() }
        let merged = entries.compactMap { entry in
            MessageHistory.view(
                message: entry.message,
                storedAccount: entry.account,
                viewer: account,
                counterpart: counterpart
            )
        }
        .sorted { $0.createdAt < $1.createdAt }
        return Array(merged.suffix(limit))
    }
}

enum MessageHistory {
    static func view(
        message: Message,
        storedAccount: Username,
        viewer: Username,
        counterpart: Username
    ) -> Message? {
        if storedAccount == viewer, message.counterpart == counterpart {
            return message
        }
        if storedAccount == counterpart, message.counterpart == viewer {
            var flipped = message
            flipped.direction = message.direction == .outgoing ? .incoming : .outgoing
            flipped.counterpart = counterpart
            return flipped
        }
        return nil
    }
}
