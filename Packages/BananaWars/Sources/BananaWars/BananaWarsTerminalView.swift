import AppKit
import ClassicUI

/// Pixel-faithful Dopewars layout. Colors come from `palette`.
final class BananaWarsTerminalView: NSView {
    var palette: BananaWarsPalette = .dopewars {
        didSet {
            layer?.backgroundColor = palette.field.cgColor
            needsDisplay = true
        }
    }

    var headerLeft = ""
    var headerRight = ""
    var statsLines: [(label: String, value: String, emphasize: Bool)] = []
    var locationTitle = ""
    var coolerTitle = "Cooler"
    var coolerLines: [String] = []
    var marketIntro = ""
    var priceColumns: [[String]] = []
    /// Encounter / outcome narrative in the market panel.
    var detailLines: [(text: String, bad: Bool)] = []
    var prompt = ""
    /// Persistent left-side hint (not part of the centered action ask).
    var helpHint = "H>elp"
    /// Full-width market options (Gob's suit quote).
    var marketWideLines: [String] = []
    var toastTitle = ""
    /// Body paragraphs for the in-game modal (stand toast or help).
    var toastLines: [String] = []
    var toastVisible = false {
        didSet {
            if toastVisible != oldValue {
                toastScrollY = 0
                draggingToastKnob = false
            }
        }
    }
    var onToastDismiss: (() -> Void)?

    private var toastScrollY: CGFloat = 0
    private var draggingToastKnob = false
    private let toastLineHeight: CGFloat = 17

    override var isFlipped: Bool { true }
    override var acceptsFirstResponder: Bool { true }

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        wantsLayer = true
        layer?.backgroundColor = palette.field.cgColor
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func mouseDown(with event: NSEvent) {
        if toastVisible {
            let point = convert(event.locationInWindow, from: nil)
            if toastHitOK(at: point) {
                onToastDismiss?()
                return
            }
            let layout = toastLayout()
            if let track = layout.scrollbar, track.contains(point) {
                draggingToastKnob = true
                jumpToastScroll(to: point.y, layout: layout)
                return
            }
            return
        }
        super.mouseDown(with: event)
    }

    override func mouseDragged(with event: NSEvent) {
        if draggingToastKnob {
            let layout = toastLayout()
            jumpToastScroll(to: convert(event.locationInWindow, from: nil).y, layout: layout)
            return
        }
        super.mouseDragged(with: event)
    }

    override func mouseUp(with event: NSEvent) {
        draggingToastKnob = false
        super.mouseUp(with: event)
    }

    override func scrollWheel(with event: NSEvent) {
        guard toastVisible else {
            super.scrollWheel(with: event)
            return
        }
        let delta = event.hasPreciseScrollingDeltas
            ? event.scrollingDeltaY
            : event.scrollingDeltaY * toastLineHeight
        scrollToast(by: -delta)
    }

    /// Arrow keys, page up/down, home/end, and space (page down).
    @discardableResult
    func handleToastScroll(_ event: NSEvent) -> Bool {
        guard toastVisible else { return false }
        let layout = toastLayout()
        let page = max(toastLineHeight, layout.body.height - toastLineHeight)
        switch event.keyCode {
        case 126: // up
            scrollToast(by: -toastLineHeight)
            return true
        case 125: // down
            scrollToast(by: toastLineHeight)
            return true
        case 116: // page up
            scrollToast(by: -page)
            return true
        case 121: // page down
            scrollToast(by: page)
            return true
        case 115: // home
            toastScrollY = 0
            needsDisplay = true
            return true
        case 119: // end
            toastScrollY = layout.maxScroll
            needsDisplay = true
            return true
        default:
            break
        }
        if event.charactersIgnoringModifiers == " " {
            scrollToast(by: page)
            return true
        }
        return false
    }

