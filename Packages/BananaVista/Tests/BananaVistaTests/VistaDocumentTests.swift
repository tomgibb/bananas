import XCTest
@testable import BananaVista

final class VistaDocumentTests: XCTestCase {
    func testFloorCyclesPastChecker() {
        var doc = VistaDocument.empty
        XCTAssertEqual(doc.floor, .neonGrid)
        var seen = Set<VistaFloorKind>()
        for _ in 0..<VistaFloorKind.allCases.count {
            seen.insert(doc.floor)
            doc.cycleFloor()
        }
        XCTAssertEqual(seen.count, VistaFloorKind.allCases.count)
        XCTAssertTrue(seen.contains(.checker))
        XCTAssertTrue(seen.contains(.vapor))
        XCTAssertTrue(seen.contains(.mirror))
        XCTAssertTrue(seen.contains(.math))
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
        doc.floorOffsetX = 1.5
        doc.floorYaw = 0.4
        doc.add(.sphere)
        doc.updateSelected { $0.material = .glass }
        let data = try JSONEncoder().encode(doc)
        let decoded = try JSONDecoder().decode(VistaDocument.self, from: data)
        XCTAssertEqual(decoded, doc)
    }

    func testLegacyDocumentGetsFloorDefaults() throws {
        let legacy = """
        {"format":"widescreen","floor":"pool","sky":"neonHorizon","skySeed":1,"objects":[],"sunYaw":0.7,"sunPitch":0.85}
        """
        let decoded = try JSONDecoder().decode(VistaDocument.self, from: Data(legacy.utf8))
        XCTAssertEqual(decoded.floorOffsetX, 0)
        XCTAssertEqual(decoded.floorYaw, 0)
        XCTAssertEqual(decoded.floor, .pool)
    }

    func testRollEverythingChangesVibe() {
        var doc = VistaDocument.empty
        let beforeSeed = doc.skySeed
        doc.rollEverything()
        XCTAssertNotEqual(doc.skySeed, beforeSeed)
        let recipe = doc.skyRecipe
        XCTAssertGreaterThan(recipe.freqA, 0)
        XCTAssertGreaterThanOrEqual(recipe.palette, 0)
        XCTAssertLessThan(recipe.palette, 4)
    }

    func testSuiteSkyImageBuilds() {
        let image = VistaSkyGenerator.image(
            kind: .liquid,
            recipe: VistaSkyRecipe.random(seed: 0x9090_FACE),
            size: NSSize(width: 64, height: 48)
        )
        XCTAssertGreaterThan(image.size.width, 0)
        XCTAssertEqual(VistaSkyKind.liquid.title, "Suite")
        XCTAssertEqual(VistaSkyKind.neonHorizon.title, "Pool Pink")
    }
}
