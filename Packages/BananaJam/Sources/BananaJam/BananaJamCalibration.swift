import AppKit
import Foundation

/// Interactive registration editor for faceplate regions (design-space pixels).
final class BananaJamCalibration {
    var isEnabled = false
    var showCenters = true

    private(set) var working: [BananaJamControlID: RegisteredControl]
    var selectedID: BananaJamControlID?

    init() {
        working = BananaJamLayout.controls
    }

    func resetAll() {
        working = BananaJamLayout.controls
    }

    func resetSelected() {
        guard let selectedID else { return }
        working[selectedID] = BananaJamLayout.control(selectedID)
    }

    func select(atDesignPoint point: CGPoint) {
        // Prefer the smallest containing region.
        var best: (BananaJamControlID, CGFloat)?
        for id in BananaJamLayout.orderedIDs {
            guard let control = working[id] else { continue }
            guard control.rect.contains(point) else { continue }
            let area = control.rect.width * control.rect.height
            if best == nil || area < best!.1 {
                best = (id, area)
            }
        }
        selectedID = best?.0
    }

    func selectNext(reverse: Bool = false) {
        let ids = BananaJamLayout.orderedIDs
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
        guard let selectedID, var control = working[selectedID] else { return }
        body(&control.rect)
        working[selectedID] = control
    }

    /// Swift source snippet for pasting into `BananaJamLayout` after calibration.
    func swiftSourceDump() -> String {
        var lines: [String] = [
            "// Calibrated BananaJam regions (design space \(Int(BananaJamLayout.designSize.width))×\(Int(BananaJamLayout.designSize.height)))",
            "static let controls: [BananaJamControlID: RegisteredControl] = [",
        ]
        for id in BananaJamLayout.orderedIDs {
            guard let c = working[id] else { continue }
            let r = c.rect
            lines.append(
                "    .\(id.rawValue): RegisteredControl(rect: CGRect(x: \(fmt(r.minX)), y: \(fmt(r.minY)), width: \(fmt(r.width)), height: \(fmt(r.height)))),"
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
            "CALIBRATION  [`] toggle   [Tab] cycle   [C] centers",
            "[Arrows] nudge 1px   [⇧Arrows] 10px   [⌥Arrows] resize   [P] copy Swift   [R] reset sel   [⇧R] reset all",
        ]
        if let selectedID, let control = working[selectedID] {
            let r = control.rect
            lines.append(
                "\(selectedID.displayName)  x=\(Int(r.minX)) y=\(Int(r.minY)) w=\(Int(r.width)) h=\(Int(r.height))"
            )
        } else {
            lines.append("No selection — click a region")
        }
        return lines
    }
}