    override func draw(_ dirtyRect: NSRect) {
        let c = palette
        c.field.setFill()
        bounds.fill()

        let side: CGFloat = 16
        let topPad: CGFloat = 10
        let topBarH: CGFloat = 22
        let marketH = max(200, floor(bounds.height * 0.36))

        let contentW = bounds.width - side * 2
        let topBar = NSRect(x: side, y: topPad, width: contentW, height: topBarH)
        let boxTop = topBar.maxY + 4
        let boxBottom = bounds.height - marketH - 8
        let box = NSRect(x: side, y: boxTop, width: contentW, height: max(160, boxBottom - boxTop))
        let market = NSRect(
            x: side + 8,
            y: box.maxY + 14,
            width: contentW - 16,
            height: bounds.height - box.maxY - 22
        )

        drawTopBar(topBar, colors: c)
        drawMainWindow(box, colors: c)
        drawMarket(market, colors: c)
        if toastVisible {
            drawToast(colors: c)
        }
    }

    private func font(size: CGFloat) -> NSFont {
        ClassicTypography.terminus(ofSize: size)
    }

    private func drawTopBar(_ rect: NSRect, colors c: BananaWarsPalette) {
        let attrs: [NSAttributedString.Key: Any] = [
            .font: font(size: 15),
            .foregroundColor: c.topBarText,
        ]
        (headerLeft as NSString).draw(at: NSPoint(x: rect.minX + 2, y: rect.minY + 2), withAttributes: attrs)
        let right = (headerRight as NSString)
        let size = right.size(withAttributes: attrs)
        right.draw(at: NSPoint(x: rect.maxX - size.width - 2, y: rect.minY + 2), withAttributes: attrs)
    }

    private func drawMainWindow(_ rect: NSRect, colors c: BananaWarsPalette) {
        c.window.setFill()
        rect.fill()
        strokeDouble(rect, color: c.border)

        let headerH: CGFloat = 28
        let splitX = rect.minX + floor(rect.width * 0.48)

        let leftHeader = NSRect(x: rect.minX, y: rect.minY, width: splitX - rect.minX, height: headerH)
        let rightHeader = NSRect(x: splitX, y: rect.minY, width: rect.maxX - splitX, height: headerH)
        let titleAttrs: [NSAttributedString.Key: Any] = [
            .font: font(size: 15),
            .foregroundColor: c.windowText,
        ]

        drawCentered("Stats", in: leftHeader, attrs: titleAttrs)

        let locSize = (locationTitle as NSString).size(withAttributes: titleAttrs)
        let locBoxW = max(locSize.width + 24, 80)
        let locBox = NSRect(
            x: rect.midX - locBoxW / 2,
            y: rect.minY + 4,
            width: locBoxW,
            height: headerH - 8
        )
        c.window.setFill()
        locBox.fill()
        strokeSingle(locBox, color: c.border)
        drawCentered(locationTitle, in: locBox, attrs: titleAttrs)

        drawCentered(coolerTitle, in: rightHeader, attrs: titleAttrs)

        c.border.setStroke()
        let hline = NSBezierPath()
        hline.move(to: NSPoint(x: rect.minX + 3, y: rect.minY + headerH))
        hline.line(to: NSPoint(x: rect.maxX - 3, y: rect.minY + headerH))
        hline.lineWidth = 1
        hline.stroke()

        strokeVDouble(x: splitX, fromY: rect.minY + headerH, toY: rect.maxY - 3, color: c.border)

        let padX: CGFloat = 18
        let padY: CGFloat = 16
        let lineH: CGFloat = 26
        var y = rect.minY + headerH + padY

        for row in statsLines {
            let color = row.emphasize ? c.debtText : c.windowText
            let labelAttrs: [NSAttributedString.Key: Any] = [
                .font: font(size: 15),
                .foregroundColor: color,
            ]
            let valueAttrs: [NSAttributedString.Key: Any] = [
                .font: font(size: 15),
                .foregroundColor: color,
            ]
            (row.label as NSString).draw(
                at: NSPoint(x: rect.minX + padX, y: y),
                withAttributes: labelAttrs
            )
            let vSize = (row.value as NSString).size(withAttributes: valueAttrs)
            (row.value as NSString).draw(
                at: NSPoint(x: splitX - padX - vSize.width, y: y),
                withAttributes: valueAttrs
            )
            y += lineH
        }

        y = rect.minY + headerH + padY
        let invAttrs: [NSAttributedString.Key: Any] = [
            .font: font(size: 15),
            .foregroundColor: c.windowText,
        ]
        for line in coolerLines.prefix(9) {
            (line as NSString).draw(
                at: NSPoint(x: splitX + padX, y: y),
                withAttributes: invAttrs
            )
            y += lineH
            if y > rect.maxY - 10 { break }
        }
    }

