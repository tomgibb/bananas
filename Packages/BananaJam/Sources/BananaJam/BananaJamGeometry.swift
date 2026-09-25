import CoreGraphics
import Foundation

/// Math for sequencer pads and keyboard keys inside calibrated regions.
enum BananaJamGeometry {
    private static let bayInset = CGSize(width: 10, height: 8)
    private static let padGap = CGSize(width: 6, height: 6)

    static func stepPadRect(row: Int, step: Int, bay: CGRect) -> CGRect {
        let cols = 16
        let rows = 4
        let inner = bay.insetBy(dx: bayInset.width, dy: bayInset.height)
        let totalGapW = padGap.width * CGFloat(cols - 1)
        let totalGapH = padGap.height * CGFloat(rows - 1)
        let padW = (inner.width - totalGapW) / CGFloat(cols)
        let padH = (inner.height - totalGapH) / CGFloat(rows)
        let x = inner.minX + CGFloat(step) * (padW + padGap.width)
        let y = inner.minY + CGFloat(row) * (padH + padGap.height)
        return CGRect(x: x, y: y, width: padW, height: padH)
    }

    static func rowButtonRect(row: Int, column: CGRect) -> CGRect {
        let gap: CGFloat = 6
        let count = 4
        let h = (column.height - gap * CGFloat(count - 1)) / CGFloat(count)
        let y = column.minY + CGFloat(row) * (h + gap)
        return CGRect(x: column.minX, y: y, width: column.width, height: h)
    }

    /// Maps the calibrated light rect (authored on row 0) into each row button.
    static func rowButtonLightRect(
        row: Int,
        column: CGRect,
        lightTemplate: CGRect
    ) -> CGRect {
        let bass = rowButtonRect(row: 0, column: column)
        let button = rowButtonRect(row: row, column: column)
        let ox = lightTemplate.minX - bass.minX
        let oy = lightTemplate.minY - bass.minY
        return CGRect(
            x: button.minX + ox,
            y: button.minY + oy,
            width: lightTemplate.width,
            height: lightTemplate.height
        )
    }

    /// Horizontal thumb. `value` is 0...1 left→right.
    static func horizontalThumbRect(in module: CGRect, value: Double, thumbSize: CGSize) -> CGRect {
        let trackY = module.midY - thumbSize.height * 0.5
        let travel = max(0, module.width - thumbSize.width - 16)
        let x = module.minX + 8 + CGFloat(value.clamped01) * travel
        return CGRect(x: x, y: trackY, width: thumbSize.width, height: thumbSize.height)
    }

    /// Vertical tempo thumb. `value` is 0...1 (low→high BPM); high sits toward the top.
    static func verticalThumbRect(in module: CGRect, value: Double, thumbSize: CGSize) -> CGRect {
        let trackX = module.midX - thumbSize.width * 0.5
        let travel = max(0, module.height - thumbSize.height - 20)
        let y = module.minY + 10 + (1 - CGFloat(value.clamped01)) * travel
        return CGRect(x: trackX, y: y, width: thumbSize.width, height: thumbSize.height)
    }

    static func whiteKeyRect(index: Int, bed: CGRect, whiteCount: Int = BananaJamState.whiteKeyCount) -> CGRect {
        let w = bed.width / CGFloat(whiteCount)
        return CGRect(x: bed.minX + CGFloat(index) * w, y: bed.minY, width: w, height: bed.height)
    }

    /// Black keys as (chromatic note index from bottom C, rect).
    static func blackKeys(bed: CGRect, whiteCount: Int = BananaJamState.whiteKeyCount) -> [(noteIndex: Int, rect: CGRect)] {
        let whiteW = bed.width / CGFloat(whiteCount)
        let blackW = whiteW * 0.62
        let blackH = bed.height * 0.58
        let afterWhite = [0, 1, 3, 4, 5] // C D F G A
        let sharpOffset = [1, 3, 6, 8, 10]
        let fullOctaves = max(0, (whiteCount - 1) / 7)
        var result: [(Int, CGRect)] = []
        for oct in 0..<fullOctaves {
            for i in 0..<5 {
                let whiteIdx = oct * 7 + afterWhite[i]
                let x = bed.minX + CGFloat(whiteIdx + 1) * whiteW - blackW * 0.5
                let note = oct * 12 + sharpOffset[i]
                result.append((note, CGRect(x: x, y: bed.minY, width: blackW, height: blackH)))
            }
        }
        return result
    }

    static func noteIndexForWhiteKey(_ whiteIndex: Int) -> Int {
        let pattern = [0, 2, 4, 5, 7, 9, 11]
        if whiteIndex >= BananaJamState.whiteKeyCount - 1 {
            return ((BananaJamState.whiteKeyCount - 1) / 7) * 12
        }
        let octave = whiteIndex / 7
        let degree = whiteIndex % 7
        return octave * 12 + pattern[degree]
    }

    /// Sliding A/B thumb inside a faceplate well (A/B glyphs are printed on the art).
    /// `well` is the track between the labels — keep padding tight.
    static func abKnobRect(in well: CGRect, paint: PaintSound) -> CGRect {
        let sidePad = max(1, well.width * 0.04)
        let verticalPad = max(2, well.height * 0.10)
        let track = well.insetBy(dx: sidePad, dy: verticalPad)
        let knobH = track.height
        // Horizontal slider thumb aspect (taller than wide).
        let knobW = min(max(track.width * 0.48, 16), track.width * 0.72)
        let x: CGFloat
        switch paint {
        case .a:
            x = track.minX
        case .b:
            x = track.maxX - knobW
        }
        return CGRect(x: x, y: track.minY, width: knobW, height: knobH)
    }

    /// FX module: 2 rows × 3 switches (CLN GRT FUZ / WAH CHR ECH).
    static func fxSwitchRect(index: Int, bay: CGRect) -> CGRect {
        let cols = 3
        let rows = 2
        let gapW: CGFloat = 8
        let gapH: CGFloat = 10
        let inset = bay.insetBy(dx: 10, dy: 14)
        let cellW = (inset.width - gapW * CGFloat(cols - 1)) / CGFloat(cols)
        let cellH = (inset.height - gapH * CGFloat(rows - 1)) / CGFloat(rows)
        let col = index % cols
        let row = index / cols
        return CGRect(
            x: inset.minX + CGFloat(col) * (cellW + gapW),
            y: inset.minY + CGFloat(row) * (cellH + gapH),
            width: cellW,
            height: cellH
        )
    }
}

private extension Double {
    var clamped01: Double { min(1, max(0, self)) }
}
