import AppKit
import XCTest
@testable import ClassicUI

final class ClassicWindowShadeTests: XCTestCase {
    override func setUp() {
        super.setUp()
        _ = NSApplication.shared
    }

    func testCollapseHidesBodyAndRestoresExactFrame() {
        let window = ClassicWindow(title: "Friends", contentSize: NSSize(width: 240, height: 320))
        window.setFrameOrigin(NSPoint(x: 120, y: 80))
        let fullFrame = window.frame
        XCTAssertFalse(window.isShaded)
        XCTAssertFalse(window.chrome.bodyView.isHidden)
        XCTAssertFalse(window.chrome.growBox.isHidden)

        window.toggleWindowShade()

        XCTAssertTrue(window.isShaded)
        XCTAssertTrue(window.chrome.bodyView.isHidden)
        XCTAssertTrue(window.chrome.growBox.isHidden)
        XCTAssertEqual(window.frame.height, window.chrome.shadedHeight, accuracy: 0.5)
        XCTAssertEqual(window.frame.width, fullFrame.width, accuracy: 0.5)
        XCTAssertEqual(window.frame.maxY, fullFrame.maxY, accuracy: 0.5)

        window.toggleWindowShade()

        XCTAssertFalse(window.isShaded)
        XCTAssertFalse(window.chrome.bodyView.isHidden)
        XCTAssertFalse(window.chrome.growBox.isHidden)
        XCTAssertEqual(window.frame, fullFrame)
    }
}
