import ChatCore
import ChatPersistence
import GRDB
import XCTest

final class SQLiteMessageStoreTests: XCTestCase {
    func testSaveAndReadRoundTrip() throws {
        let store = try SQLiteMessageStore(database: DatabaseQueue())
        let tom = try XCTUnwrap(Username("tom"))
        let adam = try XCTUnwrap(Username("adam"))
        let first = Message(counterpart: adam, direction: .outgoing, body: "hi")
        XCTAssertTrue(try store.save(first, account: tom))
        XCTAssertFalse(try store.save(first, account: tom))

        let loaded = try store.recentMessages(account: tom, with: adam, limit: 10)
        XCTAssertEqual(loaded.map(\.body), ["hi"])
    }

    func testDuplicateStanzaIsIgnored() throws {
        let store = try SQLiteMessageStore(database: DatabaseQueue())
        let tom = try XCTUnwrap(Username("tom"))
        let adam = try XCTUnwrap(Username("adam"))
        let first = Message(counterpart: adam, direction: .incoming, body: "you there?", stanzaID: "mock.adam.hello")
        let copy = Message(counterpart: adam, direction: .incoming, body: "you there?", stanzaID: "mock.adam.hello")
        XCTAssertTrue(try store.save(first, account: tom))
        XCTAssertFalse(try store.save(copy, account: tom))
        XCTAssertEqual(try store.recentMessages(account: tom, with: adam, limit: 10).count, 1)
    }

    func testRecentMessagesAreOldestFirstAndCapped() throws {
        let store = try SQLiteMessageStore(database: DatabaseQueue())
        let tom = try XCTUnwrap(Username("tom"))
        let adam = try XCTUnwrap(Username("adam"))
        XCTAssertTrue(try store.save(Message(counterpart: adam, direction: .outgoing, body: "one", createdAt: Date(timeIntervalSince1970: 1)), account: tom))
        XCTAssertTrue(try store.save(Message(counterpart: adam, direction: .outgoing, body: "two", createdAt: Date(timeIntervalSince1970: 2)), account: tom))
        XCTAssertTrue(try store.save(Message(counterpart: adam, direction: .outgoing, body: "three", createdAt: Date(timeIntervalSince1970: 3)), account: tom))
        XCTAssertEqual(
            try store.recentMessages(account: tom, with: adam, limit: 2).map(\.body),
            ["two", "three"]
        )
    }
}
