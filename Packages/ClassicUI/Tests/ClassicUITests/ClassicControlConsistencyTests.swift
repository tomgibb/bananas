import AppKit
import XCTest
@testable import ClassicUI

final class ClassicControlConsistencyTests: XCTestCase {
    override func setUp() {
        super.setUp()
        _ = NSApplication.shared
    }

    func testPushButtonMatchesHTMLActionBevel() {
        let rect = NSRect(x: 0, y: 0, width: 72, height: 20)
        guard let bitmap = NSBitmapImageRep(
            bitmapDataPlanes: nil,
            pixelsWide: Int(rect.width),
            pixelsHigh: Int(rect.height),
            bitsPerSample: 8,
            samplesPerPixel: 4,
            hasAlpha: true,
            isPlanar: false,
            colorSpaceName: .calibratedRGB,
            bytesPerRow: 0,
            bitsPerPixel: 0
        ) else {
            XCTFail("Could not create bitmap")
            return
        }

        let context = NSGraphicsContext(bitmapImageRep: bitmap)!
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = context
        ClassicBezel.drawPushButton(
            in: rect,
            pressed: false,
            enabled: true,
            isDefault: false,
            flipped: false,
            colors: .standard
        )
        NSGraphicsContext.restoreGraphicsState()

        func gray(at x: Int, _ y: Int) -> CGFloat {
            guard let color = bitmap.colorAt(x: x, y: y)?.usingColorSpace(.genericRGB) else {
                return -1
            }
            return (color.redComponent + color.greenComponent + color.blueComponent) / 3
        }

        let x = 36
        func gray(_ y: Int) -> CGFloat { gray(at: x, y) }
        XCTAssertEqual(gray(0), 0, accuracy: 0.08)
        XCTAssertEqual(gray(1), 170.0 / 255.0, accuracy: 0.08)
        XCTAssertEqual(gray(2), 1, accuracy: 0.08)
        XCTAssertEqual(gray(10), 221.0 / 255.0, accuracy: 0.08)
        XCTAssertEqual(gray(Int(rect.height) - 1), 0, accuracy: 0.08)
        XCTAssertEqual(gray(Int(rect.height) - 2), 128.0 / 255.0, accuracy: 0.08)
        XCTAssertEqual(gray(Int(rect.height) - 3), 170.0 / 255.0, accuracy: 0.08)
    }

    func testPushButtonUsesHTMLActionMetrics() {
        let metrics = ClassicMetrics.standard
        XCTAssertEqual(ClassicTypography.standard.button.pointSize, 14)
        XCTAssertEqual(metrics.buttonCornerRadius, 6)
        XCTAssertEqual(metrics.buttonCapWidth, 8)
        XCTAssertEqual(metrics.buttonPaddingY, 3)
        XCTAssertEqual(metrics.buttonMinWidth, 58)
        XCTAssertEqual(metrics.buttonFaceHeight, 20)
        let ok = ClassicButton(title: "OK")
        let size = metrics.pushButtonSize(title: "OK", isDefault: false)
        XCTAssertEqual(ok.font?.pointSize, 14)
        XCTAssertEqual(ok.intrinsicContentSize, size)
        XCTAssertGreaterThanOrEqual(size.width, 58)
        XCTAssertGreaterThan(size.height, metrics.buttonFaceHeight)
        let font = ClassicTypography.standard.button
        let line = ceil(font.ascender - font.descender)
        XCTAssertEqual(size.height, line + metrics.buttonPaddingY * 2 + metrics.windowBorderWidth * 2)
    }

    func testPushButtonFaceIsFlat() {
        let rect = NSRect(x: 0, y: 0, width: 72, height: 20)
        guard let bitmap = NSBitmapImageRep(
            bitmapDataPlanes: nil,
            pixelsWide: Int(rect.width),
            pixelsHigh: Int(rect.height),
            bitsPerSample: 8,
            samplesPerPixel: 4,
            hasAlpha: true,
            isPlanar: false,
            colorSpaceName: .calibratedRGB,
            bytesPerRow: 0,
            bitsPerPixel: 0
        ) else {
            XCTFail("Could not create bitmap")
            return
        }

        let context = NSGraphicsContext(bitmapImageRep: bitmap)!
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = context
        ClassicBezel.drawPushButton(
            in: rect,
            pressed: false,
            enabled: true,
            isDefault: false,
            flipped: false,
            colors: .standard
        )
        NSGraphicsContext.restoreGraphicsState()

        func gray(at x: Int, _ y: Int) -> CGFloat {
            guard let color = bitmap.colorAt(x: x, y: y)?.usingColorSpace(.genericRGB) else {
                return -1
            }
            return (color.redComponent + color.greenComponent + color.blueComponent) / 3
        }

        let topLeft = gray(at: 8, Int(rect.height) - 8)
        let bottomRight = gray(at: 64, 8)
        XCTAssertGreaterThanOrEqual(topLeft, 0)
        XCTAssertGreaterThanOrEqual(bottomRight, 0)
        XCTAssertEqual(topLeft, bottomRight, accuracy: 0.04)
    }

