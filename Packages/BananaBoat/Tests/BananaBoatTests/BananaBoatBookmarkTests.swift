import XCTest
@testable import BananaBoat
import AppPlugins

final class BananaBoatBookmarkTests: XCTestCase {
    func testBookmarksPersistViaDefaults() {
        let suiteName = "bananaboat.tests.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suiteName)!
        defer { defaults.removePersistentDomain(forName: suiteName) }

        let manager = BananaBoatBookmarkManager(
            defaults: PluginDefaults(defaults: defaults, pluginID: "bananaboat")
        )
        XCTAssertTrue(manager.load().isEmpty)

        let added = manager.add(title: "Example", urlString: "http://example.com")
        let loaded = manager.load()
        XCTAssertEqual(loaded.count, 1)
        XCTAssertEqual(loaded[0].title, "Example")
        XCTAssertEqual(loaded[0].urlString, "http://example.com")
        XCTAssertEqual(loaded[0].id, added.id)

        manager.remove(id: added.id)
        XCTAssertTrue(manager.load().isEmpty)
    }
}
