import AppKit
import Foundation

/// Interactive hotspot editor for the strip faceplate (design-space = PNG pixels).
final class ControlStripCalibration {
    var isEnabled = true
    var showCenters = true

    private(set) var working: [ControlStripHotspotID: ControlStripHotspot]
    var selectedID: ControlStripHotspotID?
    private(set) var designSize: CGSize

    init(designSize: CGSize) {
        self.designSize = designSize
        working = ControlStripLayout.hotspots
        seedIfEmpty()
    }

    /// Starter boxes across the plate when layout is still all zeros.
    func seedIfEmpty() {
        let empty = working.values.allSatisfy { $0.rect.width < 1 || $0.rect.height < 1 }
        guard empty, designSize.width > 0, designSize.height > 0 else { return }

        let buttons = ControlStripHotspotID.buttons
        let handleWidth = min(48, designSize.width * 0.08)
        let buttonBand = max(0, designSize.width - handleWidth)
        let cell = buttonBand / CGFloat(max(buttons.count, 1))
        var next: [ControlStripHotspotID: ControlStripHotspot] = [:]
        for (index, id) in buttons.enumerated() {
            next[id] = ControlStripHotspot(
                rect: CGRect(x: CGFloat(index) * cell, y: 0, width: cell, height: designSize.height)
            )
        }
        next[.handle] = ControlStripHotspot(
            rect: CGRect(x: buttonBand, y: 0, width: handleWidth, height: designSize.height)
        )
        working = next
    }

    func resetAll() {
        working = ControlStripLayout.hotspots
        seedIfEmpty()
    }

    func resetSelected() {
        guard let selectedID else { return }
        working[selectedID] = ControlStripLayout.hotspot(selectedID)
        if (working[selectedID]?.rect.width ?? 0) < 1 {
            seedIfEmpty()
        }
    }

    func select(atDesignPoint point: CGPoint) {
        var best: (ControlStripHotspotID, CGFloat)?
        for id in ControlStripLayout.orderedIDs {
            guard let spot = working[id], spot.rect.contains(point) else { continue }
            let area = max(1, spot.rect.width * spot.rect.height)
            if best == nil || area < best!.1 {
                best = (id, area)
            }
        }
        selectedID = best?.0
    }

    func selectNext(reverse: Bool = false) {
        let ids = ControlStripLayout.orderedIDs
        guard !ids.isEmpty else { return }
        guard let selectedID, let idx = ids.firstIndex(of: selectedID) else {
            self.selectedID = reverse ? ids.last : ids.first
            return
        }
        let next = reverse
            ? ids[(idx - 1 + ids.count) % ids.count]
            : ids[(idx + 1) % ids.count]
        self.selectedID = next
    }

    func nudge(dx: CGFloat, dy: CGFloat) {
        mutateSelected { rect in
            rect.origin.x += dx
            rect.origin.y += dy
        }
    }

    func resize(dWidth: CGFloat, dHeight: CGFloat) {
        mutateSelected { rect in
            rect.size.width = max(4, rect.size.width + dWidth)
            rect.size.height = max(4, rect.size.height + dHeight)
        }
    }

    private func mutateSelected(_ body: (inout CGRect) -> Void) {
        guard let selectedID, var spot = working[selectedID] else { return }
        body(&spot.rect)
        working[selectedID] = spot
    }

    /// Swift source for pasting into `ControlStripLayout`.
    func swiftSourceDump() -> String {
        var lines: [String] = [
            "// Calibrated BananaPeel hotspots — paste into ControlStripLayout.swift",
            "static let designSize = CGSize(width: \(fmt(designSize.width)), height: \(fmt(designSize.height)))",
            "",
            "static let hotspots: [ControlStripHotspotID: ControlStripHotspot] = [",
        ]
        for id in ControlStripLayout.orderedIDs {
            guard let spot = working[id] else { continue }
            let r = spot.rect
            lines.append(
                "    .\(id.rawValue): ControlStripHotspot(rect: CGRect(x: \(fmt(r.minX)), y: \(fmt(r.minY)), width: \(fmt(r.width)), height: \(fmt(r.height)))),"
            )
        }
        lines.append("]")
        return lines.joined(separator: "\n")
    }

    private func fmt(_ value: CGFloat) -> String {
        if value == value.rounded() {
            return String(format: "%.0f", Double(value))
        }
        return String(format: "%.1f", Double(value))
    }

    func readoutLines() -> [String] {
        var lines = [
            "BANANAPEEL CALIBRATION  [`] or [Esc] close   [Tab] cycle   [C] centers",
            "Drag a tile to move · yellow corner resizes · arrows nudge · ⌥arrows resize · [P] copy",
            "[+][−] or pinch zoom · [0] fit · scroll or drag the background to pan",
            "Plate \(Int(designSize.width))×\(Int(designSize.height))px",
        ]
        if let selectedID, let spot = working[selectedID] {
            let r = spot.rect
            lines.append(
                "\(selectedID.displayName)  x=\(Int(r.minX)) y=\(Int(r.minY)) w=\(Int(r.width)) h=\(Int(r.height))"
            )
        } else {
            lines.append("No selection — click a region")
        }
        return lines
    }
}