    private func drawMarket(_ rect: NSRect, colors c: BananaWarsPalette) {
        let bodyAttrs: [NSAttributedString.Key: Any] = [
            .font: font(size: 15),
            .foregroundColor: c.marketText,
        ]
        let promptAttrs: [NSAttributedString.Key: Any] = [
            .font: font(size: 15),
            .foregroundColor: c.promptText,
        ]

        var y = rect.minY
        let promptReserve: CGFloat = 36
        let lineH: CGFloat = 22
        let wideFont = font(size: 15)
        let wideWrapped = wrapLines(marketWideLines, width: rect.width, font: wideFont)

        let detailFont = font(size: 14)
        if !detailLines.isEmpty {
            let wrapped = wrapDetail(detailLines, width: rect.width, font: detailFont)
            let maxDetail = priceColumns.isEmpty || detailLines.contains(where: \.bad) ? 12 : 4
            for line in wrapped.prefix(maxDetail) {
                if y > rect.maxY - promptReserve - 50 { break }
                let attrs: [NSAttributedString.Key: Any] = [
                    .font: detailFont,
                    .foregroundColor: line.bad ? c.badText : c.marketText,
                ]
                (line.text as NSString).draw(at: NSPoint(x: rect.minX, y: y), withAttributes: attrs)
                y += 17
            }
            y += 8
        } else if !marketIntro.isEmpty {
            (marketIntro as NSString).draw(at: NSPoint(x: rect.minX, y: y), withAttributes: bodyAttrs)
            y += 26
        }

        if !priceColumns.isEmpty {
            let colCount = max(priceColumns.count, 1)
            let colW = rect.width / CGFloat(colCount)
            var maxRows = 0
            for col in priceColumns {
                maxRows = max(maxRows, col.count)
            }
            for row in 0..<maxRows {
                if y > rect.maxY - promptReserve { break }
                for (ci, col) in priceColumns.enumerated() {
                    guard row < col.count else { continue }
                    (col[row] as NSString).draw(
                        at: NSPoint(x: rect.minX + colW * CGFloat(ci), y: y),
                        withAttributes: bodyAttrs
                    )
                }
                y += lineH
            }
        }

        if !wideWrapped.isEmpty {
            for line in wideWrapped {
                if y > rect.maxY - promptReserve { break }
                (line as NSString).draw(
                    at: NSPoint(x: rect.minX, y: y),
                    withAttributes: bodyAttrs
                )
                y += lineH
            }
        }

        let promptY = rect.maxY - 22
        if !helpHint.isEmpty {
            (helpHint as NSString).draw(
                at: NSPoint(x: rect.minX, y: promptY),
                withAttributes: promptAttrs
            )
        }
        let promptSize = (prompt as NSString).size(withAttributes: promptAttrs)
        (prompt as NSString).draw(
            at: NSPoint(x: rect.midX - promptSize.width / 2, y: promptY),
            withAttributes: promptAttrs
        )
    }

    private struct ToastLayout {
        var panel: NSRect
        var body: NSRect
        var scrollbar: NSRect?
        var ok: NSRect
        var wrapped: [String]
        var contentHeight: CGFloat
        var maxScroll: CGFloat
    }

