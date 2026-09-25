import AppKit
import XCTest
@testable import ClassicUI

final class ClassicTextFieldLayoutTests: XCTestCase {
    override func setUp() {
        super.setUp()
        _ = NSApplication.shared
    }

    func testIdleTextLivesInThePaddedContentRect() {
        let field = hostedField(ClassicTextField())
        field.stringValue = "H"
        field.window?.makeFirstResponder(nil)
        field.display()

        let content = ClassicTextLayout.contentRect(forBounds: field.bounds)
        XCTAssertEqual(content.origin.x, ClassicTextLayout.pad, accuracy: 0.5)
        XCTAssertEqual(content.origin.y, ClassicTextLayout.pad, accuracy: 0.5)

        let ink = inkHorizontalStart(in: field)
        XCTAssertNotNil(ink, "expected to find the letter in the well")
        guard let ink else { return }
        XCTAssertEqual(
            Double(ink),
            Double(content.minX),
            accuracy: 2,
            "idle glyphs should start at the base padding, not the well edge"
        )
        XCTAssertGreaterThan(ink, 2, "idle glyphs must not sit on the inner border")
    }

    func testFocusKeepsTheSamePaddingAsBlur() {
        let field = hostedField(ClassicTextField())
        field.stringValue = "H"
        let idle = ClassicTextLayout.contentRect(forBounds: field.bounds)

        XCTAssertTrue(field.window?.makeFirstResponder(field) ?? false)
        field.layoutSubtreeIfNeeded()
        ClassicTextLayout.syncEditor(of: field)

        let focused = ClassicTextLayout.textRect(in: field)
        XCTAssertEqual(focused.minX, idle.minX, accuracy: 0.5)
        XCTAssertEqual(focused.minY, idle.minY, accuracy: 0.5)
        XCTAssertEqual(focused.width, idle.width, accuracy: 1)
        XCTAssertEqual(focused.height, idle.height, accuracy: 1)

        let editor = field.currentEditor() as? NSTextView
        XCTAssertEqual(editor?.textContainer?.lineFragmentPadding ?? -1, 0)
    }

    func testPaddingSurvivesAppKitResettingTheEditorFrame() {
        let field = hostedField(ClassicTextField())
        field.stringValue = "H"
        let idle = ClassicTextLayout.contentRect(forBounds: field.bounds)
        XCTAssertTrue(field.window?.makeFirstResponder(field) ?? false)
        field.layoutSubtreeIfNeeded()

        guard let editor = field.currentEditor() as? NSTextView else {
            XCTFail("expected a field editor")
            return
        }
        editor.frame = field.bounds
        editor.textContainerInset = .zero
        editor.textContainer?.lineFragmentPadding = 5
        ClassicTextLayout.syncEditor(of: field)

        let focused = ClassicTextLayout.textRect(in: field)
        XCTAssertEqual(focused.minX, idle.minX, accuracy: 0.5)
        XCTAssertEqual(focused.minY, idle.minY, accuracy: 0.5)
        XCTAssertEqual(editor.textContainer?.lineFragmentPadding ?? -1, 0)
        XCTAssertEqual(editor.textContainerInset.width, ClassicTextLayout.pad, accuracy: 0.5)
        XCTAssertEqual(editor.textContainerInset.height, ClassicTextLayout.pad, accuracy: 0.5)
    }

    func testFocusedFieldEditorPreservesHorizontalScrolling() {
        let field = hostedField(ClassicTextField())
        XCTAssertTrue(field.window?.makeFirstResponder(field) ?? false)
        field.layoutSubtreeIfNeeded()
        ClassicTextLayout.syncEditor(of: field)

        guard let editor = field.currentEditor() as? NSTextView else {
            XCTFail("expected a field editor")
            return
        }
        XCTAssertTrue(field.cell?.isScrollable ?? false)
        XCTAssertTrue(editor.isHorizontallyResizable)
        XCTAssertFalse(editor.textContainer?.widthTracksTextView ?? true)
    }

    func testSecureFieldUsesTheSamePadding() {
        let field = hostedField(ClassicSecureTextField())
        field.stringValue = "pass"
        let idle = ClassicTextLayout.contentRect(forBounds: field.bounds)
        XCTAssertTrue(field.window?.makeFirstResponder(field) ?? false)
        field.layoutSubtreeIfNeeded()
        ClassicTextLayout.syncEditor(of: field)
        let focused = ClassicTextLayout.textRect(in: field)
        XCTAssertEqual(focused.minX, idle.minX, accuracy: 0.5)
        XCTAssertEqual(focused.minY, idle.minY, accuracy: 0.5)
    }

    func testSecureFieldDoesNotUseThePlainClassicFieldEditor() {
        let field = ClassicSecureTextField()
        field.stringValue = "secret"
        let height = ClassicMetrics.standard.fittedFieldHeight
        field.frame = NSRect(x: 0, y: 0, width: 220, height: height)
        let window = ClassicWindow(
            title: "Sign In",
            contentSize: field.frame.size
        )
        window.bodyView.addSubview(field)
        field.translatesAutoresizingMaskIntoConstraints = true
        field.frame = window.bodyView.bounds
        window.makeKeyAndOrderFront(nil)
        XCTAssertTrue(window.makeFirstResponder(field))
        field.layoutSubtreeIfNeeded()

        guard let editor = field.currentEditor() else {
            XCTFail("expected a secure field editor")
            return
        }
        XCTAssertFalse(
            editor is ClassicTextView,
            "password fields must not share the plain Classic field editor"
        )
    }

    private func hostedField<Field: NSTextField>(_ field: Field) -> Field {
        let height = ClassicMetrics.standard.fittedFieldHeight
        field.translatesAutoresizingMaskIntoConstraints = true
        field.frame = NSRect(x: 0, y: 0, width: 220, height: height)
        let window = NSWindow(
            contentRect: field.frame,
            styleMask: .borderless,
            backing: .buffered,
            defer: false
        )
        window.contentView = field
        window.isReleasedWhenClosed = false
        window.makeKeyAndOrderFront(nil)
        field.layoutSubtreeIfNeeded()
        return field
    }

    private func inkHorizontalStart(in view: NSView) -> Int? {
        let bounds = view.bounds
        let rep = view.bitmapImageRepForCachingDisplay(in: bounds)!
        view.cacheDisplay(in: bounds, to: rep)
        let scale = max(1, CGFloat(rep.pixelsHigh) / max(1, bounds.height))
        var firstX: Int?
        let inset = Int(2 * scale)
        for y in inset..<(rep.pixelsHigh - inset) {
            var darkOnRow = 0
            var rowFirst: Int?
            for x in inset..<(rep.pixelsWide - inset) {
                guard let color = rep.colorAt(x: x, y: y) else { continue }
                var r: CGFloat = 0, g: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0
                color.getRed(&r, green: &g, blue: &b, alpha: &a)
                if a > 0.2 && r < 0.65 && g < 0.65 && b < 0.65 {
                    darkOnRow += 1
                    if rowFirst == nil {
                        rowFirst = Int((CGFloat(x) / scale).rounded(.down))
                    }
                }
            }
            guard darkOnRow < rep.pixelsWide - inset * 4, let rowFirst else { continue }
            if firstX == nil || rowFirst < firstX! {
                firstX = rowFirst
            }
        }
        return firstX
    }
}
