import ChatCore
import Foundation
import GRDB

public final class SQLiteMessageStore: MessageStore, @unchecked Sendable {
    private let db: DatabaseQueue

    public init(database: DatabaseQueue) throws {
        self.db = database
        try Self.migrator.migrate(database)
    }

    public convenience init(path: URL) throws {
        try self.init(database: try DatabaseQueue(path: path.path))
    }

    public static func applicationDefault() throws -> SQLiteMessageStore {
        let root = ApplicationSupportRoot.url
        return try SQLiteMessageStore(path: root.appendingPathComponent("chat.sqlite"))
    }

    public func save(_ message: Message, account: Username) throws -> Bool {
        try db.write { db in
            if let stanzaID = message.stanzaID,
               try MessageRecord.filter(Column("stanzaID") == stanzaID).fetchOne(db) != nil {
                return false
            }
            let record = MessageRecord(message, account: account)
            if try MessageRecord.fetchOne(db, key: record.id) != nil {
                try record.update(db)
                return false
            }
            try record.insert(db)
            return true
        }
    }

    public func recentMessages(account: Username, with counterpart: Username, limit: Int) throws -> [Message] {
        try db.read { db in
            let rows = try MessageRecord
                .filter(
                    (Column("account") == account.rawValue && Column("counterpart") == counterpart.rawValue)
                        || (Column("account") == counterpart.rawValue && Column("counterpart") == account.rawValue)
                        || (Column("account") == "" && Column("counterpart") == counterpart.rawValue)
                )
                .order(Column("createdAt").asc)
                .fetchAll(db)

            var seen = Set<String>()
            var merged: [Message] = []
            for row in rows {
                guard let base = row.message else { continue }
                let viewed: Message?
                if row.account.isEmpty {
                    viewed = base
                } else if let owner = Username(row.account) {
                    viewed = MessageHistory.view(
                        message: base,
                        storedAccount: owner,
                        viewer: account,
                        counterpart: counterpart
                    )
                } else {
                    viewed = nil
                }
                guard let message = viewed else { continue }
                let key = message.stanzaID ?? message.id.rawValue
                if seen.insert(key).inserted {
                    merged.append(message)
                }
            }
            return Array(merged.suffix(limit))
        }
    }

    private static var migrator: DatabaseMigrator {
        var migrator = DatabaseMigrator()
        migrator.registerMigration("v1") { db in
            try db.create(table: "message") { table in
                table.primaryKey("id", .text)
                table.column("counterpart", .text).notNull()
                table.column("direction", .text).notNull()
                table.column("body", .text).notNull()
                table.column("createdAt", .datetime).notNull()
                table.column("state", .text).notNull()
                table.column("stanzaID", .text)
                table.column("originID", .text)
            }
            try db.create(
                index: "message_counterpart_created",
                on: "message",
                columns: ["counterpart", "createdAt"]
            )
            try db.create(
                index: "message_stanzaID_unique",
                on: "message",
                columns: ["stanzaID"],
                options: .unique,
                condition: Column("stanzaID") != nil
            )
        }
        migrator.registerMigration("v2_account") { db in
            try db.alter(table: "message") { table in
                table.add(column: "account", .text).notNull().defaults(to: "")
            }
            try db.create(
                index: "message_account_counterpart_created",
                on: "message",
                columns: ["account", "counterpart", "createdAt"]
            )
        }
        return migrator
    }
}

private struct MessageRecord: Codable, FetchableRecord, PersistableRecord {
    static let databaseTableName = "message"

    var id: String
    var account: String
    var counterpart: String
    var direction: String
    var body: String
    var createdAt: Date
    var state: String
    var stanzaID: String?
    var originID: String?

    init(_ message: Message, account: Username) {
        self.id = message.id.rawValue
        self.account = account.rawValue
        self.counterpart = message.counterpart.rawValue
        self.direction = message.direction.rawValue
        self.body = message.body
        self.createdAt = message.createdAt
        self.state = message.state.rawValue
        self.stanzaID = message.stanzaID
        self.originID = message.originID
    }

    var message: Message? {
        guard let username = Username(counterpart),
              let direction = MessageDirection(rawValue: direction),
              let state = MessageSendState(rawValue: state) else {
            return nil
        }
        return Message(
            id: MessageID(rawValue: id),
            counterpart: username,
            direction: direction,
            body: body,
            createdAt: createdAt,
            state: state,
            stanzaID: stanzaID,
            originID: originID
        )
    }
}