    private func toastLayout() -> ToastLayout {
        let lineH = toastLineHeight
        let w: CGFloat = min(560, bounds.width - 60)
        let bodyFont = font(size: 13)
        let titleH: CGFloat = 42
        let hPad: CGFloat = 20
        let scrollW: CGFloat = 12

        var wrapped = wrapLines(toastLines, width: w - hPad * 2, font: bodyFont)
        var contentHeight = CGFloat(max(wrapped.count, 1)) * lineH
        let maxH = max(150, bounds.height - 40)
        let naturalH = titleH + contentHeight + 56 + 8
        let h = min(maxH, max(150, naturalH))
        let panel = NSRect(
            x: (bounds.width - w) / 2,
            y: (bounds.height - h) / 2,
            width: w,
            height: h
        )
        let ok = toastOKFrame(in: panel)
        var body = NSRect(
            x: panel.minX + hPad,
            y: panel.minY + titleH,
            width: panel.width - hPad * 2,
            height: max(0, ok.minY - 12 - (panel.minY + titleH))
        )
        var scrollbar: NSRect?
        if contentHeight > body.height + 0.5 {
            body.size.width -= scrollW + 6
            wrapped = wrapLines(toastLines, width: body.width, font: bodyFont)
            contentHeight = CGFloat(max(wrapped.count, 1)) * lineH
            scrollbar = NSRect(
                x: panel.maxX - 10 - scrollW,
                y: body.minY,
                width: scrollW,
                height: body.height
            )
        }
        return ToastLayout(
            panel: panel,
            body: body,
            scrollbar: scrollbar,
            ok: ok,
            wrapped: wrapped,
            contentHeight: contentHeight,
            maxScroll: max(0, contentHeight - body.height)
        )
    }

    private func toastOKFrame(in panel: NSRect) -> NSRect {
        let label = "OK"
        let attrs: [NSAttributedString.Key: Any] = [.font: font(size: 15)]
        let size = (label as NSString).size(withAttributes: attrs)
        let bw = size.width + 36
        let bh: CGFloat = 28
        return NSRect(
            x: panel.midX - bw / 2,
            y: panel.maxY - bh - 16,
            width: bw,
            height: bh
        )
    }

    private func toastHitOK(at point: NSPoint) -> Bool {
        toastLayout().ok.contains(point)
    }

    private func scrollToast(by delta: CGFloat) {
        let layout = toastLayout()
        toastScrollY = min(max(0, toastScrollY + delta), layout.maxScroll)
        needsDisplay = true
    }

    private func jumpToastScroll(to y: CGFloat, layout: ToastLayout) {
        guard let track = layout.scrollbar, layout.maxScroll > 0 else { return }
        let fraction = min(1, layout.body.height / max(layout.contentHeight, 1))
        let knobH = max(18, track.height * fraction)
        let travel = max(1, track.height - knobH)
        let t = min(1, max(0, (y - track.minY - knobH / 2) / travel))
        toastScrollY = t * layout.maxScroll
        needsDisplay = true
    }

    private func toastKnobFrame(layout: ToastLayout) -> NSRect? {
        guard let track = layout.scrollbar else { return nil }
        let fraction = min(1, layout.body.height / max(layout.contentHeight, 1))
        let knobH = max(18, track.height * fraction)
        let travel = track.height - knobH
        let t = layout.maxScroll > 0 ? min(1, max(0, toastScrollY / layout.maxScroll)) : 0
        return NSRect(x: track.minX, y: track.minY + travel * t, width: track.width, height: knobH)
    }

