import AppKit
import ClassicUI

/// Classic CLUT grid — click a cell to paint. New/Old preview like old palette pickers.
final class VistaCLUTView: NSView {
    var selectedIndex: Int = 0 {
        didSet { needsDisplay = true }
    }

    var previousIndex: Int = 0 {
        didSet { needsDisplay = true }
    }

    var isEnabled = true {
        didSet { alphaValue = isEnabled ? 1 : 0.45 }
    }

    var onPick: ((Int) -> Void)?

    private let cellSize: CGFloat = 8
    private let gridWidth = CGFloat(VistaPalette.columns) * 8
    private let gridHeight = CGFloat(VistaPalette.rows) * 8

    override var isFlipped: Bool { true }
    override var intrinsicContentSize: NSSize {
        NSSize(width: gridWidth + 56, height: gridHeight + 4)
    }

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        wantsLayer = false
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func draw(_ dirtyRect: NSRect) {
        let colors = ClassicColors.standard
        let grid = NSRect(x: 0, y: 0, width: gridWidth, height: gridHeight)

        // Recessed well
        colors.shadow.setFill()
        grid.insetBy(dx: -1, dy: -1).fill()
        colors.windowBorder.setStroke()
        let border = NSBezierPath(rect: grid.insetBy(dx: 0.5, dy: 0.5))
        border.lineWidth = 1
        border.stroke()

        for row in 0..<VistaPalette.rows {
            for col in 0..<VistaPalette.columns {
                let index = row * VistaPalette.columns + col
                let cell = NSRect(
                    x: CGFloat(col) * cellSize,
                    y: CGFloat(row) * cellSize,
                    width: cellSize,
                    height: cellSize
                )
                VistaPalette.nsColor(at: index).setFill()
                cell.fill()
                if index == selectedIndex {
                    colors.windowBorder.setStroke()
                    let sel = NSBezierPath(rect: cell.insetBy(dx: 0.5, dy: 0.5))
                    sel.lineWidth = 1
                    sel.stroke()
                    NSColor.white.setStroke()
                    NSBezierPath(rect: cell.insetBy(dx: 1.5, dy: 1.5)).stroke()
                }
            }
        }

        // New / Old chips
        let chipX = gridWidth + 8
        let chipW: CGFloat = 40
        let chipH: CGFloat = 28
        drawLabeledChip(
            title: "New:",
            color: VistaPalette.nsColor(at: selectedIndex),
            origin: NSPoint(x: chipX, y: 4),
            size: NSSize(width: chipW, height: chipH)
        )
        drawLabeledChip(
            title: "Old:",
            color: VistaPalette.nsColor(at: previousIndex),
            origin: NSPoint(x: chipX, y: 4 + chipH + 10),
            size: NSSize(width: chipW, height: chipH)
        )
    }

    private func drawLabeledChip(title: String, color: NSColor, origin: NSPoint, size: NSSize) {
        let colors = ClassicColors.standard
        let attrs: [NSAttributedString.Key: Any] = [
            .font: ClassicTypography.chicago(ofSize: 10),
            .foregroundColor: colors.bodyText,
        ]
        (title as NSString).draw(at: NSPoint(x: origin.x, y: origin.y - 12), withAttributes: attrs)
        let chip = NSRect(origin: origin, size: size)
        colors.windowBorder.setFill()
        chip.insetBy(dx: -1, dy: -1).fill()
        color.setFill()
        chip.fill()
    }

    override func mouseDown(with event: NSEvent) {
        guard isEnabled else { return }
        let point = convert(event.locationInWindow, from: nil)
        guard point.x >= 0, point.x < gridWidth, point.y >= 0, point.y < gridHeight else { return }
        let col = Int(point.x / cellSize)
        let row = Int(point.y / cellSize)
        let index = row * VistaPalette.columns + col
        guard index >= 0, index < VistaPalette.swatchCount else { return }
        previousIndex = selectedIndex
        selectedIndex = index
        onPick?(index)
    }
}
