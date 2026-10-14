import XCTest
@testable import BananaVista

final class VistaDocumentTests: XCTestCase {
    func testFloorCyclesPastChecker() {
        var doc = VistaDocument.empty
        XCTAssertEqual(doc.floor, .pool)
        var seen = Set<VistaFloorKind>()
        for _ in 0..<VistaFloorKind.allCases.count {
            seen.insert(doc.floor)
            doc.cycleFloor()
        }
        XCTAssertEqual(seen.count, VistaFloorKind.allCases.count)
        XCTAssertTrue(seen.contains(.checker))
        XCTAssertTrue(seen.contains(.void))
    }

    func testAddAndToss() {
        var doc = VistaDocument.empty
        doc.add(.banana)
        doc.add(.cube)
        XCTAssertEqual(doc.objects.count, 2)
        doc.removeSelected()
        XCTAssertEqual(doc.objects.count, 1)
    }

    func testJSONRoundTrip() throws {
        var doc = VistaDocument.empty
        doc.floor = .mirror
        doc.format = .square
        doc.add(.sphere)
        doc.updateSelected { $0.material = .glass }
        let data = try JSONEncoder().encode(doc)
        let decoded = try JSONDecoder().decode(VistaDocument.self, from: data)
        XCTAssertEqual(decoded, doc)
    }
}