    private func drawToast(colors c: BananaWarsPalette) {
        NSColor.black.withAlphaComponent(0.45).setFill()
        bounds.fill()

        let layout = toastLayout()
        toastScrollY = min(max(0, toastScrollY), layout.maxScroll)
        let panel = layout.panel
        c.window.setFill()
        panel.fill()
        strokeDouble(panel, color: c.border)

        let titleAttrs: [NSAttributedString.Key: Any] = [
            .font: font(size: 16),
            .foregroundColor: c.windowText,
        ]
        let bodyAttrs: [NSAttributedString.Key: Any] = [
            .font: font(size: 13),
            .foregroundColor: c.windowText,
        ]
        let titleSize = (toastTitle as NSString).size(withAttributes: titleAttrs)
        (toastTitle as NSString).draw(
            at: NSPoint(x: panel.midX - titleSize.width / 2, y: panel.minY + 14),
            withAttributes: titleAttrs
        )

        let centered = toastLines.count <= 1
        NSGraphicsContext.saveGraphicsState()
        NSBezierPath(rect: layout.body).addClip()
        var y = layout.body.minY - toastScrollY
        for line in layout.wrapped {
            let size = (line as NSString).size(withAttributes: bodyAttrs)
            let x = centered
                ? layout.body.midX - size.width / 2
                : layout.body.minX
            (line as NSString).draw(at: NSPoint(x: x, y: y), withAttributes: bodyAttrs)
            y += toastLineHeight
        }
        NSGraphicsContext.restoreGraphicsState()

        if let track = layout.scrollbar, let knob = toastKnobFrame(layout: layout) {
            c.field.setFill()
            track.fill()
            strokeSingle(track, color: c.border)
            c.windowText.setFill()
            knob.fill()
        }

        let ok = layout.ok
        c.field.setFill()
        ok.fill()
        strokeSingle(ok, color: c.border)
        let okAttrs: [NSAttributedString.Key: Any] = [
            .font: font(size: 15),
            .foregroundColor: c.promptText,
        ]
        let okSize = ("OK" as NSString).size(withAttributes: okAttrs)
        ("OK" as NSString).draw(
            at: NSPoint(x: ok.midX - okSize.width / 2, y: ok.midY - okSize.height / 2),
            withAttributes: okAttrs
        )
    }

    private func wrapDetail(
        _ paragraphs: [(text: String, bad: Bool)],
        width: CGFloat,
        font: NSFont
    ) -> [(text: String, bad: Bool)] {
        var out: [(text: String, bad: Bool)] = []
        for (index, paragraph) in paragraphs.enumerated() {
            let wrapped = wrapLines([paragraph.text], width: width, font: font)
            for line in wrapped {
                out.append((line, paragraph.bad && !line.isEmpty))
            }
            if index < paragraphs.count - 1 {
                out.append(("", false))
            }
        }
        return out
    }

    private func wrapLines(_ paragraphs: [String], width: CGFloat, font: NSFont) -> [String] {
        var out: [String] = []
        let attrs: [NSAttributedString.Key: Any] = [.font: font]
        for (pi, paragraph) in paragraphs.enumerated() {
            var line = ""
            for word in paragraph.split(separator: " ", omittingEmptySubsequences: false) {
                let candidate = line.isEmpty ? String(word) : line + " " + word
                let w = (candidate as NSString).size(withAttributes: attrs).width
                if w <= width || line.isEmpty {
                    line = candidate
                } else {
                    out.append(line)
                    line = String(word)
                }
            }
            if !line.isEmpty { out.append(line) }
            if pi < paragraphs.count - 1 {
                out.append("") // paragraph gap
            }
        }
        return out
    }

    private func drawCentered(_ text: String, in rect: NSRect, attrs: [NSAttributedString.Key: Any]) {
        let size = (text as NSString).size(withAttributes: attrs)
        (text as NSString).draw(
            at: NSPoint(
                x: rect.midX - size.width / 2,
                y: rect.midY - size.height / 2
            ),
            withAttributes: attrs
        )
    }

    private func strokeDouble(_ rect: NSRect, color: NSColor) {
        color.setStroke()
        let outer = NSBezierPath(rect: rect.insetBy(dx: 1.5, dy: 1.5))
        outer.lineWidth = 1
        outer.stroke()
        let inner = NSBezierPath(rect: rect.insetBy(dx: 3.5, dy: 3.5))
        inner.lineWidth = 1
        inner.stroke()
    }

    private func strokeSingle(_ rect: NSRect, color: NSColor) {
        color.setStroke()
        let path = NSBezierPath(rect: rect.insetBy(dx: 0.5, dy: 0.5))
        path.lineWidth = 1
        path.stroke()
    }

    private func strokeVDouble(x: CGFloat, fromY: CGFloat, toY: CGFloat, color: NSColor) {
        color.setStroke()
        for offset: CGFloat in [-1, 1] {
            let path = NSBezierPath()
            path.move(to: NSPoint(x: x + offset, y: fromY + 1))
            path.line(to: NSPoint(x: x + offset, y: toY))
            path.lineWidth = 1
            path.stroke()
        }
    }
}
