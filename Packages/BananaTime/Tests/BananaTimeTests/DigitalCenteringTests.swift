import AppKit
import AppPlugins
import ClassicUI
import XCTest
@testable import BananaTime

final class DigitalCenteringTests: XCTestCase {
    /// Bounding box of lit pixels in the rendered face (any LED color).
    private func litBounds(hour: Int, minute: Int, side: CGFloat = 400) -> (rect: NSRect, view: NSRect)? {
        let view = BananaTimeFaceView(frame: NSRect(x: 0, y: 0, width: side, height: side))
        view.digitalMode = true
        var components = DateComponents()
        components.year = 2026
        components.month = 9
        components.day = 10
        components.hour = hour
        components.minute = minute
        components.second = 0
        var calendar = Calendar(identifier: .gregorian)
        let zone = TimeZone(identifier: "UTC")!
        calendar.timeZone = zone
        view.timeZone = zone
        view.now = calendar.date(from: components)!

        guard let rep = view.bitmapImageRepForCachingDisplay(in: view.bounds) else { return nil }
        view.cacheDisplay(in: view.bounds, to: rep)

        var minX = Int.max, maxX = Int.min, minY = Int.max, maxY = Int.min
        for y in 0..<rep.pixelsHigh {
            for x in 0..<rep.pixelsWide {
                guard let color = rep.colorAt(x: x, y: y) else { continue }
                if Self.isLit(color) {
                    minX = min(minX, x); maxX = max(maxX, x)
                    minY = min(minY, y); maxY = max(maxY, y)
                }
            }
        }
        guard minX <= maxX else { return nil }
        let scale = CGFloat(rep.pixelsWide) / side
        return (
            NSRect(
                x: CGFloat(minX) / scale,
                y: CGFloat(minY) / scale,
                width: CGFloat(maxX - minX + 1) / scale,
                height: CGFloat(maxY - minY + 1) / scale
            ),
            view.bounds
        )
    }

    private static func isLit(_ color: NSColor) -> Bool {
        let rgb = color.usingColorSpace(.deviceRGB) ?? color
        return rgb.redComponent + rgb.greenComponent + rgb.blueComponent > 0.35
    }

    func testDigitsAreCenteredForSingleAndDoubleDigitHours() throws {
        for (hour, minute) in [(4, 41), (16, 41), (10, 8), (23, 59), (12, 0)] {
            guard let (ink, bounds) = litBounds(hour: hour, minute: minute) else {
                XCTFail("no lit pixels for \(hour):\(minute)")
                continue
            }
            let offset = min(bounds.width, bounds.height) * BananaTimeTypeTuning.ledVerticalOffsetScale
            let dx = ink.midX - bounds.midX
            let dy = ink.midY - (bounds.midY + offset)
            // Glow bloom is brighter on yellow than on red; a few points of bleed is expected.
            XCTAssertLessThan(abs(dx), 4, "horizontal off-center by \(dx) at \(hour):\(minute)")
            XCTAssertLessThan(abs(dy), 4, "vertical off-target by \(dy) at \(hour):\(minute)")
        }
    }

    func testColonBlinkDoesNotMoveDigits() throws {
        let side: CGFloat = 400
        let view = BananaTimeFaceView(frame: NSRect(x: 0, y: 0, width: side, height: side))
        view.digitalMode = true
        var calendar = Calendar(identifier: .gregorian)
        let zone = TimeZone(identifier: "UTC")!
        calendar.timeZone = zone
        view.timeZone = zone
        view.now = calendar.date(from: DateComponents(year: 2026, month: 9, day: 10, hour: 4, minute: 41))!

        func minuteInkRight(colonOn: Bool) -> CGFloat {
            view.colonVisible = colonOn
            let rep = view.bitmapImageRepForCachingDisplay(in: view.bounds)!
            view.cacheDisplay(in: view.bounds, to: rep)
            var maxX = 0
            for y in 0..<rep.pixelsHigh {
                for x in 0..<rep.pixelsWide {
                    guard let c = rep.colorAt(x: x, y: y) else { continue }
                    if Self.isLit(c) {
                        maxX = max(maxX, x)
                    }
                }
            }
            return CGFloat(maxX) / (CGFloat(rep.pixelsWide) / side)
        }

        XCTAssertEqual(minuteInkRight(colonOn: true), minuteInkRight(colonOn: false), accuracy: 0.5)
    }

    func testDefaultLEDColorIsVibrantYellow() {
        XCTAssertEqual(BananaTimeColors.default.id, "yellow")
        XCTAssertEqual(BananaTimeColors.color(forID: nil).id, "yellow")
        XCTAssertEqual(BananaTimeColors.color(forID: "not-a-color").id, "yellow")
    }

    func testTimezonePopupDimsInDigitalMode() {
        let suiteName = "BananaTimeTests.dim.\(UUID().uuidString)"
        let suite = UserDefaults(suiteName: suiteName)!
        suite.removePersistentDomain(forName: suiteName)
        let defaults = PluginDefaults(defaults: suite, pluginID: "bananatime")
        defaults.set(true, forKey: "digitalMode")

        let controller = BananaTimeController(appearance: .classic, defaults: defaults)
        _ = controller.view
        let popup = controller.view.subviews.compactMap { $0 as? ClassicPopupButton }.first
        XCTAssertNotNil(popup)
        XCTAssertEqual(
            popup?.alphaValue ?? 0,
            BananaTimeTypeTuning.dimmedControlAlpha,
            accuracy: 0.01
        )
    }
}