    func testPressedPushButtonIsSixtyPercentDarker() {
        let rect = NSRect(x: 0, y: 0, width: 72, height: 20)

        func draw(pressed: Bool) -> CGFloat {
            let bitmap = NSBitmapImageRep(
                bitmapDataPlanes: nil,
                pixelsWide: Int(rect.width),
                pixelsHigh: Int(rect.height),
                bitsPerSample: 8,
                samplesPerPixel: 4,
                hasAlpha: true,
                isPlanar: false,
                colorSpaceName: .calibratedRGB,
                bytesPerRow: 0,
                bitsPerPixel: 0
            )!
            let context = NSGraphicsContext(bitmapImageRep: bitmap)!
            NSGraphicsContext.saveGraphicsState()
            NSGraphicsContext.current = context
            ClassicBezel.drawPushButton(
                in: rect,
                pressed: pressed,
                enabled: true,
                isDefault: false,
                flipped: false,
                colors: .standard
            )
            NSGraphicsContext.restoreGraphicsState()
            let color = bitmap.colorAt(x: 36, y: 10)!.usingColorSpace(.genericRGB)!
            return (color.redComponent + color.greenComponent + color.blueComponent) / 3
        }

        let idle = draw(pressed: false)
        let pressed = draw(pressed: true)
        XCTAssertLessThan(pressed, idle)
        XCTAssertEqual(pressed, idle * 0.40, accuracy: 0.08)
    }

    func testWindowWidgetsDoNotPaintOutsideTheirRect() {
        let canvas = NSRect(x: 0, y: 0, width: 80, height: 24)
        let widget = NSRect(x: 8, y: 4, width: 13, height: 13)
        let marker = NSColor(calibratedRed: 1, green: 0, blue: 1, alpha: 1)
        guard let bitmap = NSBitmapImageRep(
            bitmapDataPlanes: nil,
            pixelsWide: Int(canvas.width),
            pixelsHigh: Int(canvas.height),
            bitsPerSample: 8,
            samplesPerPixel: 4,
            hasAlpha: true,
            isPlanar: false,
            colorSpaceName: .calibratedRGB,
            bytesPerRow: 0,
            bitsPerPixel: 0
        ) else {
            XCTFail("Could not create bitmap")
            return
        }

        let context = NSGraphicsContext(bitmapImageRep: bitmap)!
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = context
        marker.setFill()
        canvas.fill()
        ClassicBezel.drawWindowWidget(
            in: widget,
            kind: .close,
            pressed: false,
            flipped: false,
            colors: .standard
        )
        NSGraphicsContext.restoreGraphicsState()

        func isMarker(at x: Int, _ y: Int) -> Bool {
            guard let color = bitmap.colorAt(x: x, y: y)?.usingColorSpace(.genericRGB) else {
                return false
            }
            return color.redComponent > 0.9 && color.greenComponent < 0.1 && color.blueComponent > 0.9
        }

        XCTAssertFalse(isMarker(at: Int(widget.midX), Int(widget.midY)))
        XCTAssertTrue(isMarker(at: 1, 1))
        XCTAssertTrue(isMarker(at: Int(canvas.width) - 2, Int(canvas.height) - 2))
        XCTAssertTrue(isMarker(at: Int(widget.maxX) + 2, Int(widget.midY)))
        XCTAssertTrue(isMarker(at: Int(widget.minX) - 2, Int(widget.midY)))
    }

    func testButtonsHugTitleInsteadOfAFixedWidth() {
        let ok = ClassicButton(title: "OK")
        let create = ClassicButton(title: "Create Account")
        let okSize = ok.intrinsicContentSize
        let createSize = create.intrinsicContentSize
        XCTAssertEqual(okSize, ClassicMetrics.standard.pushButtonSize(title: "OK", isDefault: false))
        XCTAssertEqual(createSize, ClassicMetrics.standard.pushButtonSize(title: "Create Account", isDefault: false))
        XCTAssertGreaterThan(createSize.width, okSize.width)
        XCTAssertEqual(okSize.height, ClassicMetrics.standard.pushButtonSize(title: "OK", isDefault: false).height)
    }

    func testDefaultButtonAddsRingWithoutAMinWidth() {
        let signIn = ClassicButton(title: "Sign In", keyEquivalent: "\r")
        let size = signIn.intrinsicContentSize
        XCTAssertEqual(size, ClassicMetrics.standard.pushButtonSize(title: "Sign In", isDefault: true))
        XCTAssertEqual(size.height, ClassicMetrics.standard.buttonHeight)
    }

    func testCheckboxHugsTitleAndUsesTheFieldWellSize() {
        let box = ClassicCheckbox(title: "Save password")
        let size = box.intrinsicContentSize
        XCTAssertEqual(size, ClassicMetrics.standard.sizeOfCheckbox(title: "Save password"))
        XCTAssertGreaterThanOrEqual(size.height, ClassicMetrics.standard.checkboxSize)
        XCTAssertTrue(ClassicLayout.hugsWidth(box))
        XCTAssertTrue(ClassicLayout.hugsWidth(ClassicButton(title: "OK")))
        XCTAssertFalse(ClassicLayout.hugsWidth(ClassicTextField()))
    }

    func testFieldContentRectIsTheSameInsetForIdleAndEditing() {
        let bounds = NSRect(x: 0, y: 0, width: 200, height: ClassicMetrics.standard.fittedFieldHeight)
        let content = ClassicTextLayout.contentRect(forBounds: bounds)
        let pad = ClassicMetrics.standard.fieldInset
        XCTAssertEqual(content.origin.x, pad, accuracy: 0.5)
        XCTAssertEqual(content.origin.y, pad, accuracy: 0.5)
        XCTAssertEqual(content.width, bounds.width - pad * 2, accuracy: 1)
        XCTAssertEqual(content.height, bounds.height - pad * 2, accuracy: 1)
    }

    func testScrollWellUsesTheSharedWellInset() {
        let scroll = ClassicScrollView()
        let inset = ClassicMetrics.standard.wellInset
        XCTAssertEqual(scroll.contentInsets.top, inset)
        XCTAssertEqual(scroll.contentInsets.left, inset)
        XCTAssertEqual(scroll.contentInsets.bottom, inset)
        XCTAssertEqual(scroll.contentInsets.right, inset)
    }
}
